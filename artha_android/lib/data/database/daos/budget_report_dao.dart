import 'package:drift/drift.dart';

import '../../../core/utils/month_period.dart';
import '../app_database.dart';
import '../tables/budgets.dart';
import '../tables/categories.dart';
import '../tables/transactions.dart';

part 'budget_report_dao.g.dart';

class MonthlyCashflowSummary {
  final int totalIncome;
  final int totalExpense;

  const MonthlyCashflowSummary({
    required this.totalIncome,
    required this.totalExpense,
  });

  int get netCashflow => totalIncome - totalExpense;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MonthlyCashflowSummary &&
          totalIncome == other.totalIncome &&
          totalExpense == other.totalExpense;

  @override
  int get hashCode => Object.hash(totalIncome, totalExpense);
}

class CategorySpend {
  final Category category;
  final int totalAmount;
  final double percentage;

  const CategorySpend({
    required this.category,
    required this.totalAmount,
    required this.percentage,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CategorySpend &&
          category == other.category &&
          totalAmount == other.totalAmount &&
          percentage == other.percentage;

  @override
  int get hashCode => Object.hash(category, totalAmount, percentage);
}

enum BudgetHealth { safe, warning, over }

class BudgetStatus {
  final Budget budget;
  final Category category;
  final int spentAmount;

  const BudgetStatus({
    required this.budget,
    required this.category,
    required this.spentAmount,
  });

  double get ratio =>
      budget.limitAmount <= 0 ? 0.0 : spentAmount / budget.limitAmount;

  int get remainingAmount => budget.limitAmount - spentAmount;

  BudgetHealth get health {
    if (spentAmount > budget.limitAmount) {
      return BudgetHealth.over;
    }
    if (spentAmount * 100 >= budget.limitAmount * 80) {
      return BudgetHealth.warning;
    }
    return BudgetHealth.safe;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BudgetStatus &&
          budget == other.budget &&
          category == other.category &&
          spentAmount == other.spentAmount;

  @override
  int get hashCode => Object.hash(budget, category, spentAmount);
}

class MonthlyExpensePoint {
  final MonthPeriod period;
  final int totalExpense;

  const MonthlyExpensePoint({
    required this.period,
    required this.totalExpense,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MonthlyExpensePoint &&
          period == other.period &&
          totalExpense == other.totalExpense;

  @override
  int get hashCode => Object.hash(period, totalExpense);
}

@DriftAccessor(tables: [Transactions, Categories, Budgets])
class BudgetReportDao extends DatabaseAccessor<AppDatabase>
    with _$BudgetReportDaoMixin {
  BudgetReportDao(super.db);

  Stream<MonthlyCashflowSummary> watchMonthlySummary(MonthPeriod period) {
    final startMs = period.startInclusive().millisecondsSinceEpoch;
    final endMs = period.endExclusive().millisecondsSinceEpoch;

    return customSelect(
      '''
      SELECT
        COALESCE(SUM(CASE WHEN type = 'income' THEN amount ELSE 0 END), 0) AS total_income,
        COALESCE(SUM(CASE WHEN type = 'expense' THEN amount ELSE 0 END), 0) AS total_expense
      FROM transactions
      WHERE transaction_date >= ? AND transaction_date < ?
        AND type IN ('income', 'expense')
      ''',
      variables: [Variable.withInt(startMs), Variable.withInt(endMs)],
      readsFrom: {transactions},
    ).watchSingle().map(
      (row) => MonthlyCashflowSummary(
        totalIncome: row.read<int>('total_income'),
        totalExpense: row.read<int>('total_expense'),
      ),
    );
  }

  Stream<List<CategorySpend>> watchMonthlyExpenseBreakdown(MonthPeriod period) {
    final startMs = period.startInclusive().millisecondsSinceEpoch;
    final endMs = period.endExclusive().millisecondsSinceEpoch;

    return customSelect(
      '''
      SELECT
        c.id, c.name, c.type, c.color_hex, c.icon_name, c.is_system, c.is_archived,
        COALESCE(SUM(t.amount), 0) AS total_amount
      FROM transactions t
      INNER JOIN categories c ON c.id = t.category_id
      WHERE t.type = 'expense'
        AND t.transaction_date >= ?
        AND t.transaction_date < ?
      GROUP BY c.id
      HAVING total_amount > 0
      ORDER BY total_amount DESC, c.id ASC
      ''',
      variables: [Variable.withInt(startMs), Variable.withInt(endMs)],
      readsFrom: {transactions, categories},
    ).watch().map((rows) {
      final grandTotal = rows.fold<int>(
        0,
        (sum, row) => sum + row.read<int>('total_amount'),
      );
      return rows.map((row) {
        final amount = row.read<int>('total_amount');
        final category = Category(
          id: row.read<int>('id'),
          name: row.read<String>('name'),
          type: row.read<String>('type'),
          colorHex: row.read<String>('color_hex'),
          iconName: row.read<String>('icon_name'),
          isSystem: row.read<bool>('is_system'),
          isArchived: row.read<bool>('is_archived'),
        );
        return CategorySpend(
          category: category,
          totalAmount: amount,
          percentage: grandTotal > 0 ? (amount * 100.0) / grandTotal : 0.0,
        );
      }).toList();
    });
  }

  Stream<List<BudgetStatus>> watchMonthlyBudgets(MonthPeriod period) {
    final startMs = period.startInclusive().millisecondsSinceEpoch;
    final endMs = period.endExclusive().millisecondsSinceEpoch;
    final periodKey = period.toKey();

    return customSelect(
      '''
      SELECT
        b.id AS b_id, b.category_id AS b_category_id, b.period_month AS b_period_month,
        b.limit_amount AS b_limit_amount, b.created_at AS b_created_at, b.updated_at AS b_updated_at,
        c.id AS c_id, c.name AS c_name, c.type AS c_type, c.color_hex AS c_color_hex,
        c.icon_name AS c_icon_name, c.is_system AS c_is_system, c.is_archived AS c_is_archived,
        COALESCE(SUM(t.amount), 0) AS spent_amount
      FROM budgets b
      INNER JOIN categories c ON c.id = b.category_id
      LEFT JOIN transactions t
        ON t.category_id = b.category_id
        AND t.type = 'expense'
        AND t.transaction_date >= ?
        AND t.transaction_date < ?
      WHERE b.period_month = ?
      GROUP BY b.id
      ORDER BY (CAST(COALESCE(SUM(t.amount), 0) AS REAL) / b.limit_amount) DESC, b.id ASC
      ''',
      variables: [
        Variable.withInt(startMs),
        Variable.withInt(endMs),
        Variable.withString(periodKey),
      ],
      readsFrom: {budgets, categories, transactions},
    ).watch().map((rows) {
      return rows.map((row) {
        final budget = Budget(
          id: row.read<int>('b_id'),
          categoryId: row.read<int>('b_category_id'),
          periodMonth: row.read<String>('b_period_month'),
          limitAmount: row.read<int>('b_limit_amount'),
          createdAt: row.read<int>('b_created_at'),
          updatedAt: row.read<int>('b_updated_at'),
        );
        final category = Category(
          id: row.read<int>('c_id'),
          name: row.read<String>('c_name'),
          type: row.read<String>('c_type'),
          colorHex: row.read<String>('c_color_hex'),
          iconName: row.read<String>('c_icon_name'),
          isSystem: row.read<bool>('c_is_system'),
          isArchived: row.read<bool>('c_is_archived'),
        );
        return BudgetStatus(
          budget: budget,
          category: category,
          spentAmount: row.read<int>('spent_amount'),
        );
      }).toList();
    });
  }

  Stream<List<MonthlyExpensePoint>> watchMonthlyExpenseTrend(
    MonthPeriod endPeriod, {
    int months = 6,
  }) {
    if (months <= 0) {
      throw ArgumentError.value(months, 'months', 'Jumlah bulan harus > 0');
    }
    final periods = <MonthPeriod>[];
    var cursor = endPeriod;
    for (var i = 0; i < months; i++) {
      periods.add(cursor);
      cursor = cursor.previous();
    }
    final ordered = periods.reversed.toList();
    final startMs = ordered.first.startInclusive().millisecondsSinceEpoch;
    final endMs = ordered.last.endExclusive().millisecondsSinceEpoch;

    return customSelect(
      '''
      SELECT transaction_date, amount
      FROM transactions
      WHERE type = 'expense'
        AND transaction_date >= ?
        AND transaction_date < ?
      ''',
      variables: [Variable.withInt(startMs), Variable.withInt(endMs)],
      readsFrom: {transactions},
    ).watch().map((rows) {
      final totalsByKey = <String, int>{
        for (final p in ordered) p.toKey(): 0,
      };
      for (final row in rows) {
        final date = DateTime.fromMillisecondsSinceEpoch(
          row.read<int>('transaction_date'),
        );
        final key = MonthPeriod.fromDateTime(date).toKey();
        if (totalsByKey.containsKey(key)) {
          totalsByKey[key] = totalsByKey[key]! + row.read<int>('amount');
        }
      }
      return ordered
          .map(
            (p) => MonthlyExpensePoint(
              period: p,
              totalExpense: totalsByKey[p.toKey()] ?? 0,
            ),
          )
          .toList();
    });
  }

  Future<void> upsertBudget({
    required int categoryId,
    required MonthPeriod period,
    required int limitAmount,
  }) async {
    if (limitAmount <= 0) {
      throw ArgumentError.value(limitAmount, 'limitAmount', 'Target budget harus > 0');
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final periodKey = period.toKey();

    await into(budgets).insert(
      BudgetsCompanion.insert(
        categoryId: categoryId,
        periodMonth: periodKey,
        limitAmount: limitAmount,
        createdAt: now,
        updatedAt: now,
      ),
      onConflict: DoUpdate(
        (old) => BudgetsCompanion(
          limitAmount: Value(limitAmount),
          updatedAt: Value(now),
        ),
        target: [budgets.categoryId, budgets.periodMonth],
      ),
    );
  }

  Future<void> deleteBudget(int budgetId) async {
    await (delete(budgets)..where((b) => b.id.equals(budgetId))).go();
  }

  Future<int> copyBudgetsFromPreviousMonth(MonthPeriod targetPeriod) async {
    final prevKey = targetPeriod.previous().toKey();
    final targetKey = targetPeriod.toKey();
    final now = DateTime.now().millisecondsSinceEpoch;

    return transaction(() async {
      final prevRows = await customSelect(
        '''
        SELECT b.category_id, b.limit_amount
        FROM budgets b
        INNER JOIN categories c ON c.id = b.category_id
        WHERE b.period_month = ? AND c.is_archived = 0
        ''',
        variables: [Variable.withString(prevKey)],
        readsFrom: {budgets, categories},
      ).get();

      if (prevRows.isEmpty) {
        return 0;
      }

      final existingTarget = await (select(budgets)
            ..where((b) => b.periodMonth.equals(targetKey)))
          .get();
      final existingCategoryIds = existingTarget.map((b) => b.categoryId).toSet();

      var inserted = 0;
      for (final row in prevRows) {
        final categoryId = row.read<int>('category_id');
        if (existingCategoryIds.contains(categoryId)) {
          continue;
        }
        await into(budgets).insert(
          BudgetsCompanion.insert(
            categoryId: categoryId,
            periodMonth: targetKey,
            limitAmount: row.read<int>('limit_amount'),
            createdAt: now,
            updatedAt: now,
          ),
          mode: InsertMode.insertOrIgnore,
        );
        inserted++;
      }
      return inserted;
    });
  }
}
