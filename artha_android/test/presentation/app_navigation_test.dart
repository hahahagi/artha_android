import 'package:artha_android/app.dart';
import 'package:artha_android/core/widgets/artha_widgets.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/providers/database_providers.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';

void main() {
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
      await tester.scrollUntilVisible(
        find.text('Versi Aplikasi'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Versi Aplikasi'), findsOneWidget);
      expect(find.byType(ArthaBrandMark), findsOneWidget);

      await tester.tap(find.text('Budget').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Budget Bulan'), findsOneWidget);

      await tester.tap(find.byIcon(Symbols.add_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Catat Transaksi'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
      await tester.runAsync(db.close);
    },
  );
}
