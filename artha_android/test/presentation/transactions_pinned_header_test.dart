import 'package:artha_android/app.dart';
import 'package:artha_android/core/theme/app_theme.dart';
import 'package:artha_android/core/utils/month_period.dart';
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
  for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets(
      'header ter-pin Transaksi pada 360x800 skala 1.6x (${themeMode.name}) tetap tampil bulan & cari dan bebas overflow saat scroll 600px',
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
        await tester.runAsync(() async {
          final wallets =
              await db.walletDao.watchActiveWalletsWithBalance().first;
          final categories =
              await db.categoryDao.watchActiveCategories(type: 'expense').first;
          final now = DateTime.now();
          final baseDate = DateTime(now.year, now.month, 20, 10);
          for (var i = 0; i < 25; i++) {
            await db.transactionDao.recordSingleTransaction(
              type: 'expense',
              amount: 15000 + (i * 1000),
              walletId: wallets.first.wallet.id,
              categoryId: categories.first.id,
              transactionDate: baseDate
                  .subtract(Duration(minutes: i * 15))
                  .millisecondsSinceEpoch,
              note: 'Belanja harian panjang untuk uji #$i',
            );
          }
        });

        try {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                appDatabaseProvider.overrideWithValue(db),
                themeModeProvider.overrideWith(() => ThemeModeNotifier(themeMode)),
              ],
              child: const ArthaApp(),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text('Transaksi').last);
          await tester.pumpAndSettle();

          final scrollable = find.byType(Scrollable).first;
          await tester.drag(scrollable, const Offset(0, -600));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          final monthBtn = find.byKey(const Key('tx_collapsed_month_button'));
          final searchBtn = find.byKey(const Key('tx_collapsed_search_button'));
          expect(monthBtn, findsOneWidget);
          expect(searchBtn, findsOneWidget);

          // Ketuk pemilih bulan pada header ter-pin
          await tester.tap(monthBtn);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final prevMonthOption = find.text('Bulan sebelumnya');
          expect(prevMonthOption, findsOneWidget);
          await tester.tap(prevMonthOption);
          await tester.pumpAndSettle();
          expect(
            find.text(MonthPeriod.current().previous().shortYearLabel),
            findsOneWidget,
          );

          // Kembali ke bulan ini agar daftar panjang tersedia lagi
          if (monthBtn.evaluate().isNotEmpty) {
            await tester.tap(monthBtn);
            await tester.pumpAndSettle();
            await tester.tap(find.text('Bulan berikutnya'));
          } else {
            await tester.tap(find.bySemanticsLabel('Bulan berikutnya'));
          }
          await tester.pumpAndSettle();

          // Pastikan header ter-pin kembali saat menguji tombol cari ter-pin
          if (searchBtn.evaluate().isEmpty) {
            await tester.drag(scrollable, const Offset(0, -600));
            await tester.pumpAndSettle();
          }

          // Ketuk ikon cari pada header ter-pin -> fokus langsung ke search field
          await tester.tap(searchBtn);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          final searchField = tester.widget<TextField>(
            find.byKey(const Key('tx_search_field')),
          );
          expect(searchField.focusNode?.hasFocus, isTrue);
        } finally {
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(milliseconds: 1));
          await tester.runAsync(db.close);
        }
      },
    );
  }
}
