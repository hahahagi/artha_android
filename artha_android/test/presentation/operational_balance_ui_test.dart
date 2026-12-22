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
    'saat excludedWalletCount == 0, Dashboard tidak menampilkan Total Aset:',
    (tester) async {
      final db = _openInMemoryTestDb();
      try {
        await db.delete(db.wallets).go();
        await db.walletDao.createWallet(
          name: 'Tunai',
          type: 'cash',
          initialBalance: 81000,
          colorHex: '#1F6E58',
          iconName: 'payments',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [appDatabaseProvider.overrideWithValue(db)],
            child: const ArthaApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Total Aset:'), findsNothing);
        expect(find.text('Saldo Siap Pakai'), findsNothing);
        expect(find.text('Rp 81.000'), findsOneWidget);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'saat 1 dompet dikecualikan, Dashboard menampilkan Saldo Siap Pakai dan Total Aset: (1 simpanan), mengetuknya membuka tab Dompet dengan lencana Simpanan',
    (tester) async {
      final db = _openInMemoryTestDb();
      try {
        await db.delete(db.wallets).go();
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

        await tester.pumpWidget(
          ProviderScope(
            overrides: [appDatabaseProvider.overrideWithValue(db)],
            child: const ArthaApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Saldo Siap Pakai'), findsOneWidget);
        expect(find.text('Rp 1.084.417'), findsOneWidget);
        final totalAssetRow = find.text('Total Aset: Rp 1.384.417 (1 simpanan)');
        expect(totalAssetRow, findsOneWidget);

        await tester.tap(totalAssetRow);
        await tester.pumpAndSettle();

        expect(find.text('Dompet & Utang'), findsOneWidget);
        expect(find.text('RDPU Bibit'), findsOneWidget);
        expect(find.text('Simpanan'), findsOneWidget);
        expect(find.text('Rp 1.384.417'), findsOneWidget);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets(
      'saat semua dompet aktif dikecualikan (${mode.name}), Dashboard menampilkan Rp 0 dan Total Aset penuh tanpa overflow 360x800 skala 1.6x',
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
          await db.delete(db.wallets).go();
          await db.walletDao.createWallet(
            name: 'RDPU Bibit',
            type: 'other',
            initialBalance: 300000,
            colorHex: '#34796B',
            iconName: 'savings',
            excludeFromOperationalBalance: true,
          );
          await db.walletDao.createWallet(
            name: 'Emas Tabungan Panjang',
            type: 'other',
            initialBalance: 500000,
            colorHex: '#925B00',
            iconName: 'savings',
            excludeFromOperationalBalance: true,
          );

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                appDatabaseProvider.overrideWithValue(db),
                themeModeProvider.overrideWith(() => ThemeModeNotifier(mode)),
              ],
              child: const ArthaApp(),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          expect(find.text('Saldo Siap Pakai'), findsOneWidget);
          expect(
            tester
                .widget<Text>(find.byKey(const Key('dashboard_hero_balance')))
                .data,
            'Rp 0',
          );
          expect(find.text('Total Aset: Rp 800.000 (2 simpanan)'), findsOneWidget);

          await tester.tap(find.text('Total Aset: Rp 800.000 (2 simpanan)'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Simpanan'), findsNWidgets(2));
        } finally {
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(milliseconds: 1));
          await tester.runAsync(db.close);
        }
      },
    );
  }
}
