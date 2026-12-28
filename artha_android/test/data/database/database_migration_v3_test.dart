import 'dart:io';

import 'package:artha_android/data/database/app_database.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('artha_mig_v3_');
  });

  tearDown(() async {
    await directory.delete(recursive: true);
  });

  test('AppDatabase.schemaVersion adalah 4', () async {
    final db = AppDatabase(NativeDatabase.memory());
    try {
      expect(db.schemaVersion, 4);
    } finally {
      await db.close();
    }
  });

  test(
    'onCreate membuat dompet dengan default excludeFromOperationalBalance false dan dapat menyimpan true',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      try {
        final seeded = await db.select(db.wallets).get();
        expect(seeded, isNotEmpty);
        expect(
          seeded.every((w) => w.excludeFromOperationalBalance == false),
          isTrue,
        );

        final now = DateTime(2026, 12, 22).millisecondsSinceEpoch;
        final savingsId = await db
            .into(db.wallets)
            .insert(
              WalletsCompanion.insert(
                name: 'RDPU Bibit',
                type: 'other',
                colorHex: '#2B617A',
                iconName: 'savings',
                createdAt: now,
                excludeFromOperationalBalance: const Value(true),
              ),
            );
        final saved = await (db.select(
          db.wallets,
        )..where((w) => w.id.equals(savingsId))).getSingle();
        expect(saved.excludeFromOperationalBalance, isTrue);
      } finally {
        await db.close();
      }
    },
  );

  test(
    'migrasi database v2 -> v3 mempertahankan dompet lama dengan excludeFromOperationalBalance false',
    () async {
      final v2File = File.fromUri(directory.uri.resolve('artha_v2.sqlite'));
      final now = DateTime(2026, 12, 15).millisecondsSinceEpoch;
      final v2Executor = NativeDatabase(
        v2File,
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

            INSERT INTO wallets (id, name, type, initial_balance, color_hex, icon_name, is_archived, created_at)
            VALUES (1, 'Seabank', 'bank', 1003417, '#2B617A', 'account_balance', 0, $now);

            PRAGMA user_version = 2;
          ''');
        },
      );

      final db = AppDatabase(v2Executor);
      try {
        final wallets = await db.select(db.wallets).get();
        expect(wallets.length, 1);
        expect(wallets.first.id, 1);
        expect(wallets.first.name, 'Seabank');
        expect(wallets.first.initialBalance, 1003417);
        expect(wallets.first.excludeFromOperationalBalance, isFalse);

        final versionRow = await db.customSelect('PRAGMA user_version;').getSingle();
        expect(versionRow.read<int>('user_version'), db.schemaVersion);

        final fkCheck = await db.customSelect('PRAGMA foreign_key_check;').get();
        expect(fkCheck, isEmpty);
      } finally {
        await db.close();
      }
    },
  );
}
