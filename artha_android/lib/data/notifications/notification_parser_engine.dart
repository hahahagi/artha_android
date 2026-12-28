import 'notification_models.dart';

class NotificationParserEngine {
  static const int maxNoteLength = 160;
  static const int _dedupBucketMillis = 5 * 60 * 1000;

  static const List<SupportedFinancialApp> supportedApps = [
    SupportedFinancialApp(packageName: 'com.gojek.app', displayName: 'GoPay / Gojek'),
    SupportedFinancialApp(packageName: 'id.dana', displayName: 'DANA'),
    SupportedFinancialApp(packageName: 'ovo.id', displayName: 'OVO'),
    SupportedFinancialApp(packageName: 'com.shopee.id', displayName: 'ShopeePay'),
    SupportedFinancialApp(
      packageName: 'id.co.bankbkemobile.digitalbank',
      displayName: 'SeaBank',
    ),
    SupportedFinancialApp(
      packageName: 'com.jago.digitalBanking',
      displayName: 'Bank Jago',
    ),
    SupportedFinancialApp(packageName: 'com.bca', displayName: 'BCA mobile'),
    SupportedFinancialApp(
      packageName: 'com.bca.mybca.omni.android',
      displayName: 'myBCA',
    ),
    SupportedFinancialApp(
      packageName: 'id.bmri.livin',
      displayName: "Livin' by Mandiri",
    ),
    SupportedFinancialApp(packageName: 'id.co.bri.brimo', displayName: 'BRImo'),
  ];

  static String displayNameForPackage(String packageName) {
    for (final app in supportedApps) {
      if (app.packageName == packageName) return app.displayName;
    }
    return packageName;
  }

  static const List<String> _rejectKeywords = [
    'otp',
    'kode verifikasi',
    'jangan berikan',
    'cashback',
    'diskon',
    'voucher',
    'promo',
    'klaim',
    'menangkan',
    'undian',
    'gratis ongkir',
    'gagal',
    'dibatalkan',
    'kadaluarsa',
    'expired',
    'jatuh tempo',
    'menunggu pembayaran',
    'belum dibayar',
  ];

  static const List<String> _secondaryCutKeywords = [
    'sisa saldo',
    'saldo akhir',
    'saldo tersisa',
    'saldo saat ini',
    'saldo anda',
    'saldo:',
    'balance:',
    'biaya admin',
  ];

  static const List<String> _incomePhrases = [
    'transfer masuk',
    'dana masuk',
    'uang masuk',
    'saldo masuk',
    'berhasil diterima',
    'top up berhasil',
    'isi saldo berhasil',
    'pengembalian dana',
    'refund berhasil',
  ];

  static const List<String> _expensePhrases = [
    'transfer keluar',
    'berhasil dikirim',
    'berhasil ditransfer',
    'pembayaran berhasil',
    'pembelian berhasil',
    'tarik tunai',
  ];

  static const List<String> _incomeWords = [
    'diterima',
    'terima',
    'masuk',
    'kredit',
    'received',
    'credited',
    'top up',
    'topup',
    'isi saldo',
  ];

  static const List<String> _expenseWords = [
    'pembayaran',
    'bayar',
    'pembelian',
    'beli',
    'dikirim',
    'kirim',
    'keluar',
    'transfer',
    'tarik',
    'debit',
    'paid',
    'payment',
    'debited',
    'sent',
  ];

  static final RegExp _amountRegex = RegExp(
    r'(?:rp\.?|idr)\s*([0-9][0-9.,]*)',
    caseSensitive: false,
  );

  static final RegExp _trailingDecimalZerosRegex = RegExp(r'[.,]00$');
  static final RegExp _trailingPunctRegex = RegExp(r'[.,]+$');
  static final RegExp _separatorsRegex = RegExp(r'[.,]');
  static final RegExp _whitespaceRegex = RegExp(r'\s+');

  static ParsedNotificationResult? parse(RawNotificationEvent event) {
    final rawText = event.combinedText.trim();
    if (rawText.isEmpty) return null;

    // Stage 1: Reject promo / OTP / failed / unpaid bills.
    final lower = rawText.toLowerCase();
    for (final keyword in _rejectKeywords) {
      if (lower.contains(keyword)) return null;
    }

    // Stage 2: Isolate primary amount (strip balance/admin fee tail first).
    final amount = _extractPrimaryAmount(rawText);
    if (amount == null || amount <= 0) return null;

    // Stage 3: Classify direction by phrase priority, then single keywords.
    final type = _classifyDirection(lower);
    if (type == null) return null;

    // Stage 4: Build dedup key and neatly truncated note.
    final dedupKey = buildDedupKey(
      packageName: event.packageName,
      type: type,
      amount: amount,
      postedAtMillis: event.postedAtMillis,
    );

    return ParsedNotificationResult(
      packageName: event.packageName,
      type: type,
      amount: amount,
      note: _truncateNote(rawText),
      rawText: rawText,
      postedAtMillis: event.postedAtMillis,
      dedupKey: dedupKey,
    );
  }

  static ParsedNotificationResult? parseSampleText(
    String text, {
    String packageName = 'manual.test',
    int postedAtMillis = 0,
  }) {
    return parse(
      RawNotificationEvent(
        packageName: packageName,
        title: '',
        text: text,
        postedAtMillis: postedAtMillis,
      ),
    );
  }

  static String buildDedupKey({
    required String packageName,
    required String type,
    required int amount,
    required int postedAtMillis,
  }) {
    final bucket = postedAtMillis ~/ _dedupBucketMillis;
    return 'notif:$packageName:$type:$amount:$bucket';
  }

  static int? _extractPrimaryAmount(String rawText) {
    final lower = rawText.toLowerCase();
    var cutIndex = rawText.length;
    for (final marker in _secondaryCutKeywords) {
      final idx = lower.indexOf(marker);
      if (idx != -1 && idx < cutIndex) {
        cutIndex = idx;
      }
    }
    final primarySegment = rawText.substring(0, cutIndex);
    final match = _amountRegex.firstMatch(primarySegment);
    if (match == null) return null;

    var numeric = match.group(1)?.trim() ?? '';
    numeric = numeric.replaceAll(_trailingPunctRegex, '');
    numeric = numeric.replaceAll(_trailingDecimalZerosRegex, '');
    numeric = numeric.replaceAll(_separatorsRegex, '');
    final parsed = int.tryParse(numeric);
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  static String? _classifyDirection(String lower) {
    final cleaned = lower.replaceAll('terima kasih', ' ');
    for (final phrase in _incomePhrases) {
      if (cleaned.contains(phrase)) return 'income';
    }
    for (final phrase in _expensePhrases) {
      if (cleaned.contains(phrase)) return 'expense';
    }

    final matchesIncome = _containsAnyWord(cleaned, _incomeWords);
    final matchesExpense = _containsAnyWord(cleaned, _expenseWords);
    if (matchesIncome && !matchesExpense) return 'income';
    if (matchesExpense && !matchesIncome) return 'expense';
    return null;
  }

  static bool _containsAnyWord(String lower, List<String> words) {
    for (final word in words) {
      if (lower.contains(word)) return true;
    }
    return false;
  }

  static String _truncateNote(String rawText) {
    final normalized = rawText.replaceAll(_whitespaceRegex, ' ').trim();
    if (normalized.length <= maxNoteLength) return normalized;
    final slice = normalized.substring(0, maxNoteLength - 3).trimRight();
    return '$slice...';
  }
}
