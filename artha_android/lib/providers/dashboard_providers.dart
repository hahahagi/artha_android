import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/month_period.dart';
import '../data/database/app_database.dart';
import '../data/database/daos/budget_report_dao.dart';
import '../data/database/daos/transaction_dao.dart';
import '../data/database/daos/wallet_dao.dart';
import 'database_providers.dart';

class SelectedMonthNotifier extends Notifier<MonthPeriod> {
  @override
  MonthPeriod build() => MonthPeriod.current();

  void selectPrevious() => state = state.previous();

  void selectNext() => state = state.next();

  void setMonth(MonthPeriod period) => state = period;
}

final selectedMonthProvider =
    NotifierProvider<SelectedMonthNotifier, MonthPeriod>(
      SelectedMonthNotifier.new,
    );

class DashboardBalanceSummary {
  final int operationalBalance;
  final int totalAssetBalance;
  final int excludedWalletCount;

  const DashboardBalanceSummary({
    required this.operationalBalance,
    required this.totalAssetBalance,
    required this.excludedWalletCount,
  });

  factory DashboardBalanceSummary.fromWallets(List<WalletWithBalance> wallets) {
    var operational = 0;
    var totalAsset = 0;
    var excludedCount = 0;
    for (final item in wallets) {
      if (item.wallet.isArchived) continue;
      totalAsset += item.currentBalance;
      if (item.excludeFromOperationalBalance) {
        excludedCount++;
      } else {
        operational += item.currentBalance;
      }
    }
    return DashboardBalanceSummary(
      operationalBalance: operational,
      totalAssetBalance: totalAsset,
      excludedWalletCount: excludedCount,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DashboardBalanceSummary &&
          operationalBalance == other.operationalBalance &&
          totalAssetBalance == other.totalAssetBalance &&
          excludedWalletCount == other.excludedWalletCount;

  @override
  int get hashCode =>
      Object.hash(operationalBalance, totalAssetBalance, excludedWalletCount);
}

final activeWalletsProvider = StreamProvider<List<WalletWithBalance>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.walletDao.watchActiveWalletsWithBalance();
});

final dashboardBalanceSummaryProvider = StreamProvider<DashboardBalanceSummary>(
  (ref) {
    final db = ref.watch(appDatabaseProvider);
    return db.walletDao
        .watchActiveWalletsWithBalance()
        .map(DashboardBalanceSummary.fromWallets);
  },
);

final activeExpenseCategoriesProvider = StreamProvider<List<Category>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.categoryDao.watchActiveCategories(type: 'expense');
});

final activeIncomeCategoriesProvider = StreamProvider<List<Category>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.categoryDao.watchActiveCategories(type: 'income');
});

final categoriesByTypeIncludeSystemProvider =
    StreamProvider.family<List<Category>, String>((ref, type) {
      final db = ref.watch(appDatabaseProvider);
      return db.categoryDao.watchActiveCategories(
        type: type,
        includeSystem: true,
      );
    });

final monthlySummaryProvider = StreamProvider<MonthlyCashflowSummary>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final period = ref.watch(selectedMonthProvider);
  return db.budgetReportDao.watchMonthlySummary(period);
});

final monthlyBreakdownProvider = StreamProvider<List<CategorySpend>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final period = ref.watch(selectedMonthProvider);
  return db.budgetReportDao.watchMonthlyExpenseBreakdown(period);
});

final monthlyExpenseTrendProvider =
    StreamProvider<List<MonthlyExpensePoint>>((ref) {
      final db = ref.watch(appDatabaseProvider);
      final period = ref.watch(selectedMonthProvider);
      return db.budgetReportDao.watchMonthlyExpenseTrend(period, months: 6);
    });

final recentTransactionsProvider = StreamProvider<List<TransactionDetail>>((
  ref,
) {
  final db = ref.watch(appDatabaseProvider);
  final period = ref.watch(selectedMonthProvider);
  return db.transactionDao
      .watchTransactions(TransactionFilter(period: period))
      .map((list) => list.take(5).toList());
});
