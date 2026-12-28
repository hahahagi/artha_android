import 'dart:convert';

import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/backup/json_backup_service.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  late AppDatabase db;
  late JsonBackupService backupService;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    backupService = JsonBackupService(db);
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'export dan restore memulihkan transaksi, transfer berbiaya admin, dan budget secara utuh',
    () async {
      final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      final cat =
          (await db.categoryDao.watchActiveCategories(type: 'expense').first)
              .first;
      final now = DateTime(2026, 12, 7).millisecondsSinceEpoch;

      await db.transactionDao.recordTransfer(
        amount: 100000,
        sourceWalletId: wallets[0].wallet.id,
        destinationWalletId: wallets[1].wallet.id,
        adminFee: 2500,
        transactionDate: now,
        note: 'Transfer tes',
      );
      await db.budgetReportDao.upsertBudget(
        categoryId: cat.id,
        period: MonthPeriod(2026, 12),
        limitAmount: 600000,
      );

      final exportedJson = await backupService.exportToJsonString();

      await db.close();
      db = AppDatabase(NativeDatabase.memory());
      backupService = JsonBackupService(db);

      await backupService.restoreFromJsonString(exportedJson);

      final restoredTx = await db.select(db.transactions).get();
      final restoredBudgets = await db.select(db.budgets).get();
      expect(restoredTx.length, 2);
      // 1 induk transfer + 1 child biaya admin
      expect(
        restoredTx.any((t) => t.parentTransferId != null && t.amount == 2500),
        isTrue,
      );
      expect(restoredBudgets.length, 1);
      expect(restoredBudgets.first.limitAmount, 600000);

      // Pastikan operasi berikutnya tidak tabrakan ID setelah restore
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 15000,
        walletId: wallets[0].wallet.id,
        categoryId: cat.id,
        transactionDate: now,
        note: 'Setelah restore',
      );
      expect((await db.select(db.transactions).get()).length, 3);
    },
  );

  test(
    'restoreFromJsonString menolak JSON dengan referensi yatim tanpa mengubah data aktif',
    () async {
      final walletsBefore = await db.select(db.wallets).get();

      final invalidPayload = jsonEncode({
        'backup_format_version': 1,
        'app_schema_version': 1,
        'exported_at': DateTime(2026, 12, 7).toIso8601String(),
        'wallets': [],
        'categories': [],
        'budgets': [],
        'transactions': [
          {
            'id': 1,
            'type': 'expense',
            'amount': 10000,
            'wallet_id': 999,
            'destination_wallet_id': null,
            'category_id': 1,
            'parent_transfer_id': null,
            'transaction_date': 1796601600000,
            'note': 'Corrupt',
            'created_at': 1796601600000,
            'updated_at': 1796601600000,
          },
        ],
      });

      await expectLater(
        backupService.restoreFromJsonString(invalidPayload),
        throwsA(isA<BackupValidationException>()),
      );
      final walletsAfter = await db.select(db.wallets).get();
      expect(walletsAfter.length, walletsBefore.length);
    },
  );

  test(
    'restoreFromJsonString menolak format tidak dikenal, versi salah, dan nominal tidak valid',
    () async {
      final txCountBefore = (await db.select(db.transactions).get()).length;

      await expectLater(
        backupService.restoreFromJsonString('not-json'),
        throwsA(isA<BackupValidationException>()),
      );

      final wrongVersion = jsonEncode({
        'backup_format_version': 99,
        'app_schema_version': 1,
        'wallets': [],
        'categories': [],
        'budgets': [],
        'transactions': [],
      });
      await expectLater(
        backupService.restoreFromJsonString(wrongVersion),
        throwsA(isA<BackupValidationException>()),
      );

      final badAmount = jsonEncode({
        'backup_format_version': 1,
        'app_schema_version': 1,
        'wallets': [
          {
            'id': 1,
            'name': 'Tunai',
            'type': 'cash',
            'initial_balance': 0,
            'color_hex': '#1F6E58',
            'icon_name': 'payments',
            'is_archived': false,
            'created_at': 1796601600000,
          },
        ],
        'categories': [
          {
            'id': 1,
            'name': 'Makan',
            'type': 'expense',
            'color_hex': '#EC6280',
            'icon_name': 'restaurant',
            'is_system': false,
            'is_archived': false,
          },
          {
            'id': 2,
            'name': 'Biaya Admin',
            'type': 'expense',
            'color_hex': '#925B00',
            'icon_name': 'receipt_long',
            'is_system': true,
            'is_archived': false,
          },
        ],
        'budgets': [],
        'transactions': [
          {
            'id': 1,
            'type': 'expense',
            'amount': -500,
            'wallet_id': 1,
            'destination_wallet_id': null,
            'category_id': 1,
            'parent_transfer_id': null,
            'transaction_date': 1796601600000,
            'note': null,
            'created_at': 1796601600000,
            'updated_at': 1796601600000,
          },
        ],
      });
      await expectLater(
        backupService.restoreFromJsonString(badAmount),
        throwsA(isA<BackupValidationException>()),
      );

      expect((await db.select(db.transactions).get()).length, txCountBefore);
    },
  );

  test(
    'restoreFromJsonString menjaga Biaya Admin dan menolak schema lebih baru atau nama >60 karakter',
    () async {
      final walletId =
          (await db.walletDao.watchActiveWalletsWithBalance().first)
              .first
              .wallet
              .id;
      final now = DateTime(2026, 12, 7).millisecondsSinceEpoch;

      // JSON valid tanpa kategori sistem Biaya Admin
      final withoutSystem = jsonEncode({
        'backup_format_version': 1,
        'app_schema_version': 1,
        'exported_at': '2026-12-07T00:00:00Z',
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
          {
            'id': 2,
            'name': 'BCA',
            'type': 'bank',
            'initial_balance': 0,
            'color_hex': '#2B617A',
            'icon_name': 'account_balance',
            'is_archived': false,
            'created_at': now,
          },
        ],
        'categories': [
          {
            'id': 1,
            'name': 'Makan',
            'type': 'expense',
            'color_hex': '#EC6280',
            'icon_name': 'restaurant',
            'is_system': false,
            'is_archived': false,
          },
        ],
        'budgets': [],
        'transactions': [],
      });

      await backupService.restoreFromJsonString(withoutSystem);

      // Transfer dengan admin fee harus tetap berhasil setelah restore
      await expectLater(
        db.transactionDao.recordTransfer(
          amount: 25000,
          sourceWalletId: 1,
          destinationWalletId: 2,
          adminFee: 2500,
          transactionDate: now,
        ),
        completes,
      );

      // Schema versi lebih baru harus ditolak dengan BackupValidationException
      final newerSchema = jsonEncode({
        'backup_format_version': 1,
        'app_schema_version': 99,
        'wallets': [],
        'categories': [],
        'budgets': [],
        'transactions': [],
      });
      await expectLater(
        backupService.restoreFromJsonString(newerSchema),
        throwsA(isA<BackupValidationException>()),
      );

      // Nama > 60 karakter ditolak saat validasi in-memory
      final longName = jsonEncode({
        'backup_format_version': 1,
        'app_schema_version': 1,
        'wallets': [
          {
            'id': walletId,
            'name': 'A' * 65,
            'type': 'cash',
            'initial_balance': 0,
            'color_hex': '#1F6E58',
            'icon_name': 'payments',
            'is_archived': false,
            'created_at': now,
          },
        ],
        'categories': [],
        'budgets': [],
        'transactions': [],
      });
      await expectLater(
        backupService.restoreFromJsonString(longName),
        throwsA(isA<BackupValidationException>()),
      );
    },
  );

  test(
    'export dan restore v2 memulihkan debts serta transaksi debt secara utuh',
    () async {
      final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      final now = DateTime(2026, 12, 10).millisecondsSinceEpoch;

      final payLaterId = await db.debtDao.createDebt(
        direction: 'payable',
        partyName: 'PayLater Shop',
        totalAmount: 300000,
        installmentCount: 3,
        affectWalletNow: false,
      );
      await db.debtDao.recordDebtPayment(
        debtId: payLaterId,
        amount: 100000,
        walletId: wallets[0].wallet.id,
        transactionDate: now,
      );

      final cashLoanId = await db.debtDao.createDebt(
        direction: 'payable',
        partyName: 'Budi',
        totalAmount: 200000,
        affectWalletNow: true,
        walletId: wallets[1].wallet.id,
        transactionDate: now,
      );
      await db.debtDao.recordDebtPayment(
        debtId: cashLoanId,
        amount: 50000,
        walletId: wallets[1].wallet.id,
        transactionDate: now,
      );

      final exportedJson = await backupService.exportToJsonString();
      final decoded = jsonDecode(exportedJson) as Map<String, dynamic>;
      expect(decoded['backup_format_version'], 4);
      expect(decoded['app_schema_version'], db.schemaVersion);
      expect((decoded['debts'] as List).length, 2);

      await db.close();
      db = AppDatabase(NativeDatabase.memory());
      backupService = JsonBackupService(db);

      await backupService.restoreFromJsonString(exportedJson);

      final restoredDebts = await db.debtDao.watchDebtsWithProgress().first;
      expect(restoredDebts.length, 2);
      final restoredPayLater = restoredDebts.singleWhere((d) => d.debt.id == payLaterId);
      expect(restoredPayLater.remainingAmount, 200000);
      expect(restoredPayLater.paidInstallments, 1);

      final summary = await db.debtDao.watchActiveDebtSummary().first;
      expect(summary.totalPayableRemaining, 350000);

      // Pastikan ID debt baru tidak bertabrakan setelah restore
      final nextDebtId = await db.debtDao.createDebt(
        direction: 'receivable',
        partyName: 'Andi',
        totalAmount: 75000,
        affectWalletNow: false,
      );
      expect(nextDebtId, greaterThan(cashLoanId));
    },
  );

  test(
    'restoreFromJsonString menerima payload v1 lama dan menolak debt_id yatim pada payload v2',
    () async {
      final now = DateTime(2026, 12, 7).millisecondsSinceEpoch;
      final legacyV1Payload = jsonEncode({
        'backup_format_version': 1,
        'app_schema_version': 1,
        'exported_at': '2026-12-07T00:00:00Z',
        'wallets': [
          {
            'id': 1,
            'name': 'Tunai',
            'type': 'cash',
            'initial_balance': 500000,
            'color_hex': '#1F6E58',
            'icon_name': 'payments',
            'is_archived': false,
            'created_at': now,
          },
        ],
        'categories': [
          {
            'id': 1,
            'name': 'Makan',
            'type': 'expense',
            'color_hex': '#EC6280',
            'icon_name': 'restaurant',
            'is_system': false,
            'is_archived': false,
          },
          {
            'id': 2,
            'name': 'Biaya Admin',
            'type': 'expense',
            'color_hex': '#925B00',
            'icon_name': 'receipt_long',
            'is_system': true,
            'is_archived': false,
          },
        ],
        'budgets': [],
        'transactions': [
          {
            'id': 1,
            'type': 'expense',
            'amount': 25000,
            'wallet_id': 1,
            'destination_wallet_id': null,
            'category_id': 1,
            'parent_transfer_id': null,
            'transaction_date': now,
            'note': 'Backup v1',
            'created_at': now,
            'updated_at': now,
          },
        ],
      });

      await backupService.restoreFromJsonString(legacyV1Payload);

      final restoredTx = await db.select(db.transactions).getSingle();
      expect(restoredTx.debtId, isNull);
      expect(restoredTx.debtEntryKind, isNull);
      expect(await db.select(db.debts).get(), isEmpty);

      // Pastikan kategori Cicilan & Utang ikut tersedia pasca restore v1
      final debtId = await db.debtDao.createDebt(
        direction: 'payable',
        partyName: 'Cicilan Baru',
        totalAmount: 120000,
        affectWalletNow: false,
      );
      await expectLater(
        db.debtDao.recordDebtPayment(
          debtId: debtId,
          amount: 40000,
          walletId: 1,
          transactionDate: now,
        ),
        completes,
      );

      final orphanDebtPayload = jsonEncode({
        'backup_format_version': 2,
        'app_schema_version': 2,
        'wallets': [
          {
            'id': 1,
            'name': 'Tunai',
            'type': 'cash',
            'initial_balance': 0,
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
        'transactions': [
          {
            'id': 1,
            'type': 'debt_in',
            'amount': 50000,
            'wallet_id': 1,
            'destination_wallet_id': null,
            'category_id': null,
            'parent_transfer_id': null,
            'debt_id': 999,
            'debt_entry_kind': 'disbursement',
            'transaction_date': now,
            'note': null,
            'created_at': now,
            'updated_at': now,
          },
        ],
      });

      await expectLater(
        backupService.restoreFromJsonString(orphanDebtPayload),
        throwsA(isA<BackupValidationException>()),
      );
      // Data sebelum restore gagal harus tetap utuh
      expect((await db.select(db.debts).get()).length, 1);
    },
  );

  test(
    'restoreFromJsonString menolak kombinasi debt dan transaksi yang tidak konsisten',
    () async {
      final now = DateTime(2026, 12, 10).millisecondsSinceEpoch;
      Map<String, dynamic> basePayload({
        required List<Map<String, dynamic>> debts,
        required List<Map<String, dynamic>> transactions,
      }) => {
        'backup_format_version': 2,
        'app_schema_version': 2,
        'wallets': [
          {
            'id': 1,
            'name': 'Tunai',
            'type': 'cash',
            'initial_balance': 0,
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
          {
            'id': 2,
            'name': 'Cicilan & Utang',
            'type': 'expense',
            'color_hex': '#EC6280',
            'icon_name': 'credit_card',
            'is_system': false,
            'is_archived': false,
          },
        ],
        'budgets': [],
        'debts': debts,
        'transactions': transactions,
      };

      // 1. receivable dengan payment_counts_as_expense = true
      await expectLater(
        backupService.restoreFromJsonString(
          jsonEncode(
            basePayload(
              debts: [
                {
                  'id': 1,
                  'direction': 'receivable',
                  'party_name': 'Andi',
                  'total_amount': 100000,
                  'installment_count': null,
                  'due_date': null,
                  'payment_counts_as_expense': true,
                  'note': null,
                  'closed_at': null,
                  'is_archived': false,
                  'created_at': now,
                  'updated_at': now,
                },
              ],
              transactions: [],
            ),
          ),
        ),
        throwsA(isA<BackupValidationException>()),
      );

      // 2. pencairan receivable harus debt_out, bukan debt_in
      await expectLater(
        backupService.restoreFromJsonString(
          jsonEncode(
            basePayload(
              debts: [
                {
                  'id': 1,
                  'direction': 'receivable',
                  'party_name': 'Andi',
                  'total_amount': 100000,
                  'installment_count': null,
                  'due_date': null,
                  'payment_counts_as_expense': false,
                  'note': null,
                  'closed_at': null,
                  'is_archived': false,
                  'created_at': now,
                  'updated_at': now,
                },
              ],
              transactions: [
                {
                  'id': 1,
                  'type': 'debt_in',
                  'amount': 100000,
                  'wallet_id': 1,
                  'destination_wallet_id': null,
                  'category_id': null,
                  'parent_transfer_id': null,
                  'debt_id': 1,
                  'debt_entry_kind': 'disbursement',
                  'transaction_date': now,
                  'note': null,
                  'created_at': now,
                  'updated_at': now,
                },
              ],
            ),
          ),
        ),
        throwsA(isA<BackupValidationException>()),
      );

      // 3. payable dengan payment_counts_as_expense = true tidak boleh dibayar dengan debt_out
      await expectLater(
        backupService.restoreFromJsonString(
          jsonEncode(
            basePayload(
              debts: [
                {
                  'id': 1,
                  'direction': 'payable',
                  'party_name': 'PayLater',
                  'total_amount': 100000,
                  'installment_count': null,
                  'due_date': null,
                  'payment_counts_as_expense': true,
                  'note': null,
                  'closed_at': null,
                  'is_archived': false,
                  'created_at': now,
                  'updated_at': now,
                },
              ],
              transactions: [
                {
                  'id': 1,
                  'type': 'debt_out',
                  'amount': 50000,
                  'wallet_id': 1,
                  'destination_wallet_id': null,
                  'category_id': null,
                  'parent_transfer_id': null,
                  'debt_id': 1,
                  'debt_entry_kind': 'payment',
                  'transaction_date': now,
                  'note': null,
                  'created_at': now,
                  'updated_at': now,
                },
              ],
            ),
          ),
        ),
        throwsA(isA<BackupValidationException>()),
      );

      // 4. expense payment tidak boleh merujuk receivable / non-expense payable
      await expectLater(
        backupService.restoreFromJsonString(
          jsonEncode(
            basePayload(
              debts: [
                {
                  'id': 1,
                  'direction': 'payable',
                  'party_name': 'Pinjam Tunai',
                  'total_amount': 100000,
                  'installment_count': null,
                  'due_date': null,
                  'payment_counts_as_expense': false,
                  'note': null,
                  'closed_at': null,
                  'is_archived': false,
                  'created_at': now,
                  'updated_at': now,
                },
              ],
              transactions: [
                {
                  'id': 1,
                  'type': 'expense',
                  'amount': 50000,
                  'wallet_id': 1,
                  'destination_wallet_id': null,
                  'category_id': 2,
                  'parent_transfer_id': null,
                  'debt_id': 1,
                  'debt_entry_kind': 'payment',
                  'transaction_date': now,
                  'note': null,
                  'created_at': now,
                  'updated_at': now,
                },
              ],
            ),
          ),
        ),
        throwsA(isA<BackupValidationException>()),
      );
    },
  );

  test('saveLastBackupAt dan loadLastBackupAt menyimpan timestamp ekspor terakhir', () async {
    final previousStore = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = previousStore);

    expect(await JsonBackupService.loadLastBackupAt(), isNull);

    final timestamp = DateTime(2026, 12, 21, 22, 45);
    await JsonBackupService.saveLastBackupAt(timestamp);

    final loaded = await JsonBackupService.loadLastBackupAt();
    expect(loaded, isNotNull);
    expect(loaded!.millisecondsSinceEpoch, timestamp.millisecondsSinceEpoch);
  });
}
