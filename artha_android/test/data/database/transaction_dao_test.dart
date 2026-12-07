import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/data/database/daos/transaction_dao.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'recordTransfer menolak dompet asal sama dengan tujuan atau nominal tidak valid',
    () async {
      final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      final w1 = wallets[0].wallet.id;
      final w2 = wallets[1].wallet.id;
      final now = DateTime(2026, 12, 7).millisecondsSinceEpoch;

      expect(
        () => db.transactionDao.recordTransfer(
          amount: 50000,
          sourceWalletId: w1,
          destinationWalletId: w1,
          transactionDate: now,
        ),
        throwsArgumentError,
      );

      expect(
        () => db.transactionDao.recordTransfer(
          amount: 0,
          sourceWalletId: w1,
          destinationWalletId: w2,
          transactionDate: now,
        ),
        throwsArgumentError,
      );

      expect(
        () => db.transactionDao.recordTransfer(
          amount: 50000,
          sourceWalletId: w1,
          destinationWalletId: w2,
          adminFee: -1000,
          transactionDate: now,
        ),
        throwsArgumentError,
      );
    },
  );

  test(
    'recordTransfer, updateTransfer, dan deleteTransaction menjaga sinkronisasi biaya admin atomik',
    () async {
      final srcId = await db.walletDao.createWallet(
        name: 'Mandiri',
        type: 'bank',
        initialBalance: 500000,
        colorHex: '#003D79',
        iconName: 'account_balance',
      );
      final dstId = await db.walletDao.createWallet(
        name: 'OVO',
        type: 'ewallet',
        initialBalance: 0,
        colorHex: '#4C3494',
        iconName: 'account_balance_wallet',
      );
      final now = DateTime(2026, 12, 7).millisecondsSinceEpoch;
      final transferId = await db.transactionDao.recordTransfer(
        amount: 100000,
        sourceWalletId: srcId,
        destinationWalletId: dstId,
        adminFee: 2500,
        transactionDate: now,
        note: 'Top up OVO',
      );
      var wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      expect(
        wallets.firstWhere((w) => w.wallet.id == srcId).currentBalance,
        397500,
      );
      expect(
        wallets.firstWhere((w) => w.wallet.id == dstId).currentBalance,
        100000,
      );

      // Edit transfer: ubah nominal ke 150.000 dan hapus biaya admin menjadi 0
      await db.transactionDao.updateTransfer(
        transferId,
        amount: 150000,
        sourceWalletId: srcId,
        destinationWalletId: dstId,
        adminFee: 0,
        transactionDate: now,
        note: 'Top up OVO bebas admin',
      );

      wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      expect(
        wallets.firstWhere((w) => w.wallet.id == srcId).currentBalance,
        350000,
      );
      expect(
        wallets.firstWhere((w) => w.wallet.id == dstId).currentBalance,
        150000,
      );
      expect((await db.select(db.transactions).get()).length, 1);

      // Tambahkan lagi biaya admin 6.500 lalu hapus transfer induk -> keduanya hilang via CASCADE
      await db.transactionDao.updateTransfer(
        transferId,
        amount: 150000,
        sourceWalletId: srcId,
        destinationWalletId: dstId,
        adminFee: 6500,
        transactionDate: now,
      );

      expect((await db.select(db.transactions).get()).length, 2);

      await db.transactionDao.deleteTransaction(transferId);
      expect(await db.select(db.transactions).get(), isEmpty);

      wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      expect(
        wallets.firstWhere((w) => w.wallet.id == srcId).currentBalance,
        500000,
      );
      expect(wallets.firstWhere((w) => w.wallet.id == dstId).currentBalance, 0);
    },
  );

  test(
    'watchTransactions menyembunyikan anak biaya admin, menggabungkan linkedAdminFee, dan memfilter akurat',
    () async {
      final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      final w1 = wallets[0].wallet.id;
      final w2 = wallets[1].wallet.id;
      final expenseCat =
          (await db.categoryDao.watchActiveCategories(type: 'expense').first)
              .first;
      final dec7 = DateTime(2026, 12, 7, 10, 0).millisecondsSinceEpoch;
      final nov30 = DateTime(2026, 11, 30, 10, 0).millisecondsSinceEpoch;

      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 45000,
        walletId: w1,
        categoryId: expenseCat.id,
        transactionDate: dec7,
        note: 'Kopi Pagi',
      );
      await db.transactionDao.recordTransfer(
        amount: 100000,
        sourceWalletId: w1,
        destinationWalletId: w2,
        adminFee: 2500,
        transactionDate: dec7,
        note: 'Top up saldo',
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 20000,
        walletId: w1,
        categoryId: expenseCat.id,
        transactionDate: nov30,
        note: 'Bulan lalu',
      );

      final decList = await db.transactionDao
          .watchTransactions(TransactionFilter(period: MonthPeriod(2026, 12)))
          .first;
      expect(decList.length, 2);
      final transferDetail = decList.firstWhere(
        (d) => d.transaction.type == 'transfer',
      );
      expect(transferDetail.linkedAdminFee?.amount, 2500);
      expect(transferDetail.destinationWallet?.id, w2);

      // Filter by destination wallet finds the transfer as well
      final destWalletList = await db.transactionDao
          .watchTransactions(
            TransactionFilter(period: MonthPeriod(2026, 12), walletId: w2),
          )
          .first;
      expect(destWalletList.length, 1);
      expect(destWalletList.first.transaction.type, 'transfer');

      // Case-insensitive search
      final searched = await db.transactionDao
          .watchTransactions(const TransactionFilter(searchQuery: 'kopi'))
          .first;
      expect(searched.length, 1);
      expect(searched.first.transaction.amount, 45000);
    },
  );
}
