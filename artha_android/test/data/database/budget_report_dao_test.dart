import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/data/database/daos/budget_report_dao.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'laporan bulanan & progres budget mengecualikan pokok transfer tetapi menghitung biaya admin',
    () async {
      final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      final w1 = wallets[0].wallet.id;
      final w2 = wallets[1].wallet.id;
      final incomeCat =
          (await db.categoryDao.watchActiveCategories(type: 'income').first)
              .first;
      final foodCat =
          (await db.categoryDao.watchActiveCategories(type: 'expense').first)
              .first;
      final period = MonthPeriod(2026, 12);
      final txDate = DateTime(2026, 12, 10).millisecondsSinceEpoch;

      await db.budgetReportDao.upsertBudget(
        categoryId: foodCat.id,
        period: period,
        limitAmount: 500000,
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'income',
        amount: 3000000,
        walletId: w1,
        categoryId: incomeCat.id,
        transactionDate: txDate,
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 425000,
        walletId: w1,
        categoryId: foodCat.id,
        transactionDate: txDate,
      );
      await db.transactionDao.recordTransfer(
        amount: 1000000,
        sourceWalletId: w1,
        destinationWalletId: w2,
        adminFee: 2500,
        transactionDate: txDate,
      );

      final summary = await db.budgetReportDao
          .watchMonthlySummary(period)
          .first;
      expect(summary.totalIncome, 3000000);
      expect(summary.totalExpense, 427500);
      expect(summary.netCashflow, 2572500);

      final budgets = await db.budgetReportDao
          .watchMonthlyBudgets(period)
          .first;
      expect(budgets.length, 1);
      expect(budgets.first.spentAmount, 425000);
      expect(budgets.first.health, BudgetHealth.warning);

      await db.budgetReportDao.deleteBudget(budgets.first.budget.id);
      expect(
        await db.budgetReportDao.watchMonthlyBudgets(period).first,
        isEmpty,
      );
    },
  );

  test(
    'copyBudgetsFromPreviousMonth menyalin target tanpa menimpa kategori yang sudah ada',
    () async {
      final cats = await db.categoryDao
          .watchActiveCategories(type: 'expense')
          .first;
      final nov = MonthPeriod(2026, 11);
      final dec = MonthPeriod(2026, 12);

      await db.budgetReportDao.upsertBudget(
        categoryId: cats[0].id,
        period: nov,
        limitAmount: 300000,
      );
      await db.budgetReportDao.upsertBudget(
        categoryId: cats[1].id,
        period: nov,
        limitAmount: 200000,
      );
      await db.budgetReportDao.upsertBudget(
        categoryId: cats[0].id,
        period: dec,
        limitAmount: 450000,
      );

      final copiedCount = await db.budgetReportDao.copyBudgetsFromPreviousMonth(
        dec,
      );
      expect(copiedCount, 1);

      final decBudgets = await db.budgetReportDao
          .watchMonthlyBudgets(dec)
          .first;
      expect(
        decBudgets
            .firstWhere((b) => b.category.id == cats[0].id)
            .budget
            .limitAmount,
        450000,
      );
      expect(
        decBudgets
            .firstWhere((b) => b.category.id == cats[1].id)
            .budget
            .limitAmount,
        200000,
      );
    },
  );

  test(
    'watchMonthlyExpenseBreakdown dan watchMonthlyExpenseTrend menghitung data grafik akurat',
    () async {
      final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      final cats = await db.categoryDao
          .watchActiveCategories(type: 'expense')
          .first;
      final w1 = wallets[0].wallet.id;
      final w2 = wallets[1].wallet.id;

      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 300000,
        walletId: w1,
        categoryId: cats[0].id,
        transactionDate: DateTime(2026, 12, 5).millisecondsSinceEpoch,
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 100000,
        walletId: w1,
        categoryId: cats[1].id,
        transactionDate: DateTime(2026, 10, 15).millisecondsSinceEpoch,
      );
      await db.transactionDao.recordTransfer(
        amount: 500000,
        sourceWalletId: w1,
        destinationWalletId: w2,
        adminFee: 5000,
        transactionDate: DateTime(2026, 11, 12).millisecondsSinceEpoch,
      );

      final breakdown = await db.budgetReportDao
          .watchMonthlyExpenseBreakdown(const MonthPeriod(2026, 12))
          .first;
      expect(breakdown.length, 1);
      expect(breakdown.first.totalAmount, 300000);
      expect(breakdown.first.percentage, closeTo(100.0, 0.01));

      final trend = await db.budgetReportDao
          .watchMonthlyExpenseTrend(const MonthPeriod(2026, 12), months: 6)
          .first;
      expect(trend.length, 6);
      expect(trend.first.period, const MonthPeriod(2026, 7));
      expect(trend.last.period, const MonthPeriod(2026, 12));
      expect(
        trend.firstWhere((p) => p.period == const MonthPeriod(2026, 10)).totalExpense,
        100000,
      );
      expect(
        trend.firstWhere((p) => p.period == const MonthPeriod(2026, 11)).totalExpense,
        5000,
      );
      expect(
        trend.firstWhere((p) => p.period == const MonthPeriod(2026, 12)).totalExpense,
        300000,
      );
    },
  );
}
