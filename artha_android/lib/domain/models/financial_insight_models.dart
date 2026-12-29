import 'package:flutter/foundation.dart';

enum InsightHealthStatus {
  noData,
  frugal,
  tight,
  overspending;

  String get label {
    switch (this) {
      case InsightHealthStatus.noData:
        return 'Belum Ada Catatan';
      case InsightHealthStatus.frugal:
        return 'Hemat';
      case InsightHealthStatus.tight:
        return 'Mepet';
      case InsightHealthStatus.overspending:
        return 'Boros';
    }
  }
}

@immutable
class CategoryConcentration {
  final int categoryId;
  final String categoryName;
  final int amount;
  final double sharePercent;

  const CategoryConcentration({
    required this.categoryId,
    required this.categoryName,
    required this.amount,
    required this.sharePercent,
  });
}

@immutable
class CategoryDeltaHighlight {
  final String categoryName;
  final int currentAmount;
  final int previousAmount;
  final int deltaAmount;
  final double? deltaPercent;

  const CategoryDeltaHighlight({
    required this.categoryName,
    required this.currentAmount,
    required this.previousAmount,
    required this.deltaAmount,
    required this.deltaPercent,
  });
}

@immutable
class LargestExpenseItem {
  final int transactionId;
  final String categoryName;
  final String note;
  final int amount;
  final DateTime occurredAt;

  const LargestExpenseItem({
    required this.transactionId,
    required this.categoryName,
    required this.note,
    required this.amount,
    required this.occurredAt,
  });
}

@immutable
class PeriodInsightReport {
  final DateTime startDate;
  final DateTime endDate;
  final InsightHealthStatus status;
  final int totalIncome;
  final int totalExpense;
  final int netCashflow;
  final double? savingsRatePercent;
  final int? previousPeriodExpense;
  final int? expenseDeltaAmount;
  final double? expenseDeltaPercent;
  final CategoryDeltaHighlight? topCategoryIncrease;
  final List<CategoryConcentration> topCategories;
  final int dailyAverageExpense;
  final int? previousDailyAverageExpense;
  final LargestExpenseItem? largestExpense;
  final int overBudgetCount;
  final int warningBudgetCount;
  final int safeBudgetCount;
  final int activePayableRemaining;
  final int activeReceivableRemaining;
  final int transactionCount;
  final String dataFingerprint;

  const PeriodInsightReport({
    required this.startDate,
    required this.endDate,
    required this.status,
    required this.totalIncome,
    required this.totalExpense,
    required this.netCashflow,
    required this.savingsRatePercent,
    required this.previousPeriodExpense,
    required this.expenseDeltaAmount,
    required this.expenseDeltaPercent,
    required this.topCategoryIncrease,
    required this.topCategories,
    required this.dailyAverageExpense,
    required this.previousDailyAverageExpense,
    required this.largestExpense,
    required this.overBudgetCount,
    required this.warningBudgetCount,
    required this.safeBudgetCount,
    required this.activePayableRemaining,
    required this.activeReceivableRemaining,
    required this.transactionCount,
    required this.dataFingerprint,
  });
}
