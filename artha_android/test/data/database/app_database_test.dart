import 'dart:io';

import 'package:artha_android/core/utils/currency_formatter.dart';
import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late Directory directory;
  late File file;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('artha_test_');
    file = File.fromUri(directory.uri.resolve('artha.sqlite'));
    db = AppDatabase(NativeDatabase(file));
  });

  tearDown(() async {
    await db.close();
    await directory.delete(recursive: true);
  });

  test('formatRupiah dan MonthPeriod menghasilkan nilai akurat', () {
    expect(formatRupiah(1250000), 'Rp 1.250.000');
    expect(formatRupiah(-50000), '-Rp 50.000');
    expect(parseRupiahInput('Rp 75.500'), 75500);

    final dec2026 = MonthPeriod(2026, 12);
    expect(dec2026.toKey(), '2026-12');
    expect(dec2026.previous().toKey(), '2026-11');
    expect(dec2026.next().toKey(), '2027-01');
  });

  test('database mengaktifkan foreign_keys dan mengisi seed default', () async {
    final fkResult = await db.customSelect('PRAGMA foreign_keys;').getSingle();
    expect(fkResult.read<int>('foreign_keys'), 1);

    final categories = await db.select(db.categories).get();
    expect(
      categories.any((c) => c.name == 'Biaya Admin' && c.isSystem),
      isTrue,
    );

    final wallets = await db.select(db.wallets).get();
    expect(wallets.length, greaterThanOrEqualTo(2));
  });

  test('data keuangan bertahan saat file database dibuka ulang', () async {
    final wallet = await db.walletDao.createWallet(
      name: 'Dompet belanja',
      type: 'cash',
      initialBalance: 200000,
      colorHex: '#F0AE31',
      iconName: 'savings',
    );
    final category = await db.categoryDao.createCategory(
      name: 'Belanja mingguan',
      type: 'expense',
      colorHex: '#EC6280',
      iconName: 'shopping_bag',
    );
    const month = MonthPeriod(2026, 12);
    await db.transactionDao.recordSingleTransaction(
      type: 'expense',
      amount: 50000,
      walletId: wallet,
      categoryId: category,
      transactionDate: month.startInclusive().millisecondsSinceEpoch,
      note: 'Pasar',
    );
    await db.budgetReportDao.upsertBudget(
      categoryId: category,
      period: month,
      limitAmount: 100000,
    );
    await db.close();
    db = AppDatabase(NativeDatabase(file));

    final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
    final savedWallet = wallets.singleWhere((w) => w.wallet.id == wallet);
    expect(savedWallet.wallet.name, 'Dompet belanja');
    expect(savedWallet.currentBalance, 150000);
    final budget =
        (await db.budgetReportDao.watchMonthlyBudgets(month).first).single;
    expect(budget.category.name, 'Belanja mingguan');
    expect(budget.budget.limitAmount, 100000);
    expect(budget.spentAmount, 50000);
    expect((await db.select(db.transactions).getSingle()).note, 'Pasar');
  });

  test('CHECK constraint menolak transfer tanpa destinationWalletId', () async {
    final wallet = (await db.select(db.wallets).get()).first;
    final now = DateTime(2026, 12, 7).millisecondsSinceEpoch;

    expect(
      () => db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              type: 'transfer',
              amount: 10000,
              walletId: wallet.id,
              transactionDate: now,
              createdAt: now,
              updatedAt: now,
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });
}
