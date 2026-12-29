import 'package:drift/drift.dart';

import '../../core/utils/month_period.dart';
import '../../data/database/app_database.dart';
import '../../data/database/daos/budget_report_dao.dart';
import '../../data/export/statement_export_models.dart';
import '../models/financial_insight_models.dart';

class _CategoryAggregate {
  final int categoryId;
  final String categoryName;
  final int amount;

  const _CategoryAggregate({
    required this.categoryId,
    required this.categoryName,
    required this.amount,
  });
}

class FinancialInsightService {
  final AppDatabase _db;

  const FinancialInsightService(this._db);

  Future<PeriodInsightReport> computeMonthlyInsight(
    MonthPeriod period, {
    DateTime? now,
  }) {
    final startDate = DateTime(period.year, period.month, 1, 0, 0, 0, 0);
    final endDate = DateTime(period.year, period.month + 1, 0, 23, 59, 59, 999);
    final prev = period.previous();
    final prevStart = DateTime(prev.year, prev.month, 1, 0, 0, 0, 0);
    final prevEnd = DateTime(prev.year, prev.month + 1, 0, 23, 59, 59, 999);

    return _computeRange(
      startDate: startDate,
      endDate: endDate,
      prevStartDate: prevStart,
      prevEndDate: prevEnd,
      walletIds: const {},
      budgetPeriod: period,
      now: now ?? DateTime.now(),
    );
  }

  Future<PeriodInsightReport> computeStatementInsight(
    StatementFilter filter, {
    DateTime? now,
  }) {
    final start = filter.startInclusive;
    final end = filter.endInclusive;
    final fullMonth = _tryResolveFullCalendarMonth(filter);

    final DateTime prevStart;
    final DateTime prevEnd;
    if (fullMonth != null) {
      final prev = fullMonth.previous();
      prevStart = DateTime(prev.year, prev.month, 1, 0, 0, 0, 0);
      prevEnd = DateTime(prev.year, prev.month + 1, 0, 23, 59, 59, 999);
    } else {
      final totalDays = _inclusiveDayCount(start, end);
      prevEnd = DateTime(start.year, start.month, start.day - 1, 23, 59, 59, 999);
      prevStart = DateTime(
        start.year,
        start.month,
        start.day - totalDays,
        0,
        0,
        0,
        0,
      );
    }

    return _computeRange(
      startDate: start,
      endDate: end,
      prevStartDate: prevStart,
      prevEndDate: prevEnd,
      walletIds: filter.walletIds,
      budgetPeriod: fullMonth,
      now: now ?? DateTime.now(),
    );
  }

