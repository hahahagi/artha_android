import 'dart:convert';
import 'dart:io';

import 'package:artha_android/data/backup/json_backup_service.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('artha_mig_v4_');
  });

  tearDown(() async {
    await directory.delete(recursive: true);
  });

  test('AppDatabase.schemaVersion adalah 5', () async {
    final db = AppDatabase(NativeDatabase.memory());
    try {
      expect(db.schemaVersion, 5);
    } finally {
      await db.close();
    }
  });

  test(
    'migrasi database v3 -> v4 mempertahankan data lama dan membuat recurring_rules serta pending_transactions',
    () async {
      final v3File = File.fromUri(directory.uri.resolve('artha_v3.sqlite'));
      final now = DateTime(2026, 12, 15).millisecondsSinceEpoch;
      final v3Executor = NativeDatabase(
        v3File,
        setup: (rawDb) {
          final hasWallets = rawDb
              .select(
                "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'wallets'",
              )
              .isNotEmpty;
          if (hasWallets) return;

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
              exclude_from_operational_balance INTEGER NOT NULL DEFAULT 0 CHECK (exclude_from_operational_balance IN (0, 1)),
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
            CREATE TABLE debts (
              id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
              direction TEXT NOT NULL CHECK (direction IN ('payable', 'receivable')),
              party_name TEXT NOT NULL,
              total_amount INTEGER NOT NULL CHECK (total_amount > 0),
              installment_count INTEGER NULL CHECK (installment_count IS NULL OR installment_count >= 1),
              due_date INTEGER NULL,
              payment_counts_as_expense INTEGER NOT NULL DEFAULT 0 CHECK (payment_counts_as_expense IN (0, 1)),
              note TEXT NULL,
              closed_at INTEGER NULL,
              is_archived INTEGER NOT NULL DEFAULT 0 CHECK (is_archived IN (0, 1)),
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL,
              CHECK (direction = 'payable' OR payment_counts_as_expense = 0)
            );
            CREATE TABLE transactions (
              id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
              type TEXT NOT NULL CHECK (type IN ('income', 'expense', 'transfer', 'debt_in', 'debt_out')),
              amount INTEGER NOT NULL CHECK (amount > 0),
              wallet_id INTEGER NOT NULL REFERENCES wallets(id) ON DELETE RESTRICT,
              destination_wallet_id INTEGER NULL REFERENCES wallets(id) ON DELETE RESTRICT,
              category_id INTEGER NULL REFERENCES categories(id) ON DELETE RESTRICT,
              parent_transfer_id INTEGER NULL REFERENCES transactions(id) ON DELETE CASCADE,
              debt_id INTEGER NULL REFERENCES debts(id) ON DELETE RESTRICT,
              debt_entry_kind TEXT NULL CHECK (debt_entry_kind IS NULL OR debt_entry_kind IN ('disbursement', 'payment')),
              transaction_date INTEGER NOT NULL,
              note TEXT NULL,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL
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
            CREATE INDEX idx_debts_active ON debts (is_archived, closed_at, direction);
            CREATE INDEX idx_tx_debt ON transactions (debt_id, debt_entry_kind);

            INSERT INTO wallets (id, name, type, initial_balance, color_hex, icon_name, is_archived, exclude_from_operational_balance, created_at)
            VALUES (1, 'Seabank', 'bank', 1003417, '#2B617A', 'account_balance', 0, 0, $now);
            INSERT INTO wallets (id, name, type, initial_balance, color_hex, icon_name, is_archived, exclude_from_operational_balance, created_at)
            VALUES (2, 'RDPU Bibit', 'other', 300000, '#1F6E58', 'savings', 0, 1, $now);
            INSERT INTO categories (id, name, type, color_hex, icon_name, is_system, is_archived)
            VALUES (1, 'Gaji', 'income', '#1F6E58', 'payments', 0, 0);
            INSERT INTO transactions (id, type, amount, wallet_id, category_id, transaction_date, note, created_at, updated_at)
            VALUES (1, 'income', 500000, 1, 1, $now, 'Bonus', $now, $now);

            PRAGMA user_version = 3;
          ''');
        },
      );

      final db = AppDatabase(v3Executor);
      try {
        final wallets = await db.select(db.wallets).get();
        expect(wallets.length, 2);
        expect(wallets[0].name, 'Seabank');
        expect(wallets[0].excludeFromOperationalBalance, isFalse);
        expect(wallets[1].name, 'RDPU Bibit');
        expect(wallets[1].excludeFromOperationalBalance, isTrue);

        final txs = await db.select(db.transactions).get();
        expect(txs.length, 1);
        expect(txs.first.note, 'Bonus');

        final tables = await db
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('recurring_rules', 'pending_transactions') ORDER BY name",
            )
            .get();
        expect(
          tables.map((r) => r.read<String>('name')).toList(),
          ['pending_transactions', 'recurring_rules'],
        );

        final versionRow = await db
            .customSelect('PRAGMA user_version;')
            .getSingle();
        expect(versionRow.read<int>('user_version'), 5);

        final fkCheck = await db.customSelect('PRAGMA foreign_key_check;').get();
        expect(fkCheck, isEmpty);
      } finally {
        await db.close();
      }
    },
  );

  test(
    'backup JSON v4 round-trip menyimpan dan memulihkan recurring_rules serta pending_transactions aktif saja',
    () async {
      final db1 = AppDatabase(NativeDatabase.memory());
      final backup1 = JsonBackupService(db1);
      final now = DateTime(2026, 12, 20, 9, 0).millisecondsSinceEpoch;
      late final int ruleId;
      late final String exported;
      try {
        final wallets = await db1.walletDao.watchActiveWalletsWithBalance().first;
        final incomeCat =
            (await db1.categoryDao.watchActiveCategories(type: 'income').first)
                .first;

        ruleId = await db1.recurringDao.createRule(
          title: 'Gaji Bulanan',
          type: 'income',
          amount: 5000000,
          walletId: wallets.first.wallet.id,
          categoryId: incomeCat.id,
          dayOfMonth: 25,
          isActive: true,
          autoPost: false,
          lastTriggeredPeriod: '2026-11',
        );

        await db1.pendingInboxDao.insertIfNotDuplicate(
          PendingTransactionsCompanion.insert(
            source: 'recurring',
            sourceRuleId: Value(ruleId),
            dedupKey: 'recurring:$ruleId:2026-12',
            type: 'income',
            amount: 5000000,
            suggestedWalletId: Value(wallets.first.wallet.id),
            suggestedCategoryId: Value(incomeCat.id),
            note: const Value('Gaji Bulanan'),
            occurredAt: now,
            status: const Value('pending'),
            createdAt: now,
          ),
        );
        await db1.pendingInboxDao.insertIfNotDuplicate(
          PendingTransactionsCompanion.insert(
            source: 'recurring',
            sourceRuleId: Value(ruleId),
            dedupKey: 'recurring:$ruleId:2026-10',
            type: 'income',
            amount: 5000000,
            suggestedWalletId: Value(wallets.first.wallet.id),
            suggestedCategoryId: Value(incomeCat.id),
            note: const Value('Gaji Oktober'),
            occurredAt: now,
            status: const Value('approved'),
            createdAt: now,
          ),
        );

        exported = await backup1.exportToJsonString();
        final decoded = jsonDecode(exported) as Map<String, dynamic>;
        expect(decoded['backup_format_version'], 5);
        expect(decoded['app_schema_version'], 5);
        expect((decoded['recurring_rules'] as List).length, 1);
        expect((decoded['pending_transactions'] as List).length, 1);
      } finally {
        await db1.close();
      }

      final db2 = AppDatabase(NativeDatabase.memory());
      final backup2 = JsonBackupService(db2);
      try {
        await backup2.restoreFromJsonString(exported);

        final restoredRules = await db2.select(db2.recurringRules).get();
        expect(restoredRules.length, 1);
        expect(restoredRules.first.title, 'Gaji Bulanan');
        expect(restoredRules.first.dayOfMonth, 25);
        expect(restoredRules.first.lastTriggeredPeriod, '2026-11');

        final restoredPending = await db2
            .select(db2.pendingTransactions)
            .get();
        expect(restoredPending.length, 1);
        expect(restoredPending.first.status, 'pending');
        expect(
          restoredPending.first.dedupKey,
          'recurring:$ruleId:2026-12',
        );
      } finally {
        await db2.close();
      }
    },
  );

  test(
    'restore payload JSON v2 dan v3 lama lulus tanpa error',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final backup = JsonBackupService(db);
      final now = DateTime(2026, 12, 10).millisecondsSinceEpoch;
      try {
        final v2Payload = jsonEncode({
          'backup_format_version': 2,
          'app_schema_version': 2,
          'exported_at': '2026-12-10T00:00:00Z',
          'wallets': [
            {
              'id': 1,
              'name': 'Tunai',
              'type': 'cash',
              'initial_balance': 100000,
              'color_hex': '#1F6E58',
              'icon_name': 'payments',
              'is_archived': false,
              'created_at': now,
            },
          ],
          'categories': [
            {
              'id': 1,
              'name': 'Biaya Admin',
              'type': 'expense',
              'color_hex': '#925B00',
              'icon_name': 'receipt_long',
              'is_system': true,
              'is_archived': false,
            },
          ],
          'budgets': [],
          'debts': [],
          'transactions': [],
        });

        await backup.restoreFromJsonString(v2Payload);
        expect((await db.select(db.wallets).get()).single.name, 'Tunai');
        expect(await db.select(db.recurringRules).get(), isEmpty);
        expect(await db.select(db.pendingTransactions).get(), isEmpty);

        final v3Payload = jsonEncode({
          'backup_format_version': 3,
          'app_schema_version': 3,
          'exported_at': '2026-12-15T00:00:00Z',
          'wallets': [
            {
              'id': 1,
              'name': 'RDPU',
              'type': 'other',
              'initial_balance': 300000,
              'color_hex': '#2B617A',
              'icon_name': 'savings',
              'is_archived': false,
              'exclude_from_operational_balance': true,
              'created_at': now,
            },
          ],
          'categories': [
            {
              'id': 1,
              'name': 'Biaya Admin',
              'type': 'expense',
              'color_hex': '#925B00',
              'icon_name': 'receipt_long',
              'is_system': true,
              'is_archived': false,
            },
          ],
          'budgets': [],
          'debts': [],
          'transactions': [],
        });

        await backup.restoreFromJsonString(v3Payload);
        final restoredWallet = (await db.select(db.wallets).get()).single;
        expect(restoredWallet.name, 'RDPU');
        expect(restoredWallet.excludeFromOperationalBalance, isTrue);
        expect(await db.select(db.recurringRules).get(), isEmpty);
        expect(await db.select(db.pendingTransactions).get(), isEmpty);
      } finally {
        await db.close();
      }
    },
  );
}
