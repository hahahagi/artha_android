import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/data/database/daos/debt_dao.dart';
import 'package:artha_android/data/database/daos/transaction_dao.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late int cashWalletId;
  late int bankWalletId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    cashWalletId = await db.walletDao.createWallet(
      name: 'Dompet Uji',
      type: 'cash',
      initialBalance: 1000000,
      colorHex: '#1F6E58',
      iconName: 'payments',
    );
    bankWalletId = await db.walletDao.createWallet(
      name: 'Bank Uji',
      type: 'bank',
      initialBalance: 2000000,
      colorHex: '#2B617A',
      iconName: 'account_balance',
    );
  });

  tearDown(() async {
    await db.close();
  });

  Future<int> walletBalance(int walletId) async {
    final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
    return wallets.singleWhere((w) => w.wallet.id == walletId).currentBalance;
  }

  test('PayLater cicilan mencatat expense saat bayar dan menghitung sisa dinamis', () async {
    final period = MonthPeriod(2026, 12);
    final txDate = period.startInclusive().millisecondsSinceEpoch;

    final debtId = await db.debtDao.createDebt(
      direction: 'payable',
      partyName: 'SPayLater',
      totalAmount: 300000,
      installmentCount: 3,
      affectWalletNow: false,
      note: 'Beli monitor',
    );

    expect(await walletBalance(cashWalletId), 1000000);
    var summary = await db.debtDao.watchActiveDebtSummary().first;
    expect(summary.totalPayableRemaining, 300000);
    expect(summary.activePayableCount, 1);

    final pay1Id = await db.debtDao.recordDebtPayment(
      debtId: debtId,
      amount: 100000,
      walletId: cashWalletId,
      transactionDate: txDate,
      note: 'Cicilan 1',
    );

    expect(await walletBalance(cashWalletId), 900000);
    final pay1Tx = (await db.select(db.transactions).get())
        .singleWhere((t) => t.id == pay1Id);
    expect(pay1Tx.type, 'expense');
    expect(pay1Tx.debtId, debtId);
    expect(pay1Tx.debtEntryKind, 'payment');

    final cicilanCat = (await db.select(db.categories).get())
        .singleWhere((c) => c.name == 'Cicilan & Utang');
    expect(pay1Tx.categoryId, cicilanCat.id);

    final cashflow = await db.budgetReportDao.watchMonthlySummary(period).first;
    expect(cashflow.totalExpense, 100000);

    var progress = (await db.debtDao.watchDebtsWithProgress().first).single;
    expect(progress.debt.paymentCountsAsExpense, isTrue);
    expect(progress.paidAmount, 100000);
    expect(progress.remainingAmount, 200000);
    expect(progress.paidInstallments, 1);
    expect(progress.isSettled, isFalse);

    await db.debtDao.recordDebtPayment(
      debtId: debtId,
      amount: 200000,
      walletId: cashWalletId,
      transactionDate: txDate,
    );

    progress = (await db.debtDao.watchDebtsWithProgress().first).single;
    expect(progress.remainingAmount, 0);
    expect(progress.paidInstallments, 2);
    expect(progress.isSettled, isTrue);

    summary = await db.debtDao.watchActiveDebtSummary().first;
    expect(summary.totalPayableRemaining, 0);
    expect(summary.hasActiveDebts, isFalse);

    await expectLater(
      db.debtDao.recordDebtPayment(
        debtId: debtId,
        amount: 10000,
        walletId: cashWalletId,
        transactionDate: txDate,
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('utang tunai (saldo awal ON) memengaruhi saldo dompet dan netral terhadap budget', () async {
    final period = MonthPeriod(2026, 12);
    final txDate = period.startInclusive().millisecondsSinceEpoch;

    final debtId = await db.debtDao.createDebt(
      direction: 'payable',
      partyName: 'Budi',
      totalAmount: 500000,
      affectWalletNow: true,
      walletId: cashWalletId,
      transactionDate: txDate,
      note: 'Pinjam tunai',
    );

    expect(await walletBalance(cashWalletId), 1500000);

    await db.debtDao.recordDebtPayment(
      debtId: debtId,
      amount: 200000,
      walletId: bankWalletId,
      transactionDate: txDate,
    );

    expect(await walletBalance(bankWalletId), 1800000);
    final cashflow = await db.budgetReportDao.watchMonthlySummary(period).first;
    expect(cashflow.totalIncome, 0);
    expect(cashflow.totalExpense, 0);

    final txs = await db.transactionDao
        .watchTransactions(const TransactionFilter())
        .first;
    final debtDetails = txs.where((d) => d.transaction.debtId == debtId).toList();
    expect(debtDetails.length, 2);
    expect(debtDetails.every((d) => d.debt?.partyName == 'Budi'), isTrue);

    final searched = await db.transactionDao
        .watchTransactions(const TransactionFilter(searchQuery: 'budi'))
        .first;
    expect(searched.length, 2);
  });

  test('piutang (receivable) saldo awal ON & OFF bekerja benar dan netral budget', () async {
    final period = MonthPeriod(2026, 12);
    final txDate = period.startInclusive().millisecondsSinceEpoch;

    final receivableNewId = await db.debtDao.createDebt(
      direction: 'receivable',
      partyName: 'Andi',
      totalAmount: 250000,
      affectWalletNow: true,
      walletId: cashWalletId,
      transactionDate: txDate,
    );
    expect(await walletBalance(cashWalletId), 750000);

    await db.debtDao.recordDebtPayment(
      debtId: receivableNewId,
      amount: 100000,
      walletId: bankWalletId,
      transactionDate: txDate,
    );
    expect(await walletBalance(bankWalletId), 2100000);

    final receivableOldId = await db.debtDao.createDebt(
      direction: 'receivable',
      partyName: 'Citra',
      totalAmount: 150000,
      affectWalletNow: false,
    );
    expect(await walletBalance(cashWalletId), 750000);

    await db.debtDao.recordDebtPayment(
      debtId: receivableOldId,
      amount: 150000,
      walletId: cashWalletId,
      transactionDate: txDate,
    );
    expect(await walletBalance(cashWalletId), 900000);

    final summary = await db.debtDao.watchActiveDebtSummary().first;
    expect(summary.totalReceivableRemaining, 150000);
    expect(summary.activeReceivableCount, 1);

    final cashflow = await db.budgetReportDao.watchMonthlySummary(period).first;
    expect(cashflow.totalIncome, 0);
    expect(cashflow.totalExpense, 0);
  });

  test('hapus payment mengembalikan sisa utang sedangkan hapus disbursement ditolak', () async {
    final txDate = DateTime(2026, 12, 10).millisecondsSinceEpoch;
    final debtId = await db.debtDao.createDebt(
      direction: 'payable',
      partyName: 'Siti',
      totalAmount: 400000,
      affectWalletNow: true,
      walletId: cashWalletId,
      transactionDate: txDate,
    );

    final payId = await db.debtDao.recordDebtPayment(
      debtId: debtId,
      amount: 400000,
      walletId: cashWalletId,
      transactionDate: txDate,
    );

    var progress = (await db.debtDao.watchDebtsWithProgress().first).single;
    expect(progress.isSettled, isTrue);
    expect(progress.remainingAmount, 0);
    expect(await walletBalance(cashWalletId), 1000000);

    final disbursementTx = (await db.select(db.transactions).get()).singleWhere(
      (t) => t.debtId == debtId && t.debtEntryKind == 'disbursement',
    );

    await expectLater(
      db.transactionDao.deleteTransaction(disbursementTx.id),
      throwsA(isA<StateError>()),
    );

    await db.transactionDao.deleteTransaction(payId);
    progress = (await db.debtDao.watchDebtsWithProgress().first).single;
    expect(progress.isSettled, isFalse);
    expect(progress.paidAmount, 0);
    expect(progress.remainingAmount, 400000);
    expect(await walletBalance(cashWalletId), 1400000);
  });

  test('markDebtClosed melunasi manual dan deleteOrArchiveDebt membedakan hard delete vs archive', () async {
    final txDate = DateTime(2026, 12, 10).millisecondsSinceEpoch;

    final unusedDebtId = await db.debtDao.createDebt(
      direction: 'payable',
      partyName: 'Tanpa Transaksi',
      totalAmount: 100000,
      affectWalletNow: false,
    );
    final hardDeleted = await db.debtDao.deleteOrArchiveDebt(unusedDebtId);
    expect(hardDeleted, isTrue);
    expect(
      await (db.select(db.debts)..where((d) => d.id.equals(unusedDebtId)))
          .getSingleOrNull(),
      isNull,
    );

    final linkedDebtId = await db.debtDao.createDebt(
      direction: 'payable',
      partyName: 'Toko A',
      totalAmount: 500000,
      affectWalletNow: false,
    );
    await db.debtDao.recordDebtPayment(
      debtId: linkedDebtId,
      amount: 100000,
      walletId: cashWalletId,
      transactionDate: txDate,
    );

    await db.debtDao.markDebtClosed(linkedDebtId);
    final settledList = await db.debtDao
        .watchDebtsWithProgress(const DebtFilter(isSettled: true))
        .first;
    expect(settledList.length, 1);
    expect(settledList.single.debt.id, linkedDebtId);
    expect(settledList.single.effectiveRemaining, 0);

    final activeSummary = await db.debtDao.watchActiveDebtSummary().first;
    expect(activeSummary.hasActiveDebts, isFalse);

    final archivedResult = await db.debtDao.deleteOrArchiveDebt(linkedDebtId);
    expect(archivedResult, isFalse);

    final archivedRow = await (db.select(db.debts)
          ..where((d) => d.id.equals(linkedDebtId)))
        .getSingle();
    expect(archivedRow.isArchived, isTrue);
    expect(await db.debtDao.watchDebtsWithProgress().first, isEmpty);
  });

  test('deleteDebtPermanently menghapus transaksi terkait secara atomik dan mengembalikan saldo dompet', () async {
    final txDate = DateTime(2026, 12, 10).millisecondsSinceEpoch;
    final debtId = await db.debtDao.createDebt(
      direction: 'payable',
      partyName: 'Dina',
      totalAmount: 500000,
      affectWalletNow: true,
      walletId: cashWalletId,
      transactionDate: txDate,
    );
    await db.debtDao.recordDebtPayment(
      debtId: debtId,
      amount: 200000,
      walletId: bankWalletId,
      transactionDate: txDate,
    );

    expect(await walletBalance(cashWalletId), 1500000);
    expect(await walletBalance(bankWalletId), 1800000);
    expect(await db.debtDao.countDebtTransactions(debtId), 2);

    final deletedTxCount = await db.debtDao.deleteDebtPermanently(debtId);
    expect(deletedTxCount, 2);
    expect(
      await (db.select(db.debts)..where((d) => d.id.equals(debtId)))
          .getSingleOrNull(),
      isNull,
    );
    expect(
      await (db.select(db.transactions)..where((t) => t.debtId.equals(debtId)))
          .get(),
      isEmpty,
    );
    expect(await walletBalance(cashWalletId), 1000000);
    expect(await walletBalance(bankWalletId), 2000000);
  });

  test('restoreDebt, watchArchivedDebtsWithProgress, watchDebtById, dan reopenDebt bekerja akurat', () async {
    final txDate = DateTime(2026, 12, 10).millisecondsSinceEpoch;
    final debtId = await db.debtDao.createDebt(
      direction: 'payable',
      partyName: 'Eko',
      totalAmount: 300000,
      affectWalletNow: false,
    );
    await db.debtDao.recordDebtPayment(
      debtId: debtId,
      amount: 100000,
      walletId: cashWalletId,
      transactionDate: txDate,
    );

    await db.debtDao.markDebtClosed(debtId);
    var detail = await db.debtDao.watchDebtById(debtId).first;
    expect(detail?.debt.closedAt, isNotNull);
    expect(detail?.isSettled, isTrue);

    await db.debtDao.reopenDebt(debtId);
    detail = await db.debtDao.watchDebtById(debtId).first;
    expect(detail?.debt.closedAt, isNull);
    expect(detail?.isSettled, isFalse);

    await db.debtDao.deleteOrArchiveDebt(debtId);
    final archived = await db.debtDao.watchArchivedDebtsWithProgress().first;
    expect(archived.map((e) => e.debt.id), [debtId]);

    detail = await db.debtDao.watchDebtById(debtId).first;
    expect(detail?.debt.isArchived, isTrue);

    await db.debtDao.restoreDebt(debtId);
    expect(await db.debtDao.watchArchivedDebtsWithProgress().first, isEmpty);
    final active = await db.debtDao.watchDebtsWithProgress().first;
    expect(active.map((e) => e.debt.id), [debtId]);
  });

  test('recordDebtPayment memblokir overpayment, menolak dompet arsip, dan fallback kategori aktif', () async {
    final txDate = DateTime(2026, 12, 10).millisecondsSinceEpoch;
    final debtId = await db.debtDao.createDebt(
      direction: 'payable',
      partyName: 'Fajar',
      totalAmount: 200000,
      affectWalletNow: false,
    );
    await db.debtDao.recordDebtPayment(
      debtId: debtId,
      amount: 150000,
      walletId: cashWalletId,
      transactionDate: txDate,
    );

    await expectLater(
      db.debtDao.recordDebtPayment(
        debtId: debtId,
        amount: 60000,
        walletId: cashWalletId,
        transactionDate: txDate,
      ),
      throwsA(isA<ArgumentError>()),
    );

    // Arsipkan dompet bersaldo 0 lalu pastikan createDebt & recordDebtPayment menolaknya
    final zeroWalletId = await db.walletDao.createWallet(
      name: 'Kosong',
      type: 'cash',
      initialBalance: 0,
      colorHex: '#1F6E58',
      iconName: 'payments',
    );
    await db.transactionDao.recordSingleTransaction(
      type: 'income',
      amount: 50000,
      walletId: zeroWalletId,
      categoryId: (await db.categoryDao.watchActiveCategories(type: 'income').first)
          .first
          .id,
      transactionDate: txDate,
    );
    await db.transactionDao.recordSingleTransaction(
      type: 'expense',
      amount: 50000,
      walletId: zeroWalletId,
      categoryId: (await db.categoryDao.watchActiveCategories(type: 'expense').first)
          .first
          .id,
      transactionDate: txDate,
    );
    expect(await db.walletDao.deleteOrArchiveWallet(zeroWalletId), isFalse);

    await expectLater(
      db.debtDao.createDebt(
        direction: 'payable',
        partyName: 'Gita',
        totalAmount: 50000,
        affectWalletNow: true,
        walletId: zeroWalletId,
      ),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      db.debtDao.recordDebtPayment(
        debtId: debtId,
        amount: 50000,
        walletId: zeroWalletId,
        transactionDate: txDate,
      ),
      throwsA(isA<StateError>()),
    );

    // Arsipkan kategori default 'Cicilan & Utang' dan pastikan fallback ke kategori pengeluaran aktif lain
    final cicilanCat = (await db.select(db.categories).get())
        .singleWhere((c) => c.name == 'Cicilan & Utang');
    await (db.update(db.categories)..where((c) => c.id.equals(cicilanCat.id)))
        .write(const CategoriesCompanion(isArchived: Value(true)));

    final payTxId = await db.debtDao.recordDebtPayment(
      debtId: debtId,
      amount: 50000,
      walletId: cashWalletId,
      transactionDate: txDate,
    );
    final payTx = (await db.select(db.transactions).get())
        .singleWhere((t) => t.id == payTxId);
    expect(payTx.categoryId, isNot(cicilanCat.id));
    final usedCat = (await db.select(db.categories).get())
        .singleWhere((c) => c.id == payTx.categoryId);
    expect(usedCat.type, 'expense');
    expect(usedCat.isArchived, isFalse);
  });

  test('archiveDebt selalu memindahkan utang 0 transaksi ke arsip tanpa menghapus', () async {
    final debtId = await db.debtDao.createDebt(
      direction: 'payable',
      partyName: 'Warung Bu Sari',
      totalAmount: 250000,
      affectWalletNow: false,
    );

    await db.debtDao.archiveDebt(debtId);

    final row = await (db.select(db.debts)..where((d) => d.id.equals(debtId)))
        .getSingleOrNull();
    expect(row, isNotNull);
    expect(row!.isArchived, isTrue);

    final activeList = await db.debtDao.watchDebtsWithProgress().first;
    expect(activeList.any((d) => d.debt.id == debtId), isFalse);

    final archivedList = await db.debtDao.watchArchivedDebtsWithProgress().first;
    expect(archivedList.any((d) => d.debt.id == debtId), isTrue);
  });
}
