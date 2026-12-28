import 'dart:math';

import 'package:drift/drift.dart';

import '../../core/utils/month_period.dart';
import '../../data/database/app_database.dart';

/// Materializes due monthly recurring rules for the current calendar month only.
class RecurringSchedulerService {
  final AppDatabase _db;

  RecurringSchedulerService(this._db);

  static int daysInMonth(int year, int month) =>
      DateTime(year, month + 1, 0).day;

  /// Returns the initial `lastTriggeredPeriod` for a newly created rule so
  /// schedules whose due day has already passed in [now]'s month start next month.
  static String? initialLastTriggeredPeriod({
    required int dayOfMonth,
    required DateTime now,
  }) {
    if (dayOfMonth < now.day) {
      return MonthPeriod.fromDateTime(now).toKey();
    }
    return null;
  }

  /// Evaluates active monthly recurring rules for [now].
  ///
  /// Only the current period (`YYYY-MM`) is evaluated — previously missed
  /// months are never backfilled. Returns the number of newly triggered items
  /// (either posted transactions or newly inserted pending inbox rows).
  Future<int> materializeDueRules(DateTime now) async {
    final currentPeriod = MonthPeriod.fromDateTime(now).toKey();
    final maxDay = daysInMonth(now.year, now.month);
    final nowMs = now.millisecondsSinceEpoch;

    return _db.transaction(() async {
      final rules = await _db.recurringDao.getActiveRules();
      var triggeredCount = 0;

      for (final rule in rules) {
        if (rule.lastTriggeredPeriod == currentPeriod) {
          continue;
        }
        final effectiveDay = min(rule.dayOfMonth, maxDay);
        if (now.day < effectiveDay) {
          continue;
        }

        final wallet = await (_db.select(_db.wallets)
              ..where((w) => w.id.equals(rule.walletId)))
            .getSingleOrNull();
        if (wallet == null || wallet.isArchived) {
          continue;
        }

        final occurredAt = DateTime(now.year, now.month, effectiveDay, 9, 0);

        if (rule.autoPost) {
          final categoryId = await _resolveCategoryId(
            preferredCategoryId: rule.categoryId,
            type: rule.type,
          );
          if (categoryId == null) {
            continue;
          }
          await _db.transactionDao.recordSingleTransaction(
            type: rule.type,
            amount: rule.amount,
            walletId: rule.walletId,
            categoryId: categoryId,
            transactionDate: occurredAt.millisecondsSinceEpoch,
            note: rule.title,
          );
          await _db.recurringDao.markTriggered(rule.id, currentPeriod);
          triggeredCount++;
        } else {
          final dedupKey = 'recurring:${rule.id}:$currentPeriod';
          final inserted = await _db.pendingInboxDao.insertIfNotDuplicate(
            PendingTransactionsCompanion.insert(
              source: 'recurring',
              sourceRuleId: Value(rule.id),
              dedupKey: dedupKey,
              type: rule.type,
              amount: rule.amount,
              suggestedWalletId: Value(rule.walletId),
              suggestedCategoryId: Value(rule.categoryId),
              note: Value(rule.title),
              occurredAt: occurredAt.millisecondsSinceEpoch,
              status: const Value('pending'),
              createdAt: nowMs,
            ),
          );
          await _db.recurringDao.markTriggered(rule.id, currentPeriod);
          if (inserted) {
            triggeredCount++;
          }
        }
      }

      return triggeredCount;
    });
  }

  Future<int?> _resolveCategoryId({
    required int? preferredCategoryId,
    required String type,
  }) async {
    if (preferredCategoryId != null) {
      final existing = await (_db.select(_db.categories)
            ..where(
              (c) => c.id.equals(preferredCategoryId) & c.type.equals(type),
            ))
          .getSingleOrNull();
      if (existing != null) {
        return existing.id;
      }
    }
    final fallback = await (_db.select(_db.categories)
          ..where(
            (c) =>
                c.type.equals(type) &
                c.isArchived.equals(false) &
                c.isSystem.equals(false),
          )
          ..orderBy([(c) => OrderingTerm.asc(c.id)])
          ..limit(1))
        .getSingleOrNull();
    return fallback?.id;
  }
}
