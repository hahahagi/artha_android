import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/recurring_rules.dart';

part 'recurring_dao.g.dart';

@DriftAccessor(tables: [RecurringRules])
class RecurringDao extends DatabaseAccessor<AppDatabase>
    with _$RecurringDaoMixin {
  RecurringDao(super.db);

  static const Set<String> _allowedTypes = {'income', 'expense'};

  Stream<List<RecurringRule>> watchAllRules() {
    return (select(recurringRules)..orderBy([
          (r) => OrderingTerm.desc(r.isActive),
          (r) => OrderingTerm.asc(r.dayOfMonth),
          (r) => OrderingTerm.asc(r.id),
        ]))
        .watch();
  }

  Stream<List<RecurringRule>> watchActiveRules() {
    return (select(recurringRules)
          ..where((r) => r.isActive.equals(true))
          ..orderBy([
            (r) => OrderingTerm.asc(r.dayOfMonth),
            (r) => OrderingTerm.asc(r.id),
          ]))
        .watch();
  }

  Future<List<RecurringRule>> getActiveRules() {
    return (select(recurringRules)
          ..where((r) => r.isActive.equals(true))
          ..orderBy([
            (r) => OrderingTerm.asc(r.dayOfMonth),
            (r) => OrderingTerm.asc(r.id),
          ]))
        .get();
  }

  Future<int> createRule({
    required String title,
    required String type,
    required int amount,
    required int walletId,
    int? targetWalletId,
    int? categoryId,
    required int dayOfMonth,
    bool isActive = true,
    bool autoPost = false,
    String? lastTriggeredPeriod,
  }) async {
    final trimmedTitle = title.trim();
    _validateRule(
      title: trimmedTitle,
      type: type,
      amount: amount,
      dayOfMonth: dayOfMonth,
    );
    final now = DateTime.now().millisecondsSinceEpoch;
    return into(recurringRules).insert(
      RecurringRulesCompanion.insert(
        title: trimmedTitle,
        type: type,
        amount: amount,
        walletId: walletId,
        targetWalletId: Value(targetWalletId),
        categoryId: Value(categoryId),
        dayOfMonth: dayOfMonth,
        isActive: Value(isActive),
        autoPost: Value(autoPost),
        lastTriggeredPeriod: Value(lastTriggeredPeriod),
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<void> updateRule(
    int id, {
    required String title,
    required String type,
    required int amount,
    required int walletId,
    int? targetWalletId,
    int? categoryId,
    required int dayOfMonth,
    required bool isActive,
    required bool autoPost,
    String? lastTriggeredPeriod,
    bool updateLastTriggeredPeriod = false,
  }) async {
    final trimmedTitle = title.trim();
    _validateRule(
      title: trimmedTitle,
      type: type,
      amount: amount,
      dayOfMonth: dayOfMonth,
    );
    final now = DateTime.now().millisecondsSinceEpoch;
    await (update(recurringRules)..where((r) => r.id.equals(id))).write(
      RecurringRulesCompanion(
        title: Value(trimmedTitle),
        type: Value(type),
        amount: Value(amount),
        walletId: Value(walletId),
        targetWalletId: Value(targetWalletId),
        categoryId: Value(categoryId),
        dayOfMonth: Value(dayOfMonth),
        isActive: Value(isActive),
        autoPost: Value(autoPost),
        lastTriggeredPeriod: updateLastTriggeredPeriod
            ? Value(lastTriggeredPeriod)
            : const Value.absent(),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> setRuleActive(int id, bool isActive) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await (update(recurringRules)..where((r) => r.id.equals(id))).write(
      RecurringRulesCompanion(
        isActive: Value(isActive),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> markTriggered(int id, String period) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await (update(recurringRules)..where((r) => r.id.equals(id))).write(
      RecurringRulesCompanion(
        lastTriggeredPeriod: Value(period),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> deleteRule(int id) async {
    await (delete(recurringRules)..where((r) => r.id.equals(id))).go();
  }

  /// Deactivates all active recurring rules that reference [walletId] as
  /// either their source or target wallet.
  Future<int> deactivateByWalletId(int walletId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return (update(recurringRules)..where(
          (r) =>
              r.isActive.equals(true) &
              (r.walletId.equals(walletId) |
                  r.targetWalletId.equals(walletId)),
        ))
        .write(
          RecurringRulesCompanion(
            isActive: const Value(false),
            updatedAt: Value(now),
          ),
        );
  }

  void _validateRule({
    required String title,
    required String type,
    required int amount,
    required int dayOfMonth,
  }) {
    if (title.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Judul aturan wajib diisi');
    }
    if (!_allowedTypes.contains(type)) {
      throw ArgumentError.value(
        type,
        'type',
        'Tipe aturan harus income atau expense',
      );
    }
    if (amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Nominal harus lebih dari 0');
    }
    if (dayOfMonth < 1 || dayOfMonth > 31) {
      throw ArgumentError.value(
        dayOfMonth,
        'dayOfMonth',
        'Tanggal jatuh tempo harus antara 1 sampai 31',
      );
    }
  }
}
