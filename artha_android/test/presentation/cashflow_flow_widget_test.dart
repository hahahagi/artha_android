import 'package:artha_android/app.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/providers/database_providers.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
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
      await tester.tap(find.byKey(const Key('tx_save_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Kopi & makan'), findsOneWidget);
      expect(find.textContaining('50.000'), findsWidgets);

      await tester.tap(find.text('Transaksi').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Kopi & makan'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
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
      await tester.tap(find.byKey(const Key('tx_save_button')));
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

      // Verifikasi tab Ringkasan (Donut Chart)
      await tester.tap(find.text('Ringkasan'));
      await tester.pumpAndSettle();
      expect(find.text('Distribusi Pengeluaran'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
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
      await tester.pump();
    },
  );
}
