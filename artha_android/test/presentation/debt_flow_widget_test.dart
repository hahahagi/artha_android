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
      final deleteBtn = find.text('Hapus');
      await tester.ensureVisible(deleteBtn);
      await tester.pumpAndSettle();
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Hapus').last);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Pencairan awal tidak dapat dihapus langsung'),
        findsOneWidget,
      );
      expect(find.text('Budi'), findsOneWidget);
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
        await tester.tap(find.text('Transaksi').last);
        await tester.pumpAndSettle();
        expect(find.text('Pak Andi'), findsOneWidget);
        expect(find.text('Utang'), findsOneWidget);
        expect(find.text('+Rp 250.000'), findsOneWidget);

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

        await tester.tap(find.text('Pak Andi'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hapus / Arsipkan'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lanjutkan'));
        await tester.pumpAndSettle();

        expect(find.text('Pak Andi'), findsNothing);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );
}
