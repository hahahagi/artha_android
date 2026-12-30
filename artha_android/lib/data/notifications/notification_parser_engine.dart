import 'notification_models.dart';

class NotificationParserEngine {
  static const int maxNoteLength = 160;
  static const int _dedupBucketMillis = 30 * 1000;

  static const List<SupportedFinancialApp> supportedApps =
      supportedFinancialApps;

  static String displayNameForPackage(String packageName) =>
      resolveFinancialAppName(packageName);

  static final RegExp _otpWordRegex = RegExp(r'\botp\b', caseSensitive: false);

  static const List<String> _securityKeywords = [
    'kode verifikasi',
    'verification code',
    'kode rahasia',
    'jangan bagikan',
    'jangan berikan',
    'pin transaksi',
  ];

  static const List<String> _failedKeywords = [
    'gagal',
    'dibatalkan',
    'kadaluarsa',
    'expired',
    'jatuh tempo',
    'menunggu pembayaran',
    'belum dibayar',
  ];

  static const List<String> _promoKeywords = [
    'promo',
    'cashback',
    'diskon',
    'voucher',
    'kupon',
    'bonus',
    'hadiah',
    'klaim sekarang',
    'klaim',
    'serbu',
    'spesial untukmu',
    's.d.',
    'hingga rp',
    'hemat hingga',
    'kode promo',
    'menangkan',
    'undian',
    'gratis ongkir',
  ];

  static const List<String> _strongTransactionPhrases = [
    'pembayaran berhasil',
    'transaksi berhasil',
    'transfer berhasil',
    'pembelian berhasil',
    'berhasil dibayar',
    'dana masuk',
    'uang masuk',
    'berhasil diterima',
    'qris berhasil',
    'debit berhasil',
    'kredit berhasil',
  ];

  static final RegExp _strongTransactionRegex = RegExp(
    r'\b(?:pembayaran|transaksi|transfer|pembelian|qris|debit|kredit)\b(?:(?!\.\s|[!?]).){0,60}\b(?:berhasil|sukses)\b',
    caseSensitive: false,
  );

  static final List<RegExp> _secondaryCutPatterns = [
    RegExp(r'sisa\s+saldo', caseSensitive: false),
    RegExp(r'saldo\s+akhir', caseSensitive: false),
    RegExp(r'saldo\s+tersisa', caseSensitive: false),
    RegExp(r'saldo\s+saat\s+ini', caseSensitive: false),
    RegExp(r'saldo\s+anda', caseSensitive: false),
    RegExp(r'biaya\s+admin', caseSensitive: false),
    RegExp(r'\bsaldo\b', caseSensitive: false),
    RegExp(r'\bbalance\b', caseSensitive: false),
    RegExp(r'\bsisa\b', caseSensitive: false),
  ];

  static final List<RegExp> _incomeSenderPatterns = [
    RegExp(r'\bsent\s+.+\s+to\s+you\b', caseSensitive: false),
    RegExp(r'\btransferred\s+.+\s+to\s+you\b', caseSensitive: false),
    RegExp(r'\bkirim\s+.+\s+ke\s+(?:anda|kamu|rekeningmu)\b', caseSensitive: false),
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
    'transfer ke',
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
    'refund',
    'top up',
    'topup',
    'isi saldo',
  ];

  static const List<String> _expenseWords = [
    'pembayaran',
    'bayar',
    'qris',
    'pembelian',
    'beli',
    'dikirim',
    'kirim',
    'keluar',
    'transfer',
    'tarik',
    'debit',
    'tagihan',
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

  static ParsedNotificationResult? parse(
    RawNotificationEvent event, {
    bool filterPromo = true,
  }) {
    final rawText = event.combinedText.trim();
    if (rawText.isEmpty) return null;

    final lower = rawText.toLowerCase();

    // Stage 1: Absolute OTP / security filter (always active).
    if (_otpWordRegex.hasMatch(lower)) return null;
    for (final keyword in _securityKeywords) {
      if (lower.contains(keyword)) return null;
    }

    // Stage 2: Always reject failed / cancelled / unpaid reminders.
    for (final keyword in _failedKeywords) {
      if (lower.contains(keyword)) return null;
    }

    // Stage 3: Contextual promo / cashback filter (only when filterPromo is true).
    if (filterPromo && !_hasStrongTransactionSignal(lower)) {
      for (final keyword in _promoKeywords) {
        if (lower.contains(keyword)) return null;
      }
    }

    // Stage 4: Isolate primary amount with Rp/IDR (strip balance/admin tail first).
    final amount = _extractPrimaryAmount(rawText);
    if (amount == null || amount <= 0) return null;

    // Stage 5: Classify direction (default to expense so valid custom alerts are kept).
    final type = _classifyDirection(lower);

    // Stage 6: Build dedup key and neatly truncated note.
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
    bool filterPromo = true,
  }) {
    return parse(
      RawNotificationEvent(
        packageName: packageName,
        title: '',
        text: text,
        postedAtMillis: postedAtMillis,
      ),
      filterPromo: filterPromo,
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

  static bool _hasStrongTransactionSignal(String lower) {
    for (final phrase in _strongTransactionPhrases) {
      if (lower.contains(phrase)) return true;
    }
    return _strongTransactionRegex.hasMatch(lower);
  }

  static int? _extractPrimaryAmount(String rawText) {
    var cutIndex = rawText.length;
    for (final pattern in _secondaryCutPatterns) {
      final match = pattern.firstMatch(rawText);
      if (match != null && match.start < cutIndex) {
        cutIndex = match.start;
      }
    }
    final primarySegment = rawText.substring(0, cutIndex);
    final match =
        _amountRegex.firstMatch(primarySegment) ??
        _amountRegex.firstMatch(rawText);
    if (match == null) return null;

    var numeric = match.group(1)?.trim() ?? '';
    numeric = numeric.replaceAll(_trailingPunctRegex, '');
    numeric = numeric.replaceAll(_trailingDecimalZerosRegex, '');
    numeric = numeric.replaceAll(_separatorsRegex, '');
    final parsed = int.tryParse(numeric);
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  static String _classifyDirection(String lower) {
    final cleaned = lower.replaceAll('terima kasih', ' ');
    for (final pattern in _incomeSenderPatterns) {
      if (pattern.hasMatch(cleaned)) return 'income';
    }
    for (final phrase in _incomePhrases) {
      if (cleaned.contains(phrase)) return 'income';
    }
    for (final phrase in _expensePhrases) {
      if (cleaned.contains(phrase)) return 'expense';
    }

    final matchesIncome = _containsAnyWord(cleaned, _incomeWords);
    final matchesExpense = _containsAnyWord(cleaned, _expenseWords);
    if (matchesIncome && !matchesExpense) return 'income';
    return 'expense';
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
