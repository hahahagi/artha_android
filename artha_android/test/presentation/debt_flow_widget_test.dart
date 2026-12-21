import 'package:artha_android/app.dart';
import 'package:artha_android/core/theme/app_theme.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/providers/database_providers.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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
    'alur utang PayLater cicilan: strip dashboard kondisional, navigasi ke sub-tab Utang, bayar cicilan, riwayat detail, dan lunas',
    (tester) async {
      final db = _openInMemoryTestDb();
      try {

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const ArthaApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Strip utang aktif belum tampil ketika belum ada utang/piutang
      expect(find.byKey(const Key('dashboard_active_debt_strip')), findsNothing);

      // Buka tab Dompet -> pilih sub-tab Utang -> tambah PayLater 3x
      await tester.tap(find.text('Dompet').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('subtab_debts')));
      await tester.pumpAndSettle();
      expect(find.text('Total Utang'), findsOneWidget);
      expect(find.text('Total Piutang'), findsOneWidget);

      await tester.tap(find.byKey(const Key('debt_add_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('debt_party_field')),
        'SPayLater',
      );
      await tester.enterText(
        find.byKey(const Key('debt_amount_field')),
        '300000',
      );
      await tester.tap(find.text('3x'));
      await tester.pumpAndSettle();

      final saveDebtBtn = find.byKey(const Key('debt_save_button'));
      await tester.ensureVisible(saveDebtBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveDebtBtn);
      await tester.pumpAndSettle();

      expect(find.text('SPayLater'), findsOneWidget);
      expect(find.text('0/3 cicilan'), findsOneWidget);
      expect(find.text('Rp 300.000'), findsWidgets);

      // Kembali ke Dashboard -> strip kondisional tampil & Total Saldo Bersih tetap Rp 0
      await tester.tap(find.text('Dashboard').last);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('dashboard_active_debt_strip')),
        findsOneWidget,
      );
      expect(
        find.text('1 Utang aktif • Sisa Rp 300.000'),
        findsOneWidget,
      );
      expect(find.text('Rp 0'), findsWidgets);

      // Ketuk strip Dashboard -> langsung terbuka ke sub-tab Utang
      await tester.tap(find.byKey(const Key('dashboard_active_debt_strip')));
      await tester.pumpAndSettle();
      expect(find.text('SPayLater'), findsOneWidget);

      // Bayar cicilan pertama (saran Rp 100.000 + kategori default Cicilan & Utang)
      await tester.tap(find.text('Bayar'));
      await tester.pumpAndSettle();
      expect(find.text('Cicilan & Utang'), findsOneWidget);

      final amountField = tester.widget<TextField>(
        find.byKey(const Key('debt_payment_amount_field')),
      );
      expect(amountField.controller?.text, '100.000');

      final savePayBtn = find.byKey(const Key('debt_payment_save_button'));
      await tester.ensureVisible(savePayBtn);
      await tester.pumpAndSettle();
      await tester.tap(savePayBtn);
      await tester.pumpAndSettle();

      expect(find.text('1/3 cicilan'), findsOneWidget);
      expect(find.text('Rp 200.000'), findsWidgets);

      // Buka detail utang untuk cek riwayat cicilan
      await tester.tap(find.text('SPayLater'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Riwayat Pencairan & Cicilan'),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(find.text('Riwayat Pencairan & Cicilan'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Cicilan & Utang').last,
        120,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(find.text('Cicilan & Utang'), findsOneWidget);

      // Tutup detail sheet lalu lunasi penuh sisa utang
      await tester.tap(find.byTooltip('Tutup').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bayar'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('debt_pay_mode_full')));
      await tester.pumpAndSettle();

      final savePayBtn2 = find.byKey(const Key('debt_payment_save_button'));
      await tester.ensureVisible(savePayBtn2);
      await tester.pumpAndSettle();
      await tester.tap(savePayBtn2);
      await tester.pumpAndSettle();

      // Berpindah ke filter Lunas dan strip Dashboard hilang
      expect(find.text('SPayLater'), findsNothing);
      await tester.tap(find.byKey(const Key('debt_filter_settled')));
      await tester.pumpAndSettle();
      expect(find.text('SPayLater'), findsOneWidget);

      await tester.tap(find.text('Dashboard').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dashboard_active_debt_strip')), findsNothing);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'piutang dengan pencairan dompet tampil dengan badge di tab Transaksi dan blokir hapus disbursement',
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
      try {

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const ArthaApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Dompet').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('subtab_debts')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('debt_add_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('debt_dir_receivable')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('debt_party_field')), 'Budi');
      await tester.enterText(
        find.byKey(const Key('debt_amount_field')),
        '150000',
      );
      await tester.pumpAndSettle();

      final saveBtn = find.byKey(const Key('debt_save_button'));
      await tester.scrollUntilVisible(
        saveBtn,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(find.text('Budi'), findsOneWidget);
      expect(find.text('Piutang'), findsWidgets);
      expect(find.text('Terima'), findsOneWidget);

      // Cek badge Piutang & proteksi hapus disbursement di Tab Transaksi
      await tester.tap(find.text('Transaksi').last);
      await tester.pumpAndSettle();

      expect(find.text('Budi'), findsOneWidget);
      expect(find.text('Piutang'), findsOneWidget);
      final amountText = tester.widget<Text>(find.text('-Rp 150.000').last);
      expect(amountText.style?.color, ArthaColors.light.transfer);

      await tester.tap(find.text('Budi'));
      await tester.pumpAndSettle();

      expect(find.text('Pencairan Awal'), findsOneWidget);
      expect(find.text('Hapus'), findsNothing);
      final manageDebtBtn = find.byKey(const Key('tx_manage_debt_button'));
      await tester.ensureVisible(manageDebtBtn);
      await tester.pumpAndSettle();
      await tester.tap(manageDebtBtn);
      await tester.pumpAndSettle();

      // Membuka DebtDetailSheet langsung untuk Budi (360x800 skala 1.6x)
      final detailScrollable = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(
        find.text('Arsipkan'),
        120,
        scrollable: detailScrollable,
      );
      expect(find.text('Arsipkan'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Hapus Permanen'),
        120,
        scrollable: detailScrollable,
      );
      expect(find.text('Hapus Permanen'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Riwayat Pencairan & Cicilan'),
        120,
        scrollable: detailScrollable,
      );
      expect(find.text('Riwayat Pencairan & Cicilan'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byTooltip('Tutup'),
        -120,
        scrollable: detailScrollable,
      );
      await tester.tap(find.byTooltip('Tutup').first);
      await tester.pumpAndSettle();
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'utang tunai menampilkan badge Utang di Transaksi serta mendukung Tandai Lunas dan Arsipkan dari detail sheet',
    (tester) async {
      final db = _openInMemoryTestDb();
      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [appDatabaseProvider.overrideWithValue(db)],
            child: const ArthaApp(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Dompet').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('subtab_debts')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('debt_add_button')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('debt_party_field')),
          'Pak Andi',
        );
        await tester.enterText(
          find.byKey(const Key('debt_amount_field')),
          '250000',
        );
        final affectSwitch = find.byKey(const Key('debt_affect_wallet_switch'));
        await tester.ensureVisible(affectSwitch);
        await tester.pumpAndSettle();
        await tester.tap(affectSwitch);
        await tester.pumpAndSettle();

        final saveBtn = find.byKey(const Key('debt_save_button'));
        await tester.ensureVisible(saveBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        // Tab Transaksi menampilkan debt_in dengan badge Utang & nominal +Rp 250.000
        // (muncul 2x: pada header harian hasil P1-3 dan pada baris transaksi)
        await tester.tap(find.text('Transaksi').last);
        await tester.pumpAndSettle();
        expect(find.text('Pak Andi'), findsOneWidget);
        expect(find.text('Utang'), findsOneWidget);
        expect(find.text('+Rp 250.000'), findsNWidgets(2));

        // Kembali ke Dompet > Utang, buka detail sheet -> Tandai Lunas -> lalu Arsipkan
        await tester.tap(find.text('Dompet').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pak Andi'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Tandai Lunas'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tandai Lunas').last);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('debt_filter_settled')));
        await tester.pumpAndSettle();
        expect(find.text('Pak Andi'), findsOneWidget);

        // Buka kembali utang yang ditutup manual (closedAt != null, belum lunas penuh)
        await tester.tap(find.text('Pak Andi'));
        await tester.pumpAndSettle();
        final reopenBtn = find.byKey(const Key('debt_reopen_button'));
        expect(reopenBtn, findsOneWidget);
        await tester.tap(reopenBtn);
        await tester.pumpAndSettle();
        expect(find.text('Pak Andi'), findsNothing);

        // Kembali ke filter Aktif -> Tandai Lunas lagi -> Arsipkan
        await tester.tap(find.byKey(const Key('debt_filter_active')));
        await tester.pumpAndSettle();
        expect(find.text('Pak Andi'), findsOneWidget);
        await tester.tap(find.text('Pak Andi'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tandai Lunas'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tandai Lunas').last);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('debt_filter_settled')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pak Andi'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Arsipkan'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Arsipkan').last);
        await tester.pumpAndSettle();

        expect(find.text('Pak Andi'), findsNothing);

        // Buka dari tab Transaksi -> tombol "Kelola di Detail Utang" tetap bisa membuka utang arsip
        await tester.tap(find.text('Transaksi').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pak Andi'));
        await tester.pumpAndSettle();
        expect(find.text('Hapus'), findsNothing);
        await tester.tap(find.byKey(const Key('tx_manage_debt_button')));
        await tester.pumpAndSettle();
        expect(find.text('Arsip'), findsOneWidget);
        expect(find.text('Pulihkan'), findsOneWidget);
        expect(find.text('Hapus Permanen'), findsOneWidget);
        await tester.tap(find.byTooltip('Tutup').first);
        await tester.pumpAndSettle();

        // Buka tab Dompet > filter Arsip -> pulihkan dan hapus permanen tersedia di detail sheet
        await tester.tap(find.text('Dompet').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('debt_filter_archived')));
        await tester.pumpAndSettle();
        expect(find.text('Pak Andi'), findsOneWidget);
        await tester.tap(find.text('Pak Andi'));
        await tester.pumpAndSettle();
        expect(find.text('Pulihkan'), findsOneWidget);
        expect(find.text('Hapus Permanen'), findsOneWidget);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'pemilih tanggal pada DebtFormSheet dan DebtPaymentSheet diteruskan ke transactionDate DAO',
    (tester) async {
      final db = _openInMemoryTestDb();
      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [appDatabaseProvider.overrideWithValue(db)],
            child: const ArthaApp(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Dompet').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('subtab_debts')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('debt_add_button')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('debt_party_field')),
          'Rina',
        );
        await tester.enterText(
          find.byKey(const Key('debt_amount_field')),
          '200000',
        );
        final affectSwitch = find.byKey(const Key('debt_affect_wallet_switch'));
        await tester.ensureVisible(affectSwitch);
        await tester.pumpAndSettle();
        await tester.tap(affectSwitch);
        await tester.pumpAndSettle();

        final txDateBtn = find.byKey(const Key('debt_tx_date_button'));
        await tester.ensureVisible(txDateBtn);
        await tester.pumpAndSettle();
        await tester.tap(txDateBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.text('10').first);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        final saveBtn = find.byKey(const Key('debt_save_button'));
        await tester.ensureVisible(saveBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        // Bayar cicilan dengan tanggal berbeda (tanggal 15)
        await tester.tap(find.text('Bayar'));
        await tester.pumpAndSettle();
        final payDateBtn = find.byKey(const Key('debt_payment_date_button'));
        await tester.ensureVisible(payDateBtn);
        await tester.pumpAndSettle();
        await tester.tap(payDateBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.text('15').first);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('debt_payment_amount_field')),
          '50000',
        );
        final savePayBtn = find.byKey(const Key('debt_payment_save_button'));
        await tester.ensureVisible(savePayBtn);
        await tester.pumpAndSettle();
        await tester.tap(savePayBtn);
        await tester.pumpAndSettle();

        final txs = await tester.runAsync(
          () => db.select(db.transactions).get(),
        );
        final disb = txs!.singleWhere((t) => t.debtEntryKind == 'disbursement');
        final pay = txs.singleWhere((t) => t.debtEntryKind == 'payment');
        expect(DateTime.fromMillisecondsSinceEpoch(disb.transactionDate).day, 10);
        expect(DateTime.fromMillisecondsSinceEpoch(pay.transactionDate).day, 15);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );
}
