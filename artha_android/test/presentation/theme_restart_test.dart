import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/main.dart' show loadApp;
import 'package:artha_android/providers/database_providers.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  testWidgets('tema pilihan bertahan setelah aplikasi dibuka ulang', (
    tester,
  ) async {
    final previousStore = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = previousStore);
    final db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 1000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final platform = tester.platformDispatcher;
    platform.platformBrightnessTestValue = Brightness.dark;
    addTearDown(platform.clearPlatformBrightnessTestValue);

    Future<void> startApp() async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: await loadApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> choose(String label) async {
      await tester.tap(find.text('Dompet').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Pengaturan'));
      await tester.pumpAndSettle();
      final row = find.text('Tema Tampilan');
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, label));
      await tester.pumpAndSettle();
    }

    Brightness brightness() =>
        Theme.of(tester.element(find.byType(NavigationBar))).brightness;

    try {
      await startApp();
      expect(brightness(), Brightness.dark);
      await choose('Warm Retro (Terang)');
      expect(brightness(), Brightness.light);
      await tester.pumpWidget(const SizedBox());
      await startApp();
      expect(brightness(), Brightness.light);

      await choose('Pine Night (Gelap)');
      platform.platformBrightnessTestValue = Brightness.light;
      await tester.pumpWidget(const SizedBox());
      await startApp();
      expect(brightness(), Brightness.dark);

      await choose('Ikuti Sistem');
      await tester.pumpWidget(const SizedBox());
      await startApp();
      expect(brightness(), Brightness.light);
      platform.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(brightness(), Brightness.dark);
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
      await tester.runAsync(db.close);
    }
  });
}
