import 'package:artha_android/core/utils/artha_error.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:drift/drift.dart' hide isNotNull;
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
    'watchActiveWalletsWithBalance menghitung saldo dinamis termasuk saldo minus',
    () async {
      final bankId = await db.walletDao.createWallet(
        name: 'BCA',
        type: 'bank',
        initialBalance: 100000,
        colorHex: '#1565C0',
        iconName: 'account_balance',
      );
      final ewalletId = await db.walletDao.createWallet(
        name: 'GoPay',
        type: 'ewallet',
        initialBalance: 20000,
        colorHex: '#00AA13',
        iconName: 'account_balance_wallet',
      );
      final expenseCat =
          (await db.categoryDao.watchActiveCategories(type: 'expense').first)
              .first;
      final now = DateTime(2026, 12, 7).millisecondsSinceEpoch;

      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              type: 'expense',
              amount: 150000,
              walletId: bankId,
              categoryId: Value(expenseCat.id),
              transactionDate: now,
              createdAt: now,
              updatedAt: now,
            ),
          );

      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              type: 'transfer',
              amount: 30000,
              walletId: bankId,
              destinationWalletId: Value(ewalletId),
              transactionDate: now,
              createdAt: now,
              updatedAt: now,
            ),
          );

      final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      expect(
        wallets.firstWhere((w) => w.wallet.id == bankId).currentBalance,
        -80000,
      );
      expect(
        wallets.firstWhere((w) => w.wallet.id == ewalletId).currentBalance,
        50000,
      );
    },
  );

  test(
    'deleteOrArchive menolak kategori sistem dan mengarsipkan entitas yang sudah terpakai',
    () async {
      final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      final walletId = wallets.first.wallet.id;
      final userCat =
          (await db.categoryDao.watchActiveCategories(type: 'expense').first)
              .first;
      final systemCat =
          (await db.categoryDao
                  .watchActiveCategories(type: 'expense', includeSystem: true)
                  .first)
              .firstWhere((c) => c.isSystem);
      final now = DateTime(2026, 12, 7).millisecondsSinceEpoch;

      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              type: 'expense',
              amount: 25000,
              walletId: walletId,
              categoryId: Value(userCat.id),
              transactionDate: now,
              createdAt: now,
              updatedAt: now,
            ),
          );

      expect(
        () => db.categoryDao.deleteOrArchiveCategory(systemCat.id),
        throwsStateError,
      );
      // Saldo dompet tidak 0 (-25000), pengarsipan wajib diblokir
      await expectLater(
        db.walletDao.deleteOrArchiveWallet(walletId),
        throwsStateError,
      );

      final incomeCat =
          (await db.categoryDao.watchActiveCategories(type: 'income').first)
              .first;
      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              type: 'income',
              amount: 25000,
              walletId: walletId,
              categoryId: Value(incomeCat.id),
              transactionDate: now,
              createdAt: now,
              updatedAt: now,
            ),
          );

      // Setelah saldo kembali 0, dompet bisa diarsipkan dan dipulihkan
      expect(await db.walletDao.deleteOrArchiveWallet(walletId), isFalse);
      expect(await db.categoryDao.deleteOrArchiveCategory(userCat.id), isFalse);
      final activeWallets = await db.walletDao
          .watchActiveWalletsWithBalance()
          .first;
      expect(activeWallets.any((w) => w.wallet.id == walletId), isFalse);
      final archivedWallets = await db.walletDao
          .watchArchivedWalletsWithBalance()
          .first;
      expect(archivedWallets.any((w) => w.wallet.id == walletId), isTrue);
      expect((await db.select(db.transactions).get()).length, 2);

      await db.walletDao.restoreWallet(walletId);
      final restoredWallets = await db.walletDao
          .watchActiveWalletsWithBalance()
          .first;
      expect(restoredWallets.any((w) => w.wallet.id == walletId), isTrue);
      expect(
        await db.walletDao.watchArchivedWalletsWithBalance().first,
        isEmpty,
      );
    },
  );

  test(
    'membuat ulang kategori yang diarsipkan mengaktifkan kembali kategori lama, dan nama aktif duplikat ditolak bersih',
    () async {
      final walletId =
          (await db.walletDao.watchActiveWalletsWithBalance().first)
              .first
              .wallet
              .id;
      final catId = await db.categoryDao.createCategory(
        name: 'Kopi Spesial',
        type: 'expense',
        colorHex: '#EC6280',
        iconName: 'restaurant',
      );
      final now = DateTime(2026, 12, 7).millisecondsSinceEpoch;
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 25000,
        walletId: walletId,
        categoryId: catId,
        transactionDate: now,
      );

      // Arsipkan kategori terpakai
      final deleted = await db.categoryDao.deleteOrArchiveCategory(catId);
      expect(deleted, isFalse);

      // Membuat ulang dengan nama & tipe sama mengaktifkan kembali kategori lama
      final reactivatedId = await db.categoryDao.createCategory(
        name: 'Kopi Spesial',
        type: 'expense',
        colorHex: '#34796B',
        iconName: 'category',
      );
      expect(reactivatedId, catId);

      final activeCats = await db.categoryDao
          .watchActiveCategories(type: 'expense')
          .first;
      final restored = activeCats.firstWhere((c) => c.id == catId);
      expect(restored.isArchived, isFalse);
      expect(restored.colorHex, '#34796B');

      // Membuat nama duplikat saat sudah aktif melempar ArgumentError ramah
      await expectLater(
        () => db.categoryDao.createCategory(
          name: 'Kopi Spesial',
          type: 'expense',
          colorHex: '#EC6280',
          iconName: 'restaurant',
        ),
        throwsArgumentError,
      );
    },
  );

  test(
    'archiveWallet mengarsipkan dompet saldo 0 tanpa transaksi dan memblokir saldo != 0 dengan Rupiah terformat',
    () async {
      final zeroWalletId = await db.walletDao.createWallet(
        name: 'Dompet Kosong',
        type: 'cash',
        initialBalance: 0,
        colorHex: '#34796B',
        iconName: 'payments',
      );
      await db.walletDao.archiveWallet(zeroWalletId);

      final zeroRow = await (db.select(db.wallets)
            ..where((w) => w.id.equals(zeroWalletId)))
          .getSingleOrNull();
      expect(zeroRow, isNotNull);
      expect(zeroRow!.isArchived, isTrue);

      final fundedWalletId = await db.walletDao.createWallet(
        name: 'BCA Utama',
        type: 'bank',
        initialBalance: 1003417,
        colorHex: '#2B617A',
        iconName: 'account_balance',
      );
      Object? caught;
      try {
        await db.walletDao.archiveWallet(fundedWalletId);
      } catch (e) {
        caught = e;
      }
      expect(caught, isA<ArthaValidationException>());
      expect(caught.toString(), contains('Rp 1.003.417'));
      expect(caught.toString(), isNot(contains('Bad state:')));
    },
  );
}
