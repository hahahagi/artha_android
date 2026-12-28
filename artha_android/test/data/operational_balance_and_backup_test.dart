import 'dart:async';
import 'dart:convert';

import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/backup/json_backup_service.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/providers/dashboard_providers.dart';
import 'package:artha_android/providers/database_providers.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Future<DashboardBalanceSummary> _readSummary(AppDatabase db) async {
  final container = ProviderContainer(
    overrides: [appDatabaseProvider.overrideWithValue(db)],
  );
  final completer = Completer<DashboardBalanceSummary>();
  final sub = container.listen<AsyncValue<DashboardBalanceSummary>>(
    dashboardBalanceSummaryProvider,
    (prev, next) {
      if (next.hasValue && !completer.isCompleted) {
        completer.complete(next.requireValue);
      } else if (next.hasError && !completer.isCompleted) {
        completer.completeError(next.error!, next.stackTrace);
      }
    },
    fireImmediately: true,
  );
  try {
    return await completer.future.timeout(const Duration(seconds: 5));
  } finally {
    sub.close();
    container.dispose();
  }
}

void main() {
  late AppDatabase db;
  late JsonBackupService backupService;

  setUp(() async {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    backupService = JsonBackupService(db);
    // Bersihkan dompet seed agar angka saldo persis sesuai skenario uji
    await db.delete(db.wallets).go();
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'campuran dompet aktif menghitung operationalBalance, totalAssetBalance, dan excludedWalletCount dengan tepat',
    () async {
      await db.walletDao.createWallet(
        name: 'Tunai',
        type: 'cash',
        initialBalance: 81000,
        colorHex: '#1F6E58',
        iconName: 'payments',
      );
      await db.walletDao.createWallet(
        name: 'Seabank',
        type: 'bank',
        initialBalance: 1003417,
        colorHex: '#2B617A',
        iconName: 'account_balance',
      );
      await db.walletDao.createWallet(
        name: 'RDPU Bibit',
        type: 'other',
        initialBalance: 300000,
        colorHex: '#34796B',
        iconName: 'savings',
        excludeFromOperationalBalance: true,
      );

      final summary = await _readSummary(db);
      expect(summary.operationalBalance, 1084417);
      expect(summary.totalAssetBalance, 1384417);
      expect(summary.excludedWalletCount, 1);

      final active = await db.walletDao.watchActiveWalletsWithBalance().first;
      expect(
        active
            .singleWhere((w) => w.wallet.name == 'RDPU Bibit')
            .excludeFromOperationalBalance,
        isTrue,
      );
    },
  );

  test(
    'transfer dari Seabank ke RDPU Bibit menurunkan operationalBalance Rp 100.000 dan menjaga totalAssetBalance tetap sama',
    () async {
      final seabankId = await db.walletDao.createWallet(
        name: 'Seabank',
        type: 'bank',
        initialBalance: 1003417,
        colorHex: '#2B617A',
        iconName: 'account_balance',
      );
      final bibitId = await db.walletDao.createWallet(
        name: 'RDPU Bibit',
        type: 'other',
        initialBalance: 300000,
        colorHex: '#34796B',
        iconName: 'savings',
        excludeFromOperationalBalance: true,
      );

      await db.transactionDao.recordTransfer(
        amount: 100000,
        sourceWalletId: seabankId,
        destinationWalletId: bibitId,
        transactionDate: DateTime(2026, 12, 22).millisecondsSinceEpoch,
      );

      final summary = await _readSummary(db);
      expect(summary.operationalBalance, 903417);
      expect(summary.totalAssetBalance, 1303417);
      expect(summary.excludedWalletCount, 1);
    },
  );

  test(
    'semua dompet aktif dikecualikan menghasilkan operationalBalance 0 dan totalAssetBalance utuh',
    () async {
      await db.walletDao.createWallet(
        name: 'RDPU Bibit',
        type: 'other',
        initialBalance: 300000,
        colorHex: '#34796B',
        iconName: 'savings',
        excludeFromOperationalBalance: true,
      );
      await db.walletDao.createWallet(
        name: 'Emas',
        type: 'other',
        initialBalance: 500000,
        colorHex: '#925B00',
        iconName: 'savings',
        excludeFromOperationalBalance: true,
      );

      final summary = await _readSummary(db);
      expect(summary.operationalBalance, 0);
      expect(summary.totalAssetBalance, 800000);
      expect(summary.excludedWalletCount, 2);
    },
  );

  test(
    'dompet arsip dengan excludeFromOperationalBalance true tidak masuk excludedWalletCount, operationalBalance, maupun totalAssetBalance',
    () async {
      await db.walletDao.createWallet(
        name: 'Tunai',
        type: 'cash',
        initialBalance: 100000,
        colorHex: '#1F6E58',
        iconName: 'payments',
      );
      final archivedId = await db.walletDao.createWallet(
        name: 'Tabungan Lama',
        type: 'other',
        initialBalance: 0,
        colorHex: '#2B617A',
        iconName: 'savings',
        excludeFromOperationalBalance: true,
      );
      await db.walletDao.archiveWallet(archivedId);

      final summary = await _readSummary(db);
      expect(summary.operationalBalance, 100000);
      expect(summary.totalAssetBalance, 100000);
      expect(summary.excludedWalletCount, 0);
    },
  );

  test(
    'pengeluaran langsung dari dompet simpanan tetap terhitung di ringkasan pengeluaran dan budget bulanan',
    () async {
      final bibitId = await db.walletDao.createWallet(
        name: 'RDPU Bibit',
        type: 'other',
        initialBalance: 300000,
        colorHex: '#34796B',
        iconName: 'savings',
        excludeFromOperationalBalance: true,
      );
      final expenseCat = (await db.categoryDao
              .watchActiveCategories(type: 'expense')
              .first)
          .first;
      const period = MonthPeriod(2026, 12);
      await db.budgetReportDao.upsertBudget(
        categoryId: expenseCat.id,
        period: period,
        limitAmount: 200000,
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 75000,
        walletId: bibitId,
        categoryId: expenseCat.id,
        transactionDate: DateTime(2026, 12, 22).millisecondsSinceEpoch,
        note: 'Beli kebutuhan mendadak',
      );

      final monthly = await db.budgetReportDao.watchMonthlySummary(period).first;
      expect(monthly.totalExpense, 75000);

      final budgets = await db.budgetReportDao.watchMonthlyBudgets(period).first;
      expect(budgets.single.spentAmount, 75000);
    },
  );

  test(
    'updateWallet dapat mengubah excludeFromOperationalBalance dan mempertahankan nilai lama saat parameter dihilangkan',
    () async {
      final id = await db.walletDao.createWallet(
        name: 'Bibit',
        type: 'other',
        initialBalance: 100000,
        colorHex: '#34796B',
        iconName: 'savings',
      );
      await db.walletDao.updateWallet(
        id,
        name: 'RDPU Bibit',
        type: 'other',
        initialBalance: 100000,
        colorHex: '#34796B',
        iconName: 'savings',
        excludeFromOperationalBalance: true,
      );
      var row = await (db.select(
        db.wallets,
      )..where((w) => w.id.equals(id))).getSingle();
      expect(row.excludeFromOperationalBalance, isTrue);

      await db.walletDao.updateWallet(
        id,
        name: 'RDPU Bibit Utama',
        type: 'other',
        initialBalance: 100000,
        colorHex: '#34796B',
        iconName: 'savings',
      );
      row = await (db.select(
        db.wallets,
      )..where((w) => w.id.equals(id))).getSingle();
      expect(row.name, 'RDPU Bibit Utama');
      expect(row.excludeFromOperationalBalance, isTrue);
    },
  );

  test(
    'round-trip ekspor & impor JSON v3 mempertahankan exclude_from_operational_balance dan app_schema_version 3',
    () async {
      await db.walletDao.createWallet(
        name: 'Tunai',
        type: 'cash',
        initialBalance: 81000,
        colorHex: '#1F6E58',
        iconName: 'payments',
      );
      await db.walletDao.createWallet(
        name: 'RDPU Bibit',
        type: 'other',
        initialBalance: 300000,
        colorHex: '#34796B',
        iconName: 'savings',
        excludeFromOperationalBalance: true,
      );

      final exported = await backupService.exportToJsonString();
      final decoded = jsonDecode(exported) as Map<String, dynamic>;
      expect(decoded['app_schema_version'], db.schemaVersion);
      final rawWallets = decoded['wallets'] as List<dynamic>;
      expect(
        (rawWallets.firstWhere((w) => w['name'] == 'Tunai')
            as Map<String, dynamic>)['exclude_from_operational_balance'],
        isFalse,
      );
      expect(
        (rawWallets.firstWhere((w) => w['name'] == 'RDPU Bibit')
            as Map<String, dynamic>)['exclude_from_operational_balance'],
        isTrue,
      );

      await db.close();
      db = AppDatabase(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );
      backupService = JsonBackupService(db);
      await backupService.restoreFromJsonString(exported);

      final summary = await _readSummary(db);
      expect(summary.operationalBalance, 81000);
      expect(summary.totalAssetBalance, 381000);
      expect(summary.excludedWalletCount, 1);
    },
  );

  test(
    'impor JSON v2 lama tanpa exclude_from_operational_balance berhasil dengan default false, dan menolak nilai non-boolean',
    () async {
      final now = DateTime(2026, 12, 15).millisecondsSinceEpoch;
      final legacyV2Payload = jsonEncode({
        'backup_format_version': 2,
        'app_schema_version': 2,
        'exported_at': '2026-12-15T00:00:00Z',
        'wallets': [
          {
            'id': 1,
            'name': 'Tunai',
            'type': 'cash',
            'initial_balance': 50000,
            'color_hex': '#1F6E58',
            'icon_name': 'payments',
            'is_archived': false,
            'created_at': now,
          },
          {
            'id': 2,
            'name': 'Seabank',
            'type': 'bank',
            'initial_balance': 100000,
            'color_hex': '#2B617A',
            'icon_name': 'account_balance',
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

      await backupService.restoreFromJsonString(legacyV2Payload);
      final wallets = await db.select(db.wallets).get();
      expect(wallets.length, 2);
      expect(
        wallets.every((w) => w.excludeFromOperationalBalance == false),
        isTrue,
      );

      final invalidTypePayload = jsonEncode({
        'backup_format_version': 2,
        'app_schema_version': 3,
        'exported_at': '2026-12-22T00:00:00Z',
        'wallets': [
          {
            'id': 1,
            'name': 'Tunai',
            'type': 'cash',
            'initial_balance': 50000,
            'color_hex': '#1F6E58',
            'icon_name': 'payments',
            'is_archived': false,
            'exclude_from_operational_balance': 'ya',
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

      await expectLater(
        backupService.restoreFromJsonString(invalidTypePayload),
        throwsA(
          isA<BackupValidationException>().having(
            (e) => e.message,
            'message',
            contains('boolean'),
          ),
        ),
      );
      // Pastikan null juga ditolak ketika key hadir eksplisit
      final nullValuePayload = invalidTypePayload.replaceFirst('"ya"', 'null');
      await expectLater(
        backupService.restoreFromJsonString(nullValuePayload),
        throwsA(isA<BackupValidationException>()),
      );
    },
  );
}
