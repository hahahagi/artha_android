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

final activeWalletsProvider = StreamProvider<List<WalletWithBalance>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.walletDao.watchActiveWalletsWithBalance();
});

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
