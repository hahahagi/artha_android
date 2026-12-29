import 'dart:convert';
import 'dart:io';

import 'package:artha_android/data/backup/json_backup_service.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('artha_mig_v5_');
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
    'migrasi database v4 -> v5 mempertahankan data lama dan membuat 3 tabel AI beserta index',
    () async {
      final v4File = File.fromUri(directory.uri.resolve('artha_v4.sqlite'));
      final now = DateTime(2026, 12, 20).millisecondsSinceEpoch;
      final v4Executor = NativeDatabase(
        v4File,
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
            CREATE TABLE recurring_rules (
              id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
              title TEXT NOT NULL,
              type TEXT NOT NULL CHECK (type IN ('income', 'expense')),
              amount INTEGER NOT NULL CHECK (amount > 0),
              wallet_id INTEGER NOT NULL REFERENCES wallets(id) ON DELETE RESTRICT,
              target_wallet_id INTEGER NULL REFERENCES wallets(id) ON DELETE RESTRICT,
              category_id INTEGER NULL REFERENCES categories(id) ON DELETE RESTRICT,
              day_of_month INTEGER NOT NULL CHECK (day_of_month >= 1 AND day_of_month <= 31),
              is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
              auto_post INTEGER NOT NULL DEFAULT 0 CHECK (auto_post IN (0, 1)),
              last_triggered_period TEXT NULL,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL
            );
            CREATE TABLE pending_transactions (
              id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
              source TEXT NOT NULL CHECK (source IN ('recurring', 'notification')),
              source_app_package TEXT NULL,
              source_rule_id INTEGER NULL REFERENCES recurring_rules(id) ON DELETE SET NULL,
              dedup_key TEXT NOT NULL UNIQUE,
              raw_text TEXT NULL,
              type TEXT NOT NULL CHECK (type IN ('income', 'expense', 'transfer')),
              amount INTEGER NOT NULL CHECK (amount > 0),
              suggested_wallet_id INTEGER NULL REFERENCES wallets(id) ON DELETE SET NULL,
              suggested_category_id INTEGER NULL REFERENCES categories(id) ON DELETE SET NULL,
              note TEXT NOT NULL DEFAULT '',
              occurred_at INTEGER NOT NULL,
              status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'dismissed')),
              created_at INTEGER NOT NULL
            );

            INSERT INTO wallets (id, name, type, initial_balance, color_hex, icon_name, is_archived, exclude_from_operational_balance, created_at)
            VALUES (1, 'Seabank', 'bank', 1000000, '#2B617A', 'account_balance', 0, 0, $now);
            INSERT INTO categories (id, name, type, color_hex, icon_name, is_system, is_archived)
            VALUES (1, 'Gaji', 'income', '#1F6E58', 'payments', 0, 0);
            INSERT INTO transactions (id, type, amount, wallet_id, category_id, transaction_date, note, created_at, updated_at)
            VALUES (1, 'income', 500000, 1, 1, $now, 'Gaji Desember', $now, $now);
            INSERT INTO recurring_rules (id, title, type, amount, wallet_id, category_id, day_of_month, is_active, auto_post, created_at, updated_at)
            VALUES (1, 'Gaji Rutin', 'income', 500000, 1, 1, 25, 1, 0, $now, $now);
            INSERT INTO pending_transactions (id, source, source_rule_id, dedup_key, type, amount, suggested_wallet_id, suggested_category_id, note, occurred_at, status, created_at)
            VALUES (1, 'recurring', 1, 'recurring:1:2026-12', 'income', 500000, 1, 1, 'Gaji Rutin', $now, 'pending', $now);

            PRAGMA user_version = 4;
          ''');
        },
      );

      final db = AppDatabase(v4Executor);
      try {
        expect((await db.select(db.wallets).get()).single.name, 'Seabank');
        expect(
          (await db.select(db.transactions).get()).single.note,
          'Gaji Desember',
        );
        expect(
          (await db.select(db.recurringRules).get()).single.title,
          'Gaji Rutin',
        );
        expect(
          (await db.select(db.pendingTransactions).get()).single.dedupKey,
          'recurring:1:2026-12',
        );

        final tables = await db
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('ai_chat_messages', 'ai_chat_sessions', 'ai_monthly_insights') ORDER BY name",
            )
            .get();
        expect(
          tables.map((r) => r.read<String>('name')).toList(),
          ['ai_chat_messages', 'ai_chat_sessions', 'ai_monthly_insights'],
        );

        final indexes = await db
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'index' AND name = 'idx_ai_messages_session'",
            )
            .get();
        expect(indexes, hasLength(1));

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
    'AiDao round-trip: upsertMonthlyInsight tanpa duplikat, deleteSession cascade, dan updateProposalStatus',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      try {
        final t1 = DateTime(2026, 12, 20, 10, 0).millisecondsSinceEpoch;
        final t2 = DateTime(2026, 12, 21, 11, 0).millisecondsSinceEpoch;

        await db.aiDao.upsertMonthlyInsight(
          periodMonth: '2026-12',
          summaryText: 'Ringkasan awal',
          dataFingerprint: 'fp-1',
          providerLabel: 'Gemini Flash',
          generatedAt: t1,
        );
        await db.aiDao.upsertMonthlyInsight(
          periodMonth: '2026-12',
          summaryText: 'Ringkasan terbaru',
          dataFingerprint: 'fp-2',
          providerLabel: 'OpenAI-Compatible',
          generatedAt: t2,
        );

        final allInsights = await db.select(db.aiMonthlyInsights).get();
        expect(allInsights, hasLength(1));
        final loaded = await db.aiDao.getMonthlyInsight('2026-12');
        expect(loaded, isNotNull);
        expect(loaded!.summaryText, 'Ringkasan terbaru');
        expect(loaded.dataFingerprint, 'fp-2');
        expect(loaded.providerLabel, 'OpenAI-Compatible');
        expect(loaded.generatedAt, t2);

        final sessionId = await db.aiDao.createSession(
          title: 'Evaluasi Desember',
          nowMs: t1,
        );
        final msgId = await db.aiDao.insertMessage(
          sessionId: sessionId,
          role: 'assistant',
          content: 'Saya usulkan mencatat pengeluaran makan.',
          proposalJson: '{"tool":"propose_transaction_action"}',
          proposalStatus: 'pending',
          createdAt: t2,
        );

        expect(await db.aiDao.watchMessages(sessionId).first, hasLength(1));

        await db.aiDao.updateProposalStatus(
          msgId,
          status: 'executed',
          executionResult: 'Transaksi tercatat',
        );
        final updated = await db.aiDao.getMessageById(msgId);
        expect(updated?.proposalStatus, 'executed');
        expect(updated?.executionResult, 'Transaksi tercatat');

        await db.aiDao.deleteSession(sessionId);
        expect(await db.select(db.aiChatSessions).get(), isEmpty);
        expect(await db.select(db.aiChatMessages).get(), isEmpty);
      } finally {
        await db.close();
      }
    },
  );

  test(
    'backup JSON v5 round-trip menyimpan dan memulihkan 3 tabel AI tanpa membocorkan kredensial BYOK',
    () async {
      final db1 = AppDatabase(NativeDatabase.memory());
      final backup1 = JsonBackupService(db1);
      final now = DateTime(2026, 12, 25, 14, 0).millisecondsSinceEpoch;
      late final String exported;
      late final int sessionId;
      late final int msgId;
      try {
        await db1.aiDao.upsertMonthlyInsight(
          periodMonth: '2026-12',
          summaryText: 'Arus kas surplus 25%.',
          dataFingerprint: 'fp-dec-2026',
          providerLabel: 'Gemini',
          generatedAt: now,
        );
        sessionId = await db1.aiDao.createSession(
          title: 'Cek Anggaran',
          nowMs: now,
        );
        await db1.aiDao.insertMessage(
          sessionId: sessionId,
          role: 'user',
          content: 'Cek kategori terbesar bulan ini',
          createdAt: now,
        );
        msgId = await db1.aiDao.insertMessage(
          sessionId: sessionId,
          role: 'assistant',
          content: 'Kategori terbesar adalah Makan.',
          proposalJson: '{"domain":"budget"}',
          proposalStatus: 'cancelled',
          executionResult: 'Dibatalkan pengguna',
          createdAt: now + 1000,
        );

        exported = await backup1.exportToJsonString();
        final lower = exported.toLowerCase();
        expect(lower.contains('api_key'), isFalse);
        expect(lower.contains('byok'), isFalse);
        expect(lower.contains('base_url'), isFalse);

        final decoded = jsonDecode(exported) as Map<String, dynamic>;
        expect(decoded['backup_format_version'], 5);
        expect(decoded['app_schema_version'], 5);
        expect((decoded['ai_monthly_insights'] as List), hasLength(1));
        expect((decoded['ai_chat_sessions'] as List), hasLength(1));
        expect((decoded['ai_chat_messages'] as List), hasLength(2));
      } finally {
        await db1.close();
      }

      final db2 = AppDatabase(NativeDatabase.memory());
      final backup2 = JsonBackupService(db2);
      try {
        await backup2.restoreFromJsonString(exported);

        final insight = await db2.aiDao.getMonthlyInsight('2026-12');
        expect(insight?.summaryText, 'Arus kas surplus 25%.');
        expect(insight?.dataFingerprint, 'fp-dec-2026');

        final sessions = await db2.aiDao.watchSessions().first;
        expect(sessions, hasLength(1));
        expect(sessions.first.id, sessionId);
        expect(sessions.first.title, 'Cek Anggaran');

        final messages = await db2.aiDao.watchMessages(sessionId).first;
        expect(messages, hasLength(2));
        expect(messages.last.id, msgId);
        expect(messages.last.proposalStatus, 'cancelled');
        expect(messages.last.executionResult, 'Dibatalkan pengguna');
      } finally {
        await db2.close();
      }
    },
  );

  test(
    'restore payload JSON v2, v3, dan v4 lama lulus tanpa error',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final backup = JsonBackupService(db);
      final now = DateTime(2026, 12, 10).millisecondsSinceEpoch;
      try {
        final baseCategories = [
          {
            'id': 1,
            'name': 'Biaya Admin',
            'type': 'expense',
            'color_hex': '#925B00',
            'icon_name': 'receipt_long',
            'is_system': true,
            'is_archived': false,
          },
        ];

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
          'categories': baseCategories,
          'budgets': [],
          'debts': [],
          'transactions': [],
        });

        await backup.restoreFromJsonString(v2Payload);
        expect((await db.select(db.wallets).get()).single.name, 'Tunai');
        expect(await db.select(db.aiMonthlyInsights).get(), isEmpty);
        expect(await db.select(db.aiChatSessions).get(), isEmpty);
        expect(await db.select(db.aiChatMessages).get(), isEmpty);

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
          'categories': baseCategories,
          'budgets': [],
          'debts': [],
          'transactions': [],
        });

        await backup.restoreFromJsonString(v3Payload);
        expect(
          (await db.select(db.wallets).get()).single
              .excludeFromOperationalBalance,
          isTrue,
        );
        expect(await db.select(db.aiMonthlyInsights).get(), isEmpty);

        final v4Payload = jsonEncode({
          'backup_format_version': 4,
          'app_schema_version': 4,
          'exported_at': '2026-12-20T00:00:00Z',
          'wallets': [
            {
              'id': 1,
              'name': 'BCA',
              'type': 'bank',
              'initial_balance': 500000,
              'color_hex': '#2B617A',
              'icon_name': 'account_balance',
              'is_archived': false,
              'exclude_from_operational_balance': false,
              'created_at': now,
            },
          ],
          'categories': baseCategories,
          'budgets': [],
          'debts': [],
          'transactions': [],
          'recurring_rules': [],
          'pending_transactions': [],
        });

        await backup.restoreFromJsonString(v4Payload);
        expect((await db.select(db.wallets).get()).single.name, 'BCA');
        expect(await db.select(db.aiMonthlyInsights).get(), isEmpty);
        expect(await db.select(db.aiChatSessions).get(), isEmpty);
        expect(await db.select(db.aiChatMessages).get(), isEmpty);
      } finally {
        await db.close();
      }
    },
  );
}
