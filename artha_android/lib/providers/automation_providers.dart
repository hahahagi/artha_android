import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database/app_database.dart';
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
