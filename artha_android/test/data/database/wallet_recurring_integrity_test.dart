import 'package:artha_android/core/utils/artha_error.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/domain/services/recurring_scheduler_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late RecurringSchedulerService scheduler;
  late int incomeCategoryId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    scheduler = RecurringSchedulerService(db);
    incomeCategoryId =
        (await db.categoryDao.watchActiveCategories(type: 'income').first)
            .first
            .id;
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'mengarsipkan dompet bersaldo 0 menonaktifkan aturan rutin aktifnya sehingga scheduler tidak memicu',
    () async {
      final walletId = await db.walletDao.createWallet(
        name: 'Dompet Arsip',
        type: 'ewallet',
        initialBalance: 0,
        colorHex: '#2B617A',
        iconName: 'account_balance_wallet',
      );
      final ruleId = await db.recurringDao.createRule(
        title: 'Cashback Bulanan',
        type: 'income',
        amount: 50000,
        walletId: walletId,
        categoryId: incomeCategoryId,
        dayOfMonth: 10,
        autoPost: false,
      );

      await db.walletDao.archiveWallet(walletId);

      final wallet = await (db.select(
        db.wallets,
      )..where((w) => w.id.equals(walletId))).getSingle();
      expect(wallet.isArchived, isTrue);

      final rule = await (db.select(
        db.recurringRules,
      )..where((r) => r.id.equals(ruleId))).getSingle();
      expect(rule.isActive, isFalse);

      final triggered = await scheduler.materializeDueRules(
        DateTime(2026, 12, 20),
      );
      expect(triggered, 0);
      expect(await db.pendingInboxDao.watchPendingItems().first, isEmpty);
    },
  );

  test(
    'mengarsipkan dompet bersaldo non-nol ditolak dan aturan rutinnya tetap aktif',
    () async {
      final walletId = await db.walletDao.createWallet(
        name: 'Dompet Berisi',
        type: 'bank',
        initialBalance: 250000,
        colorHex: '#1F6E58',
        iconName: 'account_balance',
      );
      final ruleId = await db.recurringDao.createRule(
        title: 'Bunga Bank',
        type: 'income',
        amount: 10000,
        walletId: walletId,
        categoryId: incomeCategoryId,
        dayOfMonth: 25,
        autoPost: false,
      );

      await expectLater(
        db.walletDao.archiveWallet(walletId),
        throwsA(isA<ArthaValidationException>()),
      );

      final wallet = await (db.select(
        db.wallets,
      )..where((w) => w.id.equals(walletId))).getSingle();
      expect(wallet.isArchived, isFalse);

      final rule = await (db.select(
        db.recurringRules,
      )..where((r) => r.id.equals(ruleId))).getSingle();
      expect(rule.isActive, isTrue);
    },
  );
}