  Future<PeriodInsightReport> _computeRange({
    required DateTime startDate,
    required DateTime endDate,
    required DateTime prevStartDate,
    required DateTime prevEndDate,
    required Set<int> walletIds,
    required MonthPeriod? budgetPeriod,
    required DateTime now,
  }) async {
    final sortedWallets = walletIds.toList()..sort();
    final startMs = startDate.millisecondsSinceEpoch;
    final endMs = endDate.millisecondsSinceEpoch;
    final prevStartMs = prevStartDate.millisecondsSinceEpoch;
    final prevEndMs = prevEndDate.millisecondsSinceEpoch;

    final walletClause = sortedWallets.isEmpty
        ? ''
        : ' AND wallet_id IN (${List.filled(sortedWallets.length, '?').join(', ')})';
    final walletAliasClause = sortedWallets.isEmpty
        ? ''
        : ' AND t.wallet_id IN (${List.filled(sortedWallets.length, '?').join(', ')})';
    final walletVars = sortedWallets.map(Variable.withInt).toList();

    final summaryRow = await _db.customSelect(
      '''
      SELECT
        COALESCE(SUM(CASE WHEN type = 'income' THEN amount ELSE 0 END), 0) AS total_income,
        COALESCE(SUM(CASE WHEN type = 'expense' THEN amount ELSE 0 END), 0) AS total_expense,
        COUNT(*) AS tx_count
      FROM transactions
      WHERE transaction_date >= ? AND transaction_date <= ?
        AND type IN ('income', 'expense')$walletClause
      ''',
      variables: [
        Variable.withInt(startMs),
        Variable.withInt(endMs),
        ...walletVars,
      ],
      readsFrom: {_db.transactions},
    ).getSingle();

    final totalIncome = summaryRow.read<int>('total_income');
    final totalExpense = summaryRow.read<int>('total_expense');
    final txCount = summaryRow.read<int>('tx_count');
    final netCashflow = totalIncome - totalExpense;
    final savingsRatePercent = totalIncome > 0
        ? (netCashflow * 100.0) / totalIncome
        : null;

    final prevExpenseRow = await _db.customSelect(
      '''
      SELECT COALESCE(SUM(amount), 0) AS total_expense
      FROM transactions
      WHERE transaction_date >= ? AND transaction_date <= ?
        AND type = 'expense'$walletClause
      ''',
      variables: [
        Variable.withInt(prevStartMs),
        Variable.withInt(prevEndMs),
        ...walletVars,
      ],
      readsFrom: {_db.transactions},
    ).getSingle();
    final previousPeriodExpense = prevExpenseRow.read<int>('total_expense');
    final expenseDeltaAmount = totalExpense - previousPeriodExpense;
    final expenseDeltaPercent = previousPeriodExpense > 0
        ? (expenseDeltaAmount * 100.0) / previousPeriodExpense
        : null;

    final currentCategories = await _loadExpenseByCategory(
      startMs: startMs,
      endMs: endMs,
      walletAliasClause: walletAliasClause,
      walletVars: walletVars,
    );
    final prevCategories = await _loadExpenseByCategory(
      startMs: prevStartMs,
      endMs: prevEndMs,
      walletAliasClause: walletAliasClause,
      walletVars: walletVars,
    );

    final topCategories = currentCategories
        .take(3)
        .map(
          (item) => CategoryConcentration(
            categoryId: item.categoryId,
            categoryName: item.categoryName,
            amount: item.amount,
            sharePercent: totalExpense > 0
                ? (item.amount * 100.0) / totalExpense
                : 0.0,
          ),
        )
        .toList();

    final topCategoryIncrease = _computeTopCategoryIncrease(
      currentCategories,
      prevCategories,
    );

    final largestRow = await _db.customSelect(
      '''
      SELECT t.id, t.amount, t.note, t.transaction_date, c.name AS cat_name
      FROM transactions t
      INNER JOIN categories c ON c.id = t.category_id
      WHERE t.type = 'expense'
        AND t.transaction_date >= ? AND t.transaction_date <= ?$walletAliasClause
      ORDER BY t.amount DESC, t.transaction_date DESC, t.id DESC
      LIMIT 1
      ''',
      variables: [
        Variable.withInt(startMs),
        Variable.withInt(endMs),
        ...walletVars,
      ],
      readsFrom: {_db.transactions, _db.categories},
    ).getSingleOrNull();

    final largestExpense = largestRow == null
        ? null
        : LargestExpenseItem(
            transactionId: largestRow.read<int>('id'),
            categoryName: largestRow.read<String>('cat_name'),
            note: largestRow.readNullable<String>('note') ?? '',
            amount: largestRow.read<int>('amount'),
            occurredAt: DateTime.fromMillisecondsSinceEpoch(
              largestRow.read<int>('transaction_date'),
            ),
          );

    var overBudgetCount = 0;
    var warningBudgetCount = 0;
    var safeBudgetCount = 0;
    var budgetTotalLimit = 0;

    if (budgetPeriod != null) {
      final budgets = await _db.budgetReportDao
          .watchMonthlyBudgets(budgetPeriod)
          .first;
      for (final status in budgets) {
        budgetTotalLimit += status.budget.limitAmount;
        switch (status.health) {
          case BudgetHealth.over:
            overBudgetCount++;
            break;
          case BudgetHealth.warning:
            warningBudgetCount++;
            break;
          case BudgetHealth.safe:
            safeBudgetCount++;
            break;
        }
      }
    }

    final debtSummary = await _db.debtDao.watchActiveDebtSummary().first;

    final startDay = DateTime(startDate.year, startDate.month, startDate.day);
    final endDay = DateTime(endDate.year, endDate.month, endDate.day);
    final nowDay = DateTime(now.year, now.month, now.day);
    final totalDays = _inclusiveDayCount(startDay, endDay);
    final int elapsedDays;
    if (!nowDay.isBefore(startDay) && !nowDay.isAfter(endDay)) {
      elapsedDays = (nowDay.difference(startDay).inDays + 1).clamp(1, totalDays);
    } else {
      elapsedDays = totalDays;
    }
    final dailyAverageExpense = (totalExpense / elapsedDays).round();

    final prevTotalDays = _inclusiveDayCount(prevStartDate, prevEndDate);
    final previousDailyAverageExpense =
        (previousPeriodExpense / prevTotalDays).round();

    final status = _classifyHealth(
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      netCashflow: netCashflow,
      savingsRatePercent: savingsRatePercent,
      overBudgetCount: overBudgetCount,
    );

    final sortedById = List<_CategoryAggregate>.from(currentCategories)
      ..sort((a, b) => a.categoryId.compareTo(b.categoryId));
    final categorySignature = sortedById
        .map((c) => '${c.categoryId}:${c.amount}')
        .join(',');
    final dataFingerprint =
        '$totalIncome|$totalExpense|$txCount|$budgetTotalLimit|$overBudgetCount|$categorySignature';

    return PeriodInsightReport(
      startDate: startDate,
      endDate: endDate,
      status: status,
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      netCashflow: netCashflow,
      savingsRatePercent: savingsRatePercent,
      previousPeriodExpense: previousPeriodExpense,
      expenseDeltaAmount: expenseDeltaAmount,
      expenseDeltaPercent: expenseDeltaPercent,
      topCategoryIncrease: topCategoryIncrease,
      topCategories: topCategories,
      dailyAverageExpense: dailyAverageExpense,
      previousDailyAverageExpense: previousDailyAverageExpense,
      largestExpense: largestExpense,
      overBudgetCount: overBudgetCount,
      warningBudgetCount: warningBudgetCount,
      safeBudgetCount: safeBudgetCount,
      activePayableRemaining: debtSummary.totalPayableRemaining,
      activeReceivableRemaining: debtSummary.totalReceivableRemaining,
      transactionCount: txCount,
      dataFingerprint: dataFingerprint,
    );
  }

