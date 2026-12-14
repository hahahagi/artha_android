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

  test('migrasi database v1 -> v2 mempertahankan data, menambah indeks/tabel/seed, dan lolos foreign_key_check', () async {
    final v1File = File.fromUri(directory.uri.resolve('artha_v1.sqlite'));
    final now = DateTime(2026, 12, 1).millisecondsSinceEpoch;
    final v1Executor = NativeDatabase(
      v1File,
      setup: (rawDb) {
        final hasWallets = rawDb
            .select(
              "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'wallets'",
            )
            .isNotEmpty;
        if (hasWallets) {
          return;
        }
        rawDb.execute('PRAGMA foreign_keys = ON;');
        rawDb.execute('''
          CREATE TABLE wallets (
            id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            type TEXT NOT NULL,
            initial_balance INTEGER NOT NULL DEFAULT 0,
            color_hex TEXT NOT NULL,
            icon_name TEXT NOT NULL,
            is_archived INTEGER NOT NULL DEFAULT 0 CHECK (is_archived IN (0, 1)),
            created_at INTEGER NOT NULL
          );
          CREATE TABLE categories (
            id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            type TEXT NOT NULL CHECK (type IN ('income', 'expense')),
            color_hex TEXT NOT NULL,
            icon_name TEXT NOT NULL,
            is_system INTEGER NOT NULL DEFAULT 0 CHECK (is_system IN (0, 1)),
            is_archived INTEGER NOT NULL DEFAULT 0 CHECK (is_archived IN (0, 1)),
            UNIQUE(name, type)
          );
          CREATE TABLE transactions (
            id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
            type TEXT NOT NULL CHECK (type IN ('income', 'expense', 'transfer')),
            amount INTEGER NOT NULL CHECK (amount > 0),
            wallet_id INTEGER NOT NULL REFERENCES wallets(id) ON DELETE RESTRICT,
            destination_wallet_id INTEGER NULL REFERENCES wallets(id) ON DELETE RESTRICT,
            category_id INTEGER NULL REFERENCES categories(id) ON DELETE RESTRICT,
            parent_transfer_id INTEGER NULL REFERENCES transactions(id) ON DELETE CASCADE,
            transaction_date INTEGER NOT NULL,
            note TEXT NULL,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            CHECK ((type = 'transfer' AND destination_wallet_id IS NOT NULL AND destination_wallet_id <> wallet_id AND category_id IS NULL AND parent_transfer_id IS NULL) OR (type IN ('income', 'expense') AND destination_wallet_id IS NULL AND category_id IS NOT NULL)),
            CHECK (parent_transfer_id IS NULL OR type = 'expense')
          );
          CREATE TABLE budgets (
            id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
            category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE RESTRICT,
            period_month TEXT NOT NULL,
            limit_amount INTEGER NOT NULL CHECK (limit_amount > 0),
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            UNIQUE(category_id, period_month)
          );
          CREATE INDEX idx_tx_date_type ON transactions (transaction_date, type);
          CREATE INDEX idx_tx_wallet ON transactions (wallet_id);
          CREATE INDEX idx_tx_dest_wallet ON transactions (destination_wallet_id);
          CREATE INDEX idx_tx_category_date ON transactions (category_id, transaction_date);
          CREATE INDEX idx_tx_parent_transfer ON transactions (parent_transfer_id);

          INSERT INTO wallets (id, name, type, initial_balance, color_hex, icon_name, is_archived, created_at)
          VALUES
            (1, 'Tunai', 'cash', 500000, '#1F6E58', 'payments', 0, $now),
            (2, 'BCA', 'bank', 1000000, '#2B617A', 'account_balance', 0, $now);

          INSERT INTO categories (id, name, type, color_hex, icon_name, is_system, is_archived)
          VALUES
            (1, 'Makan & Minum', 'expense', '#EC6280', 'restaurant', 0, 0),
            (2, 'Biaya Admin', 'expense', '#925B00', 'receipt_long', 1, 0);

          INSERT INTO transactions (id, type, amount, wallet_id, destination_wallet_id, category_id, parent_transfer_id, transaction_date, note, created_at, updated_at)
          VALUES
            (1, 'expense', 50000, 1, NULL, 1, NULL, $now, 'Nasi padang', $now, $now),
            (2, 'transfer', 100000, 2, 1, NULL, NULL, $now, 'Tarik tunai', $now, $now),
            (3, 'expense', 2500, 2, NULL, 2, 2, $now, 'Biaya admin transfer', $now, $now);

          INSERT INTO budgets (id, category_id, period_month, limit_amount, created_at, updated_at)
          VALUES (1, 1, '2026-12', 400000, $now, $now);

          PRAGMA user_version = 1;
        ''');
      },
    );

    await db.close();
    db = AppDatabase(v1Executor);
    final upgradedDb = db;

    final wallets = await upgradedDb.walletDao.watchActiveWalletsWithBalance().first;
    expect(wallets.singleWhere((w) => w.wallet.id == 1).currentBalance, 550000);
    expect(wallets.singleWhere((w) => w.wallet.id == 2).currentBalance, 897500);

    final txs = await upgradedDb.select(upgradedDb.transactions).get();
    expect(txs.length, 3);
    expect(txs.every((t) => t.debtId == null && t.debtEntryKind == null), isTrue);

    final budgets = await upgradedDb.budgetReportDao
        .watchMonthlyBudgets(MonthPeriod(2026, 12))
        .first;
    expect(budgets.single.spentAmount, 50000);

    final categories = await upgradedDb.select(upgradedDb.categories).get();
    expect(
      categories.any((c) => c.name == 'Cicilan & Utang' && c.type == 'expense' && !c.isSystem),
      isTrue,
    );

    final fkCheck = await upgradedDb.customSelect('PRAGMA foreign_key_check;').get();
    expect(fkCheck, isEmpty);

    final txIndexes = (await upgradedDb
            .customSelect("PRAGMA index_list('transactions');")
            .get())
        .map((r) => r.read<String>('name'))
        .toSet();
    expect(
      txIndexes,
      containsAll([
        'idx_tx_date_type',
        'idx_tx_wallet',
        'idx_tx_dest_wallet',
        'idx_tx_category_date',
        'idx_tx_parent_transfer',
        'idx_tx_debt',
      ]),
    );

    final debtIndexes = (await upgradedDb
            .customSelect("PRAGMA index_list('debts');")
            .get())
        .map((r) => r.read<String>('name'))
        .toSet();
    expect(debtIndexes, contains('idx_debts_active'));

    // Pastikan operasi v2 berjalan normal di atas DB hasil migrasi
    final debtId = await upgradedDb.debtDao.createDebt(
      direction: 'payable',
      partyName: 'Pasca Migrasi',
      totalAmount: 100000,
      affectWalletNow: false,
    );
    await upgradedDb.debtDao.recordDebtPayment(
      debtId: debtId,
      amount: 50000,
      walletId: 1,
      transactionDate: now,
    );
    final summary = await upgradedDb.debtDao.watchActiveDebtSummary().first;
    expect(summary.totalPayableRemaining, 50000);
  });
}
