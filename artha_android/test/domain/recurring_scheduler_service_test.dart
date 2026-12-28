import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/domain/services/recurring_scheduler_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late RecurringSchedulerService scheduler;
  late int primaryWalletId;
  late int secondaryWalletId;
  late int incomeCategoryId;
  late int expenseCategoryId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    scheduler = RecurringSchedulerService(db);

    final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
    primaryWalletId = wallets[0].wallet.id;
    secondaryWalletId = wallets[1].wallet.id;
    incomeCategoryId =
        (await db.categoryDao.watchActiveCategories(type: 'income').first)
            .first
            .id;
    expenseCategoryId =
        (await db.categoryDao.watchActiveCategories(type: 'expense').first)
            .first
            .id;
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'aturan Gaji Bulanan tgl 20 (autoPost: false) membuat 1 pending tanpa mengubah saldo dan tidak duplikat 3x',
    () async {
      final walletBefore =
          (await db.walletDao.watchActiveWalletsWithBalance().first)
              .firstWhere((w) => w.wallet.id == primaryWalletId)
              .currentBalance;

      final ruleId = await db.recurringDao.createRule(
        title: 'Gaji Bulanan',
        type: 'income',
        amount: 200000,
        walletId: primaryWalletId,
        categoryId: incomeCategoryId,
        dayOfMonth: 20,
        autoPost: false,
      );

      final count1 = await scheduler.materializeDueRules(DateTime(2026, 12, 20));
      final count2 = await scheduler.materializeDueRules(DateTime(2026, 12, 20));
      final count3 = await scheduler.materializeDueRules(DateTime(2026, 12, 20));

      expect(count1, 1);
      expect(count2, 0);
      expect(count3, 0);

      final pending = await db.pendingInboxDao.watchPendingItems().first;
      expect(pending.length, 1);
      expect(pending.first.dedupKey, 'recurring:$ruleId:2026-12');
      expect(pending.first.amount, 200000);
      expect(pending.first.note, 'Gaji Bulanan');

      final walletAfter =
          (await db.walletDao.watchActiveWalletsWithBalance().first)
              .firstWhere((w) => w.wallet.id == primaryWalletId)
              .currentBalance;
      expect(walletAfter, walletBefore);
    },
  );

  test(
    'clamping bulan pendek: dayOfMonth 31 jatuh tempo pada 28 Feb 2026',
    () async {
      await db.recurringDao.createRule(
        title: 'Tagihan Akhir Bulan',
        type: 'expense',
        amount: 150000,
        walletId: primaryWalletId,
        categoryId: expenseCategoryId,
        dayOfMonth: 31,
        autoPost: false,
      );

      final beforeDue = await scheduler.materializeDueRules(
        DateTime(2026, 2, 27),
      );
      expect(beforeDue, 0);

      final onDue = await scheduler.materializeDueRules(DateTime(2026, 2, 28));
      expect(onDue, 1);

      final pending = await db.pendingInboxDao.watchPendingItems().first;
      expect(pending.length, 1);
      expect(pending.first.dedupKey, endsWith(':2026-02'));
    },
  );

  test(
    'catch-up bulan berjalan saja: lastTriggeredPeriod 2026-09 pada 2026-12-20 hanya memicu 2026-12',
    () async {
      final ruleId = await db.recurringDao.createRule(
        title: 'Internet Rumah',
        type: 'expense',
        amount: 350000,
        walletId: primaryWalletId,
        categoryId: expenseCategoryId,
        dayOfMonth: 15,
        autoPost: false,
        lastTriggeredPeriod: '2026-09',
      );

      final count = await scheduler.materializeDueRules(DateTime(2026, 12, 20));
      expect(count, 1);

      final pending = await db.pendingInboxDao.watchPendingItems().first;
      expect(pending.length, 1);
      expect(pending.first.dedupKey, 'recurring:$ruleId:2026-12');
    },
  );

  test(
    'autoPost true langsung mencatat transaksi, memperbarui saldo, dan mengisi lastTriggeredPeriod',
    () async {
      final walletBefore =
          (await db.walletDao.watchActiveWalletsWithBalance().first)
              .firstWhere((w) => w.wallet.id == primaryWalletId)
              .currentBalance;

      final ruleId = await db.recurringDao.createRule(
        title: 'Uang Saku Otomatis',
        type: 'income',
        amount: 500000,
        walletId: primaryWalletId,
        categoryId: incomeCategoryId,
        dayOfMonth: 5,
        autoPost: true,
      );

      final count = await scheduler.materializeDueRules(DateTime(2026, 12, 20));
      expect(count, 1);

      final txs = await db.select(db.transactions).get();
      expect(txs.length, 1);
      expect(txs.first.type, 'income');
      expect(txs.first.amount, 500000);
      expect(txs.first.note, 'Uang Saku Otomatis');

      final walletAfter =
          (await db.walletDao.watchActiveWalletsWithBalance().first)
              .firstWhere((w) => w.wallet.id == primaryWalletId)
              .currentBalance;
      expect(walletAfter, walletBefore + 500000);

      final updatedRule = await (db.select(
        db.recurringRules,
      )..where((r) => r.id.equals(ruleId))).getSingle();
      expect(updatedRule.lastTriggeredPeriod, '2026-12');
      expect(await db.pendingInboxDao.watchPendingItems().first, isEmpty);
    },
  );

  test(
    'approvePendingItem mendukung income/expense dan transfer atomik serta menolak approval ulang',
    () async {
      await db.recurringDao.createRule(
        title: 'Top Up E-Wallet',
        type: 'expense',
        amount: 120000,
        walletId: primaryWalletId,
        categoryId: expenseCategoryId,
        dayOfMonth: 10,
        autoPost: false,
      );
      await scheduler.materializeDueRules(DateTime(2026, 12, 15));

      final pendingItem =
          (await db.pendingInboxDao.watchPendingItems().first).single;

      final walletsBefore = await db.walletDao
          .watchActiveWalletsWithBalance()
          .first;
      final sourceBefore = walletsBefore
          .firstWhere((w) => w.wallet.id == primaryWalletId)
          .currentBalance;
      final destBefore = walletsBefore
          .firstWhere((w) => w.wallet.id == secondaryWalletId)
          .currentBalance;

      await db.pendingInboxDao.approvePendingItem(
        pendingItem.id,
        type: 'transfer',
        walletId: primaryWalletId,
        targetWalletId: secondaryWalletId,
        amount: 120000,
        note: 'Top Up GoPay',
        occurredAt: DateTime(2026, 12, 15),
      );

      final walletsAfter = await db.walletDao
          .watchActiveWalletsWithBalance()
          .first;
      final sourceAfter = walletsAfter
          .firstWhere((w) => w.wallet.id == primaryWalletId)
          .currentBalance;
      final destAfter = walletsAfter
          .firstWhere((w) => w.wallet.id == secondaryWalletId)
          .currentBalance;
      expect(sourceAfter, sourceBefore - 120000);
      expect(destAfter, destBefore + 120000);

      expect(await db.pendingInboxDao.watchPendingItems().first, isEmpty);

      await expectLater(
        db.pendingInboxDao.approvePendingItem(
          pendingItem.id,
          type: 'expense',
          walletId: primaryWalletId,
          categoryId: expenseCategoryId,
          amount: 120000,
          note: 'Double approve',
          occurredAt: DateTime(2026, 12, 15),
        ),
        throwsA(isA<StateError>()),
      );

      // Uji approval income standar
      final incomeRuleId = await db.recurringDao.createRule(
        title: 'Dividen Bulanan',
        type: 'income',
        amount: 75000,
        walletId: primaryWalletId,
        categoryId: incomeCategoryId,
        dayOfMonth: 12,
        autoPost: false,
      );
      await scheduler.materializeDueRules(DateTime(2026, 12, 15));
      final incomePending =
          (await db.pendingInboxDao.watchPendingItems().first)
              .singleWhere((p) => p.sourceRuleId == incomeRuleId);
      await db.pendingInboxDao.approvePendingItem(
        incomePending.id,
        type: 'income',
        walletId: primaryWalletId,
        categoryId: incomeCategoryId,
        amount: 75000,
        note: 'Dividen Bulanan',
        occurredAt: DateTime(2026, 12, 15),
      );
      final sourceAfterIncome =
          (await db.walletDao.watchActiveWalletsWithBalance().first)
              .firstWhere((w) => w.wallet.id == primaryWalletId)
              .currentBalance;
      expect(sourceAfterIncome, sourceAfter + 75000);
    },
  );

  test(
    'aturan baru dengan dayOfMonth < today.day (7 pada 2026-12-28) tidak memicu bulan ini dan baru aktif 2027-01-07',
    () async {
      final createdAt = DateTime(2026, 12, 28);
      final initialPeriod =
          RecurringSchedulerService.initialLastTriggeredPeriod(
            dayOfMonth: 7,
            now: createdAt,
          );
      expect(initialPeriod, '2026-12');
      expect(
        RecurringSchedulerService.initialLastTriggeredPeriod(
          dayOfMonth: 28,
          now: createdAt,
        ),
        isNull,
      );
      expect(
        RecurringSchedulerService.initialLastTriggeredPeriod(
          dayOfMonth: 30,
          now: createdAt,
        ),
        isNull,
      );

      final ruleId = await db.recurringDao.createRule(
        title: 'Sewa Kost',
        type: 'expense',
        amount: 1000000,
        walletId: primaryWalletId,
        categoryId: expenseCategoryId,
        dayOfMonth: 7,
        autoPost: false,
        lastTriggeredPeriod: initialPeriod,
      );

      final sameDayCount = await scheduler.materializeDueRules(createdAt);
      expect(sameDayCount, 0);
      expect(await db.pendingInboxDao.watchPendingItems().first, isEmpty);

      final nextMonthCount = await scheduler.materializeDueRules(
        DateTime(2027, 1, 7),
      );
      expect(nextMonthCount, 1);

      final pending = await db.pendingInboxDao.watchPendingItems().first;
      expect(pending.length, 1);
      expect(pending.first.dedupKey, 'recurring:$ruleId:2027-01');
    },
  );
}
