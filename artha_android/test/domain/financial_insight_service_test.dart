import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/domain/models/financial_insight_models.dart';
import 'package:artha_android/domain/services/financial_insight_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late FinancialInsightService service;
  late int walletA;
  late int walletB;
  late int incomeCatId;
  late int foodCatId;
  late int transportCatId;
  late int shoppingCatId;
  late int leisureCatId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    service = FinancialInsightService(db);

    final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
    walletA = wallets[0].wallet.id;
    walletB = wallets[1].wallet.id;

    incomeCatId = (await db.categoryDao
            .watchActiveCategories(type: 'income')
            .first)
        .first
        .id;
    final expenseCats = await db.categoryDao
        .watchActiveCategories(type: 'expense')
        .first;
    foodCatId = expenseCats[0].id;
    transportCatId = expenseCats[1].id;
    shoppingCatId = expenseCats[2].id;
    leisureCatId = expenseCats[3].id;
  });

  tearDown(() async {
    await db.close();
  });

  test('1. periode tanpa pemasukan & pengeluaran menghasilkan noData', () async {
    final report = await service.computeMonthlyInsight(
      MonthPeriod(2026, 12),
      now: DateTime(2026, 12, 15),
    );

    expect(report.status, InsightHealthStatus.noData);
    expect(report.status.label, 'Belum Ada Catatan');
    expect(report.totalIncome, 0);
    expect(report.totalExpense, 0);
    expect(report.netCashflow, 0);
    expect(report.savingsRatePercent, isNull);
    expect(report.topCategories, isEmpty);
    expect(report.largestExpense, isNull);
  });

  test(
    '2. surplus 30% tanpa overbudget menghasilkan frugal dan topCategories maksimal 3 terurut menurun',
    () async {
      final date = DateTime(2026, 12, 10).millisecondsSinceEpoch;
      await db.transactionDao.recordSingleTransaction(
        type: 'income',
        amount: 5000000,
        walletId: walletA,
        categoryId: incomeCatId,
        transactionDate: date,
        note: 'Gaji',
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 1500000,
        walletId: walletA,
        categoryId: foodCatId,
        transactionDate: date,
        note: 'Belanja dapur',
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 1000000,
        walletId: walletA,
        categoryId: transportCatId,
        transactionDate: date,
        note: 'BBM',
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 700000,
        walletId: walletA,
        categoryId: shoppingCatId,
        transactionDate: date,
        note: 'Baju',
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 300000,
        walletId: walletA,
        categoryId: leisureCatId,
        transactionDate: date,
        note: 'Nonton',
      );
      await db.budgetReportDao.upsertBudget(
        categoryId: foodCatId,
        period: MonthPeriod(2026, 12),
        limitAmount: 2500000,
      );

      final report = await service.computeMonthlyInsight(
        MonthPeriod(2026, 12),
        now: DateTime(2026, 12, 10),
      );

      expect(report.status, InsightHealthStatus.frugal);
      expect(report.status.label, 'Hemat');
      expect(report.totalIncome, 5000000);
      expect(report.totalExpense, 3500000);
      expect(report.netCashflow, 1500000);
      expect(report.savingsRatePercent, closeTo(30.0, 0.001));
      expect(report.dailyAverageExpense, 350000);
      expect(report.topCategories, hasLength(3));
      expect(report.topCategories[0].amount, 1500000);
      expect(report.topCategories[1].amount, 1000000);
      expect(report.topCategories[2].amount, 700000);
      expect(report.largestExpense?.amount, 1500000);
      expect(report.safeBudgetCount, 1);
      expect(report.warningBudgetCount, 0);
      expect(report.overBudgetCount, 0);
    },
  );

  test(
    '3. surplus 12% tanpa overbudget atau overbudget saat savings >= 10% menghasilkan tight (Mepet)',
    () async {
      final novDate = DateTime(2026, 11, 10).millisecondsSinceEpoch;
      // Case A: surplus 12% tanpa overbudget
      await db.transactionDao.recordSingleTransaction(
        type: 'income',
        amount: 1000000,
        walletId: walletA,
        categoryId: incomeCatId,
        transactionDate: novDate,
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 880000,
        walletId: walletA,
        categoryId: foodCatId,
        transactionDate: novDate,
      );

      final reportA = await service.computeMonthlyInsight(
        MonthPeriod(2026, 11),
        now: DateTime(2026, 12, 20),
      );
      expect(reportA.status, InsightHealthStatus.tight);
      expect(reportA.status.label, 'Mepet');
      expect(reportA.savingsRatePercent, closeTo(12.0, 0.001));

      // Case B: overbudget 1 kategori saat savings rate masih 25% (>= 10%)
      final decDate = DateTime(2026, 12, 10).millisecondsSinceEpoch;
      await db.transactionDao.recordSingleTransaction(
        type: 'income',
        amount: 4000000,
        walletId: walletA,
        categoryId: incomeCatId,
        transactionDate: decDate,
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 3000000,
        walletId: walletA,
        categoryId: foodCatId,
        transactionDate: decDate,
      );
      await db.budgetReportDao.upsertBudget(
        categoryId: foodCatId,
        period: MonthPeriod(2026, 12),
        limitAmount: 2500000, // 120% -> overbudget
      );

      final reportB = await service.computeMonthlyInsight(
        MonthPeriod(2026, 12),
        now: DateTime(2026, 12, 10),
      );
      expect(reportB.status, InsightHealthStatus.tight);
      expect(reportB.status.label, 'Mepet');
      expect(reportB.overBudgetCount, 1);
    },
  );

  test(
    '3b. rasio tabungan 53% dengan warningBudgetCount == 3 (>= 80%..100%) dan overBudgetCount == 0 tetap Hemat',
    () async {
      final date = DateTime(2026, 12, 10).millisecondsSinceEpoch;
      await db.transactionDao.recordSingleTransaction(
        type: 'income',
        amount: 10000000,
        walletId: walletA,
        categoryId: incomeCatId,
        transactionDate: date,
      );
      // Total pengeluaran = 4.700.000 -> rasio tabungan = 53%
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 2000000,
        walletId: walletA,
        categoryId: foodCatId,
        transactionDate: date,
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 1600000,
        walletId: walletA,
        categoryId: transportCatId,
        transactionDate: date,
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 1100000,
        walletId: walletA,
        categoryId: shoppingCatId,
        transactionDate: date,
      );
      // 3 budget pada rentang peringatan 80%..100%
      await db.budgetReportDao.upsertBudget(
        categoryId: foodCatId,
        period: MonthPeriod(2026, 12),
        limitAmount: 2500000, // 80.0%
      );
      await db.budgetReportDao.upsertBudget(
        categoryId: transportCatId,
        period: MonthPeriod(2026, 12),
        limitAmount: 1800000, // 88.9%
      );
      await db.budgetReportDao.upsertBudget(
        categoryId: shoppingCatId,
        period: MonthPeriod(2026, 12),
        limitAmount: 1100000, // 100.0%
      );

      final report = await service.computeMonthlyInsight(
        MonthPeriod(2026, 12),
        now: DateTime(2026, 12, 10),
      );

      expect(report.savingsRatePercent, closeTo(53.0, 0.001));
      expect(report.warningBudgetCount, 3);
      expect(report.overBudgetCount, 0);
      expect(report.status, InsightHealthStatus.frugal);
      expect(report.status.label, 'Hemat');
    },
  );

  test(
    '4. defisit, income 0 + expense > 0, atau overbudget saat savings < 10% menghasilkan overspending',
    () async {
      // Case A: defisit
      final octDate = DateTime(2026, 10, 5).millisecondsSinceEpoch;
      await db.transactionDao.recordSingleTransaction(
        type: 'income',
        amount: 1000000,
        walletId: walletA,
        categoryId: incomeCatId,
        transactionDate: octDate,
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 1200000,
        walletId: walletA,
        categoryId: foodCatId,
        transactionDate: octDate,
      );
      expect(
        (await service.computeMonthlyInsight(MonthPeriod(2026, 10))).status,
        InsightHealthStatus.overspending,
      );

      // Case B: income 0 + expense > 0
      final novDate = DateTime(2026, 11, 5).millisecondsSinceEpoch;
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 50000,
        walletId: walletA,
        categoryId: foodCatId,
        transactionDate: novDate,
      );
      expect(
        (await service.computeMonthlyInsight(MonthPeriod(2026, 11))).status,
        InsightHealthStatus.overspending,
      );

      // Case C: overbudget saat savings rate < 10%
      final decDate = DateTime(2026, 12, 5).millisecondsSinceEpoch;
      await db.transactionDao.recordSingleTransaction(
        type: 'income',
        amount: 1000000,
        walletId: walletA,
        categoryId: incomeCatId,
        transactionDate: decDate,
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 950000, // savings 5%
        walletId: walletA,
        categoryId: foodCatId,
        transactionDate: decDate,
      );
      await db.budgetReportDao.upsertBudget(
        categoryId: foodCatId,
        period: MonthPeriod(2026, 12),
        limitAmount: 500000, // overbudget
      );
      final reportC = await service.computeMonthlyInsight(
        MonthPeriod(2026, 12),
        now: DateTime(2026, 12, 15),
      );
      expect(reportC.status, InsightHealthStatus.overspending);
      expect(reportC.status.label, 'Boros');
      expect(reportC.overBudgetCount, 1);
    },
  );

  test(
    '5. mengecualikan pokok transfer/debt_in/debt_out, tetap hitung biaya admin, dan hitung MoM akurat',
    () async {
      final novDate = DateTime(2026, 11, 15).millisecondsSinceEpoch;
      final decDate = DateTime(2026, 12, 15).millisecondsSinceEpoch;

      // Nov baseline: 1.000.000 food
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 1000000,
        walletId: walletA,
        categoryId: foodCatId,
        transactionDate: novDate,
      );

      // Dec: income 3.000.000, food 1.400.000, transfer 500.000 + admin fee 2.500, debt_in 2.000.000, debt_out 500.000
      await db.transactionDao.recordSingleTransaction(
        type: 'income',
        amount: 3000000,
        walletId: walletA,
        categoryId: incomeCatId,
        transactionDate: decDate,
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 1400000,
        walletId: walletA,
        categoryId: foodCatId,
        transactionDate: decDate,
      );
      await db.transactionDao.recordTransfer(
        amount: 500000,
        sourceWalletId: walletA,
        destinationWalletId: walletB,
        adminFee: 2500,
        transactionDate: decDate,
      );
      final payableId = await db.debtDao.createDebt(
        direction: 'payable',
        partyName: 'Teman',
        totalAmount: 2000000,
        affectWalletNow: true,
        walletId: walletA,
        transactionDate: decDate,
      );
      await db.debtDao.recordDebtPayment(
        debtId: payableId,
        amount: 500000,
        walletId: walletA,
        transactionDate: decDate,
      );

      final report = await service.computeMonthlyInsight(
        MonthPeriod(2026, 12),
        now: DateTime(2026, 12, 31),
      );

      expect(report.totalIncome, 3000000);
      expect(report.totalExpense, 1402500);
      expect(report.netCashflow, 1597500);
      expect(report.previousPeriodExpense, 1000000);
      expect(report.expenseDeltaAmount, 402500);
      expect(report.expenseDeltaPercent, closeTo(40.25, 0.001));
      expect(report.topCategoryIncrease, isNotNull);
      expect(report.topCategoryIncrease!.deltaAmount, 400000);
      expect(report.topCategoryIncrease!.deltaPercent, closeTo(40.0, 0.001));
      expect(report.activePayableRemaining, 1500000);
    },
  );

  test(
    '6. dataFingerprint berubah deterministik saat transaksi ditambah/diedit atau limit budget berubah',
    () async {
      final period = MonthPeriod(2026, 12);
      final date = DateTime(2026, 12, 10).millisecondsSinceEpoch;
      final txId = await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 100000,
        walletId: walletA,
        categoryId: foodCatId,
        transactionDate: date,
      );

      final fp1 = (await service.computeMonthlyInsight(period)).dataFingerprint;
      final fp1Repeat =
          (await service.computeMonthlyInsight(period)).dataFingerprint;
      expect(fp1, fp1Repeat);

      await db.transactionDao.updateSingleTransaction(
        txId,
        type: 'expense',
        amount: 150000,
        walletId: walletA,
        categoryId: foodCatId,
        transactionDate: date,
      );
      final fp2 = (await service.computeMonthlyInsight(period)).dataFingerprint;
      expect(fp2, isNot(fp1));

      await db.budgetReportDao.upsertBudget(
        categoryId: foodCatId,
        period: period,
        limitAmount: 500000,
      );
      final fp3 = (await service.computeMonthlyInsight(period)).dataFingerprint;
      expect(fp3, isNot(fp2));

      await db.budgetReportDao.upsertBudget(
        categoryId: foodCatId,
        period: period,
        limitAmount: 600000,
      );
      final fp4 = (await service.computeMonthlyInsight(period)).dataFingerprint;
      expect(fp4, isNot(fp3));
    },
  );
}
