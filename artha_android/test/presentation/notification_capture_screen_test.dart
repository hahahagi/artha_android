import 'package:artha_android/core/theme/app_theme.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/data/notifications/notification_bridge_service.dart';
import 'package:artha_android/features/automation/notification_capture_screen.dart';
import 'package:artha_android/features/wallets/settings_screen.dart';
import 'package:artha_android/providers/database_providers.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

AppDatabase _openInMemoryTestDb() {
  return AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
}

void main() {
  const channel = MethodChannel(NotificationBridgeService.channelName);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> pumpCaptureScreen(
    WidgetTester tester, {
    required AppDatabase db,
    required ThemeData theme,
  }) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: theme,
          home: const NotificationCaptureScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'saat izin belum aktif: tampil status Belum Aktif dan panduan Android 13+ tanpa overflow (Light)',
    (tester) async {
      var requested = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'isPermissionGranted') return false;
            if (call.method == 'isPostNotificationGranted') return requested;
            if (call.method == 'requestPostNotificationPermission') {
              requested = true;
              return true;
            }
            return true;
          });

      final db = _openInMemoryTestDb();
      try {
        await pumpCaptureScreen(tester, db: db, theme: AppTheme.light());
        expect(find.text('Belum Aktif'), findsOneWidget);
        expect(
          find.byKey(const Key('post_notif_permission_banner')),
          findsOneWidget,
        );
        expect(find.text('Aktifkan notifikasi Artha'), findsOneWidget);
        expect(find.text('Izinkan'), findsOneWidget);
        expect(
          find.byKey(const Key('restricted_settings_guide_card')),
          findsOneWidget,
        );
        expect(find.text('Buka Info Aplikasi'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const Key('post_notif_allow_button')));
        await tester.pumpAndSettle();
        expect(requested, isTrue);
        expect(
          find.byKey(const Key('post_notif_permission_banner')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'saat izin aktif: panduan tersembunyi, switch memanggil setEnabledPackages, dan Uji Teks akurat tanpa overflow (Dark)',
    (tester) async {
      final savedPackagesCalls = <List<String>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case 'isPermissionGranted':
                return true;
              case 'isPostNotificationGranted':
                return true;
              case 'setEnabledPackages':
                final args = call.arguments as Map?;
                final raw = args?['packages'] as List<Object?>? ?? const [];
                savedPackagesCalls.add(raw.cast<String>());
                return true;
              default:
                return null;
            }
          });

      final db = _openInMemoryTestDb();
      try {
        await db.walletDao.createWallet(
          name: 'GoPay Utama',
          type: 'ewallet',
          initialBalance: 150000,
          colorHex: '#1F6E58',
          iconName: 'account_balance_wallet',
        );

        await pumpCaptureScreen(tester, db: db, theme: AppTheme.dark());
        expect(find.text('Aktif'), findsOneWidget);
        expect(
          find.byKey(const Key('post_notif_permission_banner')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('restricted_settings_guide_card')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);

        final listScrollable = find.byType(Scrollable).first;

        // Toggle GoPay / Gojek switch -> calls native setEnabledPackages.
        final gopaySwitch = find.byKey(
          const Key('notif_switch_com.gojek.app'),
        );
        await tester.scrollUntilVisible(
          gopaySwitch,
          200,
          scrollable: listScrollable,
        );
        await tester.pumpAndSettle();
        await tester.tap(gopaySwitch);
        await tester.pumpAndSettle();
        expect(savedPackagesCalls, isNotEmpty);
        expect(savedPackagesCalls.last, contains('com.gojek.app'));

        // Uji teks transaksi valid.
        final sampleField = find.byKey(const Key('notif_sample_input'));
        await tester.scrollUntilVisible(
          sampleField,
          300,
          scrollable: listScrollable,
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          sampleField,
          'Pembayaran QRIS Rp25.000 berhasil. Sisa saldo Rp1.200.000',
        );
        final testButton = find.byKey(const Key('notif_sample_test_button'));
        await tester.scrollUntilVisible(
          testButton,
          200,
          scrollable: listScrollable,
        );
        await tester.pumpAndSettle();
        await tester.tap(testButton);
        await tester.pumpAndSettle();
        expect(find.text('Pengeluaran • Rp 25.000'), findsOneWidget);

        // Uji teks promo diabaikan.
        await tester.enterText(
          sampleField,
          'Promo gajian! Cashback hingga Rp 50.000 pakai QRIS',
        );
        await tester.tap(testButton);
        await tester.pumpAndSettle();
        expect(
          find.text('Diabaikan (Promo/OTP/Tidak terbaca)'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'SettingsScreen menampilkan Deteksi Notifikasi (Beta) di grup Otomatisasi dan versi v1.4.1 • DB v5',
    (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'isPermissionGranted') return false;
            return true;
          });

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
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Otomatisasi'), findsOneWidget);
        expect(find.text('Deteksi Notifikasi (Beta)'), findsOneWidget);
        expect(find.text('Belum diizinkan'), findsOneWidget);
        final versionText = find.text('v1.4.1 • DB v5');
        await tester.scrollUntilVisible(versionText, 200);
        expect(versionText, findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'toggle saring promo dan pemilih aplikasi custom bekerja tanpa overflow pada 360x800 skala 1.6x',
    (tester) async {
      final savedCustomCalls = <List<String>>[];
      var filterPromo = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case 'isPermissionGranted':
              case 'isPostNotificationGranted':
                return true;
              case 'getFilterPromoEnabled':
                return filterPromo;
              case 'setFilterPromoEnabled':
                final args = call.arguments as Map?;
                filterPromo = (args?['enabled'] as bool?) ?? true;
                return true;
              case 'getInstalledLauncherApps':
                return [
                  {'packageName': 'id.co.custombank.app', 'appName': 'Bank Nusantara'},
                  {'packageName': 'id.co.otherwallet', 'appName': 'Dompet Kita'},
                  {'packageName': 'com.gojek.app', 'appName': 'Gojek'},
                ];
              case 'setCustomAllowedPackages':
                final args = call.arguments as Map?;
                savedCustomCalls.add(
                  (args?['packages'] as List<Object?>? ?? const []).cast<String>(),
                );
                return true;
              default:
                return true;
            }
          });

      final db = _openInMemoryTestDb();
      try {
        await pumpCaptureScreen(tester, db: db, theme: AppTheme.light());
        expect(find.text('Saring notifikasi promo'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Toggle promo filter off.
        await tester.tap(find.byKey(const Key('notif_filter_promo_switch')));
        await tester.pumpAndSettle();
        expect(filterPromo, isFalse);

        // Scroll to Custom Apps section and open picker.
        final listScrollable = find.byType(Scrollable).first;
        final addBtn = find.byKey(const Key('notif_add_custom_app_button'));
        await tester.scrollUntilVisible(addBtn, 300, scrollable: listScrollable);
        await tester.pumpAndSettle();
        await tester.tap(addBtn);
        await tester.pumpAndSettle();

        expect(find.text('Pilih aplikasi'), findsOneWidget);
        expect(find.text('Bank Nusantara'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.enterText(
          find.byKey(const Key('custom_app_search_input')),
          'Nusantara',
        );
        await tester.pumpAndSettle();
        expect(find.text('Dompet Kita'), findsNothing);

        await tester.tap(
          find.byKey(const Key('custom_app_item_id.co.custombank.app')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('custom_app_save_button')));
        await tester.pumpAndSettle();

        expect(savedCustomCalls, isNotEmpty);
        expect(savedCustomCalls.last, contains('id.co.custombank.app'));
        expect(find.text('Bank Nusantara'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Remove custom app.
        await tester.tap(
          find.byKey(const Key('notif_custom_remove_id.co.custombank.app')),
        );
        await tester.pumpAndSettle();
        expect(savedCustomCalls.last, isEmpty);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );
}
