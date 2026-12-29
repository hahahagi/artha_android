class RawNotificationEvent {
  final String? eventId;
  final String packageName;
  final String title;
  final String text;
  final int postedAtMillis;

  const RawNotificationEvent({
    this.eventId,
    required this.packageName,
    required this.title,
    required this.text,
    required this.postedAtMillis,
  });

  String get combinedText {
    final trimmedTitle = title.trim();
    final trimmedText = text.trim();
    if (trimmedTitle.isEmpty) return trimmedText;
    if (trimmedText.isEmpty) return trimmedTitle;
    return '$trimmedTitle - $trimmedText';
  }

  static RawNotificationEvent? tryFromMap(Object? raw) {
    if (raw is! Map) return null;
    final rawEventId = raw['eventId'];
    final packageName = raw['packageName'];
    final title = raw['title'];
    final text = raw['text'];
    final postedAt = raw['postedAtMillis'];

    if (packageName is! String || packageName.trim().isEmpty) return null;
    final normalizedTitle = title is String ? title.trim() : '';
    final normalizedText = text is String ? text.trim() : '';
    if (normalizedTitle.isEmpty && normalizedText.isEmpty) return null;

    final normalizedEventId =
        rawEventId is String && rawEventId.trim().isNotEmpty
        ? rawEventId.trim()
        : null;

    final int millis;
    if (postedAt is int) {
      millis = postedAt;
    } else if (postedAt is num) {
      millis = postedAt.toInt();
    } else {
      return null;
    }

    return RawNotificationEvent(
      eventId: normalizedEventId,
      packageName: packageName.trim(),
      title: normalizedTitle,
      text: normalizedText,
      postedAtMillis: millis,
    );
  }
}

class ParsedNotificationResult {
  final String packageName;
  final String type; // 'expense' | 'income'
  final int amount;
  final String note;
  final String rawText;
  final int postedAtMillis;
  final String dedupKey;

  const ParsedNotificationResult({
    required this.packageName,
    required this.type,
    required this.amount,
    required this.note,
    required this.rawText,
    required this.postedAtMillis,
    required this.dedupKey,
  });
}

class SupportedFinancialApp {
  final String packageName;
  final String displayName;

  const SupportedFinancialApp({
    required this.packageName,
    required this.displayName,
  });
}

const List<SupportedFinancialApp> supportedFinancialApps = [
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

String resolveFinancialAppName(String? packageName) {
  final trimmed = packageName?.trim() ?? '';
  if (trimmed.isEmpty) return 'Notifikasi';
  for (final app in supportedFinancialApps) {
    if (app.packageName == trimmed) return app.displayName;
  }
  return trimmed;
}

class NotificationCaptureConfig {
  final Set<String> enabledPackages;
  final Map<String, int> packageWalletMap;

  const NotificationCaptureConfig({
    this.enabledPackages = const {},
    this.packageWalletMap = const {},
  });

  NotificationCaptureConfig copyWith({
    Set<String>? enabledPackages,
    Map<String, int>? packageWalletMap,
  }) {
    return NotificationCaptureConfig(
      enabledPackages: enabledPackages ?? this.enabledPackages,
      packageWalletMap: packageWalletMap ?? this.packageWalletMap,
    );
  }
}
