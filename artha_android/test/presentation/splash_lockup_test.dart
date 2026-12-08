import 'package:artha_android/app.dart';
import 'package:artha_android/core/theme/app_theme.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/providers/database_providers.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

AppDatabase _openTestDb() {
  return AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
}

void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets(
      'splash screen menampilkan logo + tulisan artha PERSONAL CASHFLOW pada ${mode.name} dan selesai tanpa overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.platformDispatcher.clearTextScaleFactorTestValue();
        });

        final db = _openTestDb();
        addTearDown(() async => await db.close());

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              themeModeProvider.overrideWith(() => ThemeModeNotifier(mode)),
            ],
            child: const ArthaApp(),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('artha'), findsOneWidget);
        expect(find.text('PERSONAL CASHFLOW'), findsOneWidget);

        await tester.pumpAndSettle();

        expect(find.text('artha'), findsNothing);
        expect(find.text('PERSONAL CASHFLOW'), findsNothing);
        expect(find.text('Halo, Artha'), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      },
    );
  }
}
