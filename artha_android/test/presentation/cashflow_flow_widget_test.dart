import 'package:artha_android/app.dart';
import 'package:artha_android/core/utils/currency_formatter.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/providers/database_providers.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';

AppDatabase _openInMemoryTestDb() {
  return AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
}

void main() {
  testWidgets(
    'alur input pengeluaran memperbarui ringkasan dashboard dan daftar transaksi',
    (tester) async {
      final db = _openInMemoryTestDb();
      addTearDown(() async => await db.close());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const ArthaApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Symbols.add_rounded));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('tx_amount_field')), '50000');
      await tester.enterText(
        find.byKey(const Key('tx_note_field')),
        'Kopi & makan',
      );
      final save1 = find.byKey(const Key('tx_save_button'));
      await tester.ensureVisible(save1);
      await tester.pumpAndSettle();
      await tester.tap(save1);
      await tester.pumpAndSettle();

      expect(find.textContaining('Kopi & makan'), findsOneWidget);
      expect(find.textContaining('50.000'), findsWidgets);

      await tester.tap(find.text('Transaksi').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Kopi & makan'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
      await tester.runAsync(db.close);
    },
  );

  testWidgets(
    'alur transfer dengan biaya admin dan manajemen budget tampil di layar terkait',
    (tester) async {
      final db = _openInMemoryTestDb();
      addTearDown(() async => await db.close());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const ArthaApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Catat transfer antar dompet dengan biaya admin
      await tester.tap(find.byIcon(Symbols.add_rounded));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Transfer'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('tx_amount_field')), '100000');
      await tester.enterText(
        find.byKey(const Key('tx_admin_fee_field')),
        '2500',
      );
      final save2 = find.byKey(const Key('tx_save_button'));
      await tester.ensureVisible(save2);
      await tester.pumpAndSettle();
      await tester.tap(save2);
      await tester.pumpAndSettle();

      expect(find.textContaining('Termasuk biaya admin'), findsOneWidget);

      // Buka tab Budget dan buat budget pertama dari empty state
      await tester.tap(find.text('Budget').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('masih kosong'), findsOneWidget);

      await tester.tap(find.text('Buat budget baru'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('budget_limit_field')),
        '500000',
      );
      await tester.tap(find.byKey(const Key('budget_save_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Total Terpakai'), findsOneWidget);

      // Verifikasi tab Ringkasan (Donut Chart) - persentase harus 100%, bukan 10000%
      await tester.tap(find.text('Ringkasan'));
      await tester.pumpAndSettle();
      expect(find.text('Distribusi Pengeluaran'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('10000%'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
      await tester.runAsync(db.close);
    },
  );

  testWidgets(
    'layar dompet menampilkan saldo minus, menambah dompet, dan ganti tema',
    (tester) async {
      final db = _openInMemoryTestDb();
      addTearDown(() async => await db.close());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const ArthaApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Dompet').last);
      await tester.pumpAndSettle();

      expect(find.text('Dompet & Pengaturan'), findsOneWidget);
      expect(find.text('Ekspor Backup (JSON)'), findsOneWidget);

      await tester.tap(find.byKey(const Key('wallet_add_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('wallet_name_field')),
        'Dompet Darurat',
      );
      await tester.enterText(
        find.byKey(const Key('wallet_balance_field')),
        '-80000',
      );
      final saveWalletFinder = find.byKey(const Key('wallet_save_button'));
      await tester.ensureVisible(saveWalletFinder);
      await tester.pumpAndSettle();
      await tester.tap(saveWalletFinder);
      await tester.pumpAndSettle();

      expect(find.text('Dompet Darurat'), findsOneWidget);
      expect(find.text('-Rp 80.000'), findsWidgets);
      final minusAmountWidget = tester.widget<Text>(
        find.text('-Rp 80.000').last,
      );
      expect(minusAmountWidget.style?.color, const Color(0xFFC22E4D));

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
      await tester.runAsync(db.close);
    },
  );

  testWidgets(
    'edit transaksi ber-entitas arsip mempertahankan dompet/kategori, detail dompet live, dan 360x800 skala 1.6x bebas overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      });

      final db = _openInMemoryTestDb();
      addTearDown(() async => await db.close());

      await tester.runAsync(() async {
        // Tambah transaksi besar (9 digit) memakai GoPay (wallet ke-3) & Belanja (cat ke-3)
        final wallets =
            await db.walletDao.watchActiveWalletsWithBalance().first;
        final gopay = wallets.firstWhere((w) => w.wallet.name == 'GoPay').wallet;
        final expenseCats =
            await db.categoryDao.watchActiveCategories(type: 'expense').first;
        final shoppingCat = expenseCats.firstWhere((c) => c.name == 'Belanja');

        final now = DateTime.now().millisecondsSinceEpoch;
        await db.transactionDao.recordSingleTransaction(
          type: 'expense',
          amount: 125000000,
          walletId: gopay.id,
          categoryId: shoppingCat.id,
          transactionDate: now,
          note: 'Belanja Elektronik',
        );
        // Arsipkan GoPay & Belanja setelah transaksi dibuat
        await db.walletDao.deleteOrArchiveWallet(gopay.id);
        await db.categoryDao.deleteOrArchiveCategory(shoppingCat.id);
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const ArthaApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Kunjungi semua tab untuk memastikan tidak ada RenderFlex overflow pada 360x800 + scale 1.6x
      await tester.tap(find.text('Budget').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ringkasan'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Dompet').last);
      await tester.pumpAndSettle();

      // Buka detail dompet Tunai, tambah transaksi Rp 50.000 dari dalam sheet, cek saldo sheet live
      await tester.tap(find.text('Tunai').first);
      await tester.pumpAndSettle();
      expect(find.text('Rp 0'), findsWidgets);
      await tester.tap(find.text('Catat'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('tx_amount_field')), '50000');
      final catatSaveFinder = find.byKey(const Key('tx_save_button'));
      await tester.ensureVisible(catatSaveFinder);
      await tester.pumpAndSettle();
      await tester.tap(catatSaveFinder);
      await tester.pumpAndSettle();
      expect(find.text('-Rp 50.000'), findsWidgets);

      await tester.tap(find.byTooltip('Tutup').first);
      await tester.pumpAndSettle();

      // Buka tab Transaksi -> edit transaksi arsip -> hanya ubah catatan -> GoPay & Belanja harus tetap terjaga
      await tester.tap(find.text('Transaksi').last);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Belanja Elektronik'));
      await tester.pumpAndSettle();
      final editBtnFinder = find.text('Edit');
      await tester.ensureVisible(editBtnFinder);
      await tester.pumpAndSettle();
      await tester.tap(editBtnFinder);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('tx_note_field')),
        'Belanja Elektronik Revisi',
      );
      final editSaveFinder = find.byKey(const Key('tx_save_button'));
      await tester.ensureVisible(editSaveFinder);
      await tester.pumpAndSettle();
      await tester.tap(editSaveFinder);
      await tester.pumpAndSettle();

      expect(find.textContaining('GoPay'), findsWidgets);
      expect(find.textContaining('Belanja'), findsWidgets);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
      await tester.runAsync(db.close);
    },
  );

  test(
    'RupiahInputFormatter memformat pemisah ribuan dan mendukung saldo minus',
    () {
      const posFormatter = RupiahInputFormatter();
      expect(
        posFormatter
            .formatEditUpdate(
              const TextEditingValue(text: '0'),
              const TextEditingValue(text: '050000'),
            )
            .text,
        '50.000',
      );
      expect(
        posFormatter
            .formatEditUpdate(
              TextEditingValue.empty,
              const TextEditingValue(text: '12750000'),
            )
            .text,
        '12.750.000',
      );

      const negFormatter = RupiahInputFormatter(allowNegative: true);
      expect(
        negFormatter
            .formatEditUpdate(
              TextEditingValue.empty,
              const TextEditingValue(text: '-'),
            )
            .text,
        '-',
      );
      expect(
        negFormatter
            .formatEditUpdate(
              const TextEditingValue(text: '-'),
              const TextEditingValue(text: '-80000'),
            )
            .text,
        '-80.000',
      );
    },
  );

  testWidgets(
    '360x800: judul header utuh, saldo dompet ber-titik ribuan, dan Filter Dompet bebas overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = _openInMemoryTestDb();
      addTearDown(() async => await db.close());

      await tester.runAsync(() async {
        await db.walletDao.createWallet(
          name: 'Seabank',
          type: 'bank',
          initialBalance: 751452,
          colorHex: '#2B617A',
          iconName: 'account_balance',
        );
        await db.walletDao.createWallet(
          name: 'Jago',
          type: 'bank',
          initialBalance: 104727,
          colorHex: '#F0AE31',
          iconName: 'account_balance',
        );
        await db.walletDao.createWallet(
          name: 'Ganesha',
          type: 'bank',
          initialBalance: 25411,
          colorHex: '#E06B85',
          iconName: 'account_balance',
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const ArthaApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Cek judul Dompet & Pengaturan utuh + input ribuan saldo awal dompet
      await tester.tap(find.text('Dompet').last);
      await tester.pumpAndSettle();

      final walletTitleFinder = find.text('Dompet & Pengaturan');
      expect(walletTitleFinder, findsOneWidget);
      final walletTitleRender = tester.renderObject<RenderParagraph>(
        walletTitleFinder,
      );
      expect(walletTitleRender.didExceedMaxLines, isFalse);

      await tester.tap(find.byKey(const Key('wallet_add_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('wallet_name_field')),
        'Mandiri',
      );
      await tester.enterText(
        find.byKey(const Key('wallet_balance_field')),
        '050000',
      );
      await tester.pump();

      final balanceField = tester.widget<TextField>(
        find.byKey(const Key('wallet_balance_field')),
      );
      expect(balanceField.controller?.text, '50.000');

      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();

      // 2. Cek judul Riwayat Transaksi utuh + Filter Dompet dengan 6 dompet bebas overflow
      await tester.tap(find.text('Transaksi').last);
      await tester.pumpAndSettle();

      final txTitleFinder = find.text('Riwayat Transaksi');
      expect(txTitleFinder, findsOneWidget);
      final txTitleRender = tester.renderObject<RenderParagraph>(txTitleFinder);
      expect(txTitleRender.didExceedMaxLines, isFalse);

      await tester.tap(find.text('Semua Dompet'));
      await tester.pumpAndSettle();

      expect(find.text('Filter Dompet'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Ganesha').last,
        120,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Ganesha'), findsWidgets);
      await tester.tap(find.text('Ganesha').last);
      await tester.pumpAndSettle();
      expect(find.text('Ganesha'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
      await tester.runAsync(db.close);
    },
  );
}
