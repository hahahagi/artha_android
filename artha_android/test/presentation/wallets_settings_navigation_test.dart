import 'package:artha_android/app.dart';
import 'package:artha_android/core/theme/app_theme.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/providers/database_providers.dart';
import 'package:drift/drift.dart' hide isNull;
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
    'tab Dompet/Utang memisahkan Pengaturan ke SettingsScreen, menyembunyikan FAB, dan bebas overflow 360x800 skala 1.6x',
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

        // FAB tampil di Dashboard, Transaksi, dan Budget
        expect(find.byKey(const Key('fab_add_button')), findsOneWidget);

        await tester.tap(find.text('Transaksi').last);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('fab_add_button')), findsOneWidget);

        await tester.tap(find.text('Budget').last);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('fab_add_button')), findsOneWidget);

        // Buka tab Dompet -> judul Dompet & Utang, tanpa FAB, tanpa Data & Pengaturan di bawah list
        await tester.tap(find.text('Dompet').last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Dompet & Utang'), findsOneWidget);
        expect(find.text('Data & Pengaturan'), findsNothing);
        expect(find.byKey(const Key('fab_add_button')), findsNothing);

        // Sub-tab Utang juga tanpa FAB
        await tester.tap(find.byKey(const Key('subtab_debts')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('fab_add_button')), findsNothing);
        expect(tester.takeException(), isNull);

        // Ketuk ikon gerigi Pengaturan -> membuka SettingsScreen
        final settingsBtn = find.byTooltip('Pengaturan');
        expect(settingsBtn, findsOneWidget);
        await tester.tap(settingsBtn);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Pengaturan'), findsOneWidget);
        expect(find.text('Otomatisasi'), findsOneWidget);
        expect(find.text('Laporan & Data'), findsOneWidget);
        expect(find.text('Aplikasi'), findsOneWidget);
        expect(find.text('Ekspor Backup (JSON)'), findsOneWidget);
        expect(find.text('v1.3.1 • DB v5'), findsOneWidget);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'mode gelap Pine Night: tombol pil + Dompet & + Utang memakai latar #141917 dan teks #F3F6E6',
    (tester) async {
      final db = _openInMemoryTestDb();
      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              themeModeProvider.overrideWith(
                () => ThemeModeNotifier(ThemeMode.dark),
              ),
            ],
            child: const ArthaApp(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Dompet').last);
        await tester.pumpAndSettle();

        final addWalletBtn = tester.widget<FilledButton>(
          find.byKey(const Key('wallet_add_button')),
        );
        expect(
          addWalletBtn.style?.backgroundColor?.resolve({}),
          const Color(0xFF141917),
        );
        expect(
          addWalletBtn.style?.foregroundColor?.resolve({}),
          const Color(0xFFF3F6E6),
        );

        await tester.tap(find.byKey(const Key('subtab_debts')));
        await tester.pumpAndSettle();

        final addDebtBtn = tester.widget<FilledButton>(
          find.byKey(const Key('debt_add_button')),
        );
        expect(
          addDebtBtn.style?.backgroundColor?.resolve({}),
          const Color(0xFF141917),
        );
        expect(
          addDebtBtn.style?.foregroundColor?.resolve({}),
          const Color(0xFFF3F6E6),
        );
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );
}