  Future<List<_CategoryAggregate>> _loadExpenseByCategory({
    required int startMs,
    required int endMs,
    required String walletAliasClause,
    required List<Variable> walletVars,
  }) async {
    final rows = await _db.customSelect(
      '''
      SELECT c.id, c.name, COALESCE(SUM(t.amount), 0) AS total_amount
      FROM transactions t
      INNER JOIN categories c ON c.id = t.category_id
      WHERE t.type = 'expense'
        AND t.transaction_date >= ? AND t.transaction_date <= ?$walletAliasClause
      GROUP BY c.id
      HAVING total_amount > 0
      ORDER BY total_amount DESC, c.id ASC
      ''',
      variables: [
        Variable.withInt(startMs),
        Variable.withInt(endMs),
        ...walletVars,
      ],
      readsFrom: {_db.transactions, _db.categories},
    ).get();

    return rows
        .map(
          (row) => _CategoryAggregate(
            categoryId: row.read<int>('id'),
            categoryName: row.read<String>('name'),
            amount: row.read<int>('total_amount'),
          ),
        )
        .toList();
  }

  CategoryDeltaHighlight? _computeTopCategoryIncrease(
    List<_CategoryAggregate> current,
    List<_CategoryAggregate> previous,
  ) {
    final prevById = {for (final item in previous) item.categoryId: item.amount};
    CategoryDeltaHighlight? best;

    for (final item in current) {
      final prevAmount = prevById[item.categoryId] ?? 0;
      final delta = item.amount - prevAmount;
      if (delta <= 0) continue;

      final candidate = CategoryDeltaHighlight(
        categoryName: item.categoryName,
        currentAmount: item.amount,
        previousAmount: prevAmount,
        deltaAmount: delta,
        deltaPercent: prevAmount > 0 ? (delta * 100.0) / prevAmount : null,
      );

      if (best == null ||
          candidate.deltaAmount > best.deltaAmount ||
          (candidate.deltaAmount == best.deltaAmount &&
              candidate.currentAmount > best.currentAmount) ||
          (candidate.deltaAmount == best.deltaAmount &&
              candidate.currentAmount == best.currentAmount &&
              candidate.categoryName.compareTo(best.categoryName) < 0)) {
        best = candidate;
      }
    }

    return best;
  }

  InsightHealthStatus _classifyHealth({
    required int totalIncome,
    required int totalExpense,
    required int netCashflow,
    required double? savingsRatePercent,
    required int overBudgetCount,
  }) {
    // Prioritas tegas: warningBudgetCount (>= 80%..100%) tetap dicatat sebagai
    // info, tetapi tidak menurunkan status bulan dari Hemat ke Mepet.
    if (totalIncome == 0 && totalExpense == 0) {
      return InsightHealthStatus.noData;
    }
    if (netCashflow < 0 ||
        (overBudgetCount > 0 && (savingsRatePercent ?? 0) < 10.0)) {
      return InsightHealthStatus.overspending;
    }
    if (netCashflow > 0 &&
        (savingsRatePercent ?? 0) >= 20.0 &&
        overBudgetCount == 0) {
      return InsightHealthStatus.frugal;
    }
    return InsightHealthStatus.tight;
  }

  MonthPeriod? _tryResolveFullCalendarMonth(StatementFilter filter) {
    if (filter.walletIds.isNotEmpty) return null;
    final start = filter.startInclusive;
    final end = filter.endInclusive;
    if (start.year != end.year || start.month != end.month) return null;
    if (start.day != 1) return null;
    final lastDay = DateTime(start.year, start.month + 1, 0).day;
    if (end.day != lastDay) return null;
    return MonthPeriod(start.year, start.month);
  }

  int _inclusiveDayCount(DateTime start, DateTime end) {
    final s = DateTime(start.year, start.month, start.day);
    final e = DateTime(end.year, end.month, end.day);
    final diff = e.difference(s).inDays + 1;
    return diff < 1 ? 1 : diff;
  }
}
