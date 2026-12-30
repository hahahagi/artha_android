import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database/app_database.dart';
import '../data/notifications/notification_bridge_service.dart';
import '../data/notifications/notification_models.dart';
import '../domain/services/recurring_scheduler_service.dart';
import 'database_providers.dart';

final recurringSchedulerServiceProvider = Provider<RecurringSchedulerService>((
  ref,
) {
  final db = ref.watch(appDatabaseProvider);
  return RecurringSchedulerService(db);
});

final recurringRulesProvider = StreamProvider<List<RecurringRule>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.recurringDao.watchAllRules();
});

final pendingInboxProvider = StreamProvider<List<PendingTransaction>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.pendingInboxDao.watchPendingItems();
});

final pendingInboxCountProvider = StreamProvider<int>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.pendingInboxDao
      .watchPendingItems()
      .map((items) => items.length);
});

final notificationBridgeServiceProvider = Provider<NotificationBridgeService>((
  ref,
) {
  return const NotificationBridgeService();
});

final notificationSyncServiceProvider = Provider<NotificationSyncService>((
  ref,
) {
  final db = ref.watch(appDatabaseProvider);
  final bridge = ref.watch(notificationBridgeServiceProvider);
  return NotificationSyncService(db: db, bridge: bridge);
});

class NotificationPermissionNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() {
    return ref.read(notificationBridgeServiceProvider).isPermissionGranted();
  }

  Future<void> refresh() async {
    final granted = await ref
        .read(notificationBridgeServiceProvider)
        .isPermissionGranted();
    state = AsyncData(granted);
  }
}

final notificationPermissionProvider =
    AsyncNotifierProvider<NotificationPermissionNotifier, bool>(
      NotificationPermissionNotifier.new,
    );

class PostNotificationPermissionNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() {
    return ref
        .read(notificationBridgeServiceProvider)
        .isPostNotificationGranted();
  }

  Future<void> refresh() async {
    final granted = await ref
        .read(notificationBridgeServiceProvider)
        .isPostNotificationGranted();
    state = AsyncData(granted);
  }

  Future<bool> requestPermission() async {
    final granted = await ref
        .read(notificationBridgeServiceProvider)
        .requestPostNotificationPermission();
    state = AsyncData(granted);
    return granted;
  }
}

final postNotificationPermissionProvider =
    AsyncNotifierProvider<PostNotificationPermissionNotifier, bool>(
      PostNotificationPermissionNotifier.new,
    );

Future<void> syncRecurringAlarmsFromDatabase(
  AppDatabase db,
  NotificationBridgeService bridge,
) async {
  final allRules = await db.recurringDao.watchAllRules().first;
  final activeWallets = await (db.select(
    db.wallets,
  )..where((w) => w.isArchived.equals(false))).get();
  final activeWalletIds = activeWallets.map((w) => w.id).toSet();
  final eligibleRules = allRules
      .where((r) => r.isActive && activeWalletIds.contains(r.walletId))
      .toList();
  await bridge.syncRecurringAlarms(eligibleRules);
}

Future<void> syncRecurringAlarmsSafely(
  AppDatabase db,
  NotificationBridgeService bridge,
) async {
  try {
    await syncRecurringAlarmsFromDatabase(db, bridge);
  } catch (_) {
    // Aman no-op di luar Android atau saat DB ditutup di test.
  }
}

class NotificationConfigNotifier
    extends AsyncNotifier<NotificationCaptureConfig> {
  @override
  Future<NotificationCaptureConfig> build() {
    return ref.read(notificationBridgeServiceProvider).loadConfig();
  }

  Future<void> refresh() async {
    final config = await ref
        .read(notificationBridgeServiceProvider)
        .loadConfig();
    state = AsyncData(config);
  }

  Future<void> setPackageEnabled(String packageName, bool enabled) async {
    final next = await ref
        .read(notificationBridgeServiceProvider)
        .setPackageEnabled(packageName, enabled);
    state = AsyncData(next);
  }

  Future<void> setPackageWallet(String packageName, int? walletId) async {
    final next = await ref
        .read(notificationBridgeServiceProvider)
        .setPackageWallet(packageName, walletId);
    state = AsyncData(next);
  }

  Future<void> setCustomPackages(
    Set<String> packages, {
    Map<String, String>? appLabels,
  }) async {
    final next = await ref
        .read(notificationBridgeServiceProvider)
        .setCustomPackages(packages, appLabels: appLabels);
    state = AsyncData(next);
  }

  Future<void> removeCustomPackage(String packageName) async {
    final next = await ref
        .read(notificationBridgeServiceProvider)
        .removeCustomPackage(packageName);
    state = AsyncData(next);
  }

  Future<void> setFilterPromoEnabled(bool enabled) async {
    final next = await ref
        .read(notificationBridgeServiceProvider)
        .setPromoFilterEnabled(enabled);
    state = AsyncData(next);
  }
}

final notificationConfigProvider =
    AsyncNotifierProvider<NotificationConfigNotifier, NotificationCaptureConfig>(
      NotificationConfigNotifier.new,
    );
