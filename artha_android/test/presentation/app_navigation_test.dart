import 'package:artha_android/app.dart';
import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/core/widgets/artha_widgets.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/providers/database_providers.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Lihat semua membuka seluruh transaksi untuk bulan Dashboard', (
    tester,
  ) async {
    final db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    try {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const ArthaApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transaksi').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('tx_search_field')), 'kopi');
      await tester.tap(find.text('Dashboard').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      final all = find.text('Lihat semua');
      await tester.ensureVisible(all);
      await tester.pumpAndSettle();
      await tester.tap(all);
      await tester.pumpAndSettle();

      expect(
        find.text(MonthPeriod.current().previous().shortYearLabel),
        findsOneWidget,
      );
      expect(find.text('kopi'), findsNothing);
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
      await tester.runAsync(db.close);
    }
  });

  testWidgets(
    'ArthaApp merender 4 tab navigasi dan membuka form transaksi dari FAB',
    (tester) async {
      final db = AppDatabase(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );
      addTearDown(() async => await db.close());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const ArthaApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dashboard'), findsWidgets);
      expect(find.text('Transaksi'), findsWidgets);
      expect(find.text('Budget'), findsWidgets);
      expect(find.text('Dompet'), findsWidgets);
      expect(find.byType(ArthaBrandMark), findsOneWidget);

      await tester.tap(find.text('Dompet').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Pengaturan'));
      await tester.pumpAndSettle();
      expect(find.text('Versi Aplikasi'), findsOneWidget);
      expect(find.text('v1.3.1 • DB v5'), findsOneWidget);
      expect(find.byType(ArthaBrandMark), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Budget').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Budget Bulan'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Catat Transaksi'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
      await tester.runAsync(db.close);
    },
  );
}
