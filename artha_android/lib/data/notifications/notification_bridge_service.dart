import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';
import 'notification_models.dart';
import 'notification_parser_engine.dart';

class NotificationBridgeService {
  static const String channelName = 'id.artha.app/notifications';
  static const String prefsKeyEnabledPackages = 'artha_notif_enabled_packages';
  static const String prefsKeyCustomPackages = 'artha_notif_custom_packages';
  static const String prefsKeyCustomAppLabels = 'artha_notif_custom_app_labels';
  static const String prefsKeyPackageWalletMap =
      'artha_notif_package_wallet_map';
  static const String prefsKeyFilterPromoEnabled =
      'artha_notif_filter_promo_enabled';

  final MethodChannel _channel;

  const NotificationBridgeService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  Future<bool> isPermissionGranted() async {
    try {
      final result = await _channel.invokeMethod<bool>('isPermissionGranted');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> openNotificationListenerSettings() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'openNotificationListenerSettings',
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> openAppDetailsSettings() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'openAppDetailsSettings',
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> setEnabledPackages(List<String> packages) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'setEnabledPackages',
        {'packages': packages},
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<List<InstalledLauncherApp>> getInstalledLauncherApps() async {
    try {
      final rawList = await _channel.invokeMethod<List<Object?>>(
        'getInstalledLauncherApps',
      );
      if (rawList == null || rawList.isEmpty) return const [];
      final apps = <InstalledLauncherApp>[];
      for (final item in rawList) {
        final parsed = InstalledLauncherApp.tryFromMap(item);
        if (parsed != null) apps.add(parsed);
      }
      return apps;
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  Future<List<String>> getCustomAllowedPackages() async {
    try {
      final rawList = await _channel.invokeMethod<List<Object?>>(
        'getCustomAllowedPackages',
      );
      if (rawList == null || rawList.isEmpty) return const [];
      return rawList
          .whereType<String>()
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  Future<bool> setCustomAllowedPackages(List<String> packages) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'setCustomAllowedPackages',
        {'packages': packages},
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool?> _readNativeFilterPromoEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('getFilterPromoEnabled');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<bool> getFilterPromoEnabled() async {
    return (await _readNativeFilterPromoEnabled()) ?? true;
  }

  Future<bool> setFilterPromoEnabled(bool enabled) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'setFilterPromoEnabled',
        {'enabled': enabled},
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> isPostNotificationGranted() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'isPostNotificationGranted',
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> requestPostNotificationPermission() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'requestPostNotificationPermission',
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> syncRecurringAlarms(List<RecurringRule> rules) async {
    final payload = rules
        .where((r) => r.isActive)
        .map(
          (r) => <String, Object?>{
            'id': r.id,
            'title': r.title,
            'amount': r.amount,
            'dayOfMonth': r.dayOfMonth,
            'autoPost': r.autoPost,
          },
        )
        .toList();
    try {
      final result = await _channel.invokeMethod<bool>(
        'syncRecurringAlarms',
        {'rules': payload},
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> consumeOpenPendingInboxFlag() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'consumeOpenPendingInboxFlag',
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> clearPendingCaptureNotifications() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'clearPendingCaptureNotifications',
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<List<RawNotificationEvent>> drainBufferedEvents() async {
    try {
      final rawList = await _channel.invokeMethod<List<Object?>>(
        'drainBufferedEvents',
      );
      if (rawList == null || rawList.isEmpty) return const [];
      final events = <RawNotificationEvent>[];
      for (final item in rawList) {
        final parsed = RawNotificationEvent.tryFromMap(item);
        if (parsed != null) {
          events.add(parsed);
        }
      }
      return events;
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  Future<NotificationCaptureConfig> loadConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = (prefs.getStringList(prefsKeyEnabledPackages) ?? const [])
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();

    final custom = (prefs.getStringList(prefsKeyCustomPackages) ?? const [])
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();

    final customLabels = <String, String>{};
    final rawLabels = prefs.getString(prefsKeyCustomAppLabels);
    if (rawLabels != null && rawLabels.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawLabels);
        if (decoded is Map) {
          decoded.forEach((key, value) {
            if (key is String && value is String) {
              final k = key.trim();
              final v = value.trim();
              if (k.isNotEmpty && v.isNotEmpty) {
                customLabels[k] = v;
              }
            }
          });
        }
      } catch (_) {
        // Abaikan label korup dan fallback ke packageName.
      }
    }

    final rawMap = prefs.getString(prefsKeyPackageWalletMap);
    final walletMap = <String, int>{};
    if (rawMap != null && rawMap.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawMap);
        if (decoded is Map) {
          decoded.forEach((key, value) {
            if (key is String && value is int) {
              walletMap[key] = value;
            } else if (key is String && value is num) {
              walletMap[key] = value.toInt();
            }
          });
        }
      } catch (_) {
        // Abaikan pemetaan korup dan mulai bersih.
      }
    }

    final nativeFilterPromo = await _readNativeFilterPromoEnabled();
    final filterPromo =
        nativeFilterPromo ?? prefs.getBool(prefsKeyFilterPromoEnabled) ?? true;

    return NotificationCaptureConfig(
      enabledPackages: enabled,
      customPackages: custom,
      customAppLabels: customLabels,
      packageWalletMap: walletMap,
      filterPromoEnabled: filterPromo,
    );
  }

  Future<void> saveConfig(NotificationCaptureConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    final sortedPackages = config.enabledPackages.toList()..sort();
    final sortedCustom = config.customPackages.toList()..sort();
    await prefs.setStringList(prefsKeyEnabledPackages, sortedPackages);
    await prefs.setStringList(prefsKeyCustomPackages, sortedCustom);
    await prefs.setString(
      prefsKeyCustomAppLabels,
      jsonEncode(config.customAppLabels),
    );
    await prefs.setString(
      prefsKeyPackageWalletMap,
      jsonEncode(config.packageWalletMap),
    );
    await prefs.setBool(prefsKeyFilterPromoEnabled, config.filterPromoEnabled);
    await setEnabledPackages(sortedPackages);
    await setCustomAllowedPackages(sortedCustom);
    await setFilterPromoEnabled(config.filterPromoEnabled);
  }

  Future<NotificationCaptureConfig> setPackageEnabled(
    String packageName,
    bool enabled,
  ) async {
    final current = await loadConfig();
    final nextPackages = Set<String>.from(current.enabledPackages);
    if (enabled) {
      nextPackages.add(packageName);
    } else {
      nextPackages.remove(packageName);
    }
    final next = current.copyWith(enabledPackages: nextPackages);
    await saveConfig(next);
    return next;
  }

  Future<NotificationCaptureConfig> setCustomPackages(
    Set<String> packages, {
    Map<String, String>? appLabels,
  }) async {
    final current = await loadConfig();
    final cleanedPackages = packages
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
    final nextLabels = <String, String>{};
    for (final pkg in cleanedPackages) {
      final label = appLabels?[pkg]?.trim() ?? current.customAppLabels[pkg];
      if (label != null && label.isNotEmpty) {
        nextLabels[pkg] = label;
      }
    }
    final nextWalletMap = Map<String, int>.from(current.packageWalletMap);
    for (final removed in current.customPackages.difference(cleanedPackages)) {
      if (!current.enabledPackages.contains(removed)) {
        nextWalletMap.remove(removed);
      }
    }
    final next = current.copyWith(
      customPackages: cleanedPackages,
      customAppLabels: nextLabels,
      packageWalletMap: nextWalletMap,
    );
    await saveConfig(next);
    return next;
  }

  Future<NotificationCaptureConfig> removeCustomPackage(
    String packageName,
  ) async {
    final current = await loadConfig();
    final nextCustom = Set<String>.from(current.customPackages)
      ..remove(packageName);
    return setCustomPackages(nextCustom, appLabels: current.customAppLabels);
  }

  Future<NotificationCaptureConfig> setPromoFilterEnabled(bool enabled) async {
    final current = await loadConfig();
    final next = current.copyWith(filterPromoEnabled: enabled);
    await saveConfig(next);
    return next;
  }

  Future<NotificationCaptureConfig> setPackageWallet(
    String packageName,
    int? walletId,
  ) async {
    final current = await loadConfig();
    final nextMap = Map<String, int>.from(current.packageWalletMap);
    if (walletId == null) {
      nextMap.remove(packageName);
    } else {
      nextMap[packageName] = walletId;
    }
    final next = current.copyWith(packageWalletMap: nextMap);
    await saveConfig(next);
    return next;
  }
}

class NotificationSyncService {
  final AppDatabase db;
  final NotificationBridgeService bridge;

  const NotificationSyncService({required this.db, required this.bridge});

  Future<int> syncBufferedNotifications() async {
    final events = await bridge.drainBufferedEvents();
    if (events.isEmpty) return 0;

    final config = await bridge.loadConfig();
    final filterPromo =
        (await bridge._readNativeFilterPromoEnabled()) ??
        config.filterPromoEnabled;
    final activeWallets = await (db.select(
      db.wallets,
    )..where((w) => w.isArchived.equals(false))).get();
    final activeWalletIds = activeWallets.map((w) => w.id).toSet();

    var insertedCount = 0;
    final nowMillis = DateTime.now().millisecondsSinceEpoch;

    for (final event in events) {
      final parsed = NotificationParserEngine.parse(
        event,
        filterPromo: filterPromo,
      );
      if (parsed == null) continue;

      final mappedWalletId = config.packageWalletMap[event.packageName];
      final suggestedWalletId =
          (mappedWalletId != null && activeWalletIds.contains(mappedWalletId))
          ? mappedWalletId
          : null;

      final inserted = await db.pendingInboxDao.insertIfNotDuplicate(
        PendingTransactionsCompanion.insert(
          source: 'notification',
          sourceAppPackage: Value(event.packageName),
          dedupKey: parsed.dedupKey,
          rawText: Value(parsed.rawText),
          type: parsed.type,
          amount: parsed.amount,
          suggestedWalletId: Value(suggestedWalletId),
          note: Value(parsed.note),
          occurredAt: parsed.postedAtMillis,
          createdAt: nowMillis,
        ),
      );
      if (inserted) {
        insertedCount++;
      }
    }

    return insertedCount;
  }
}
