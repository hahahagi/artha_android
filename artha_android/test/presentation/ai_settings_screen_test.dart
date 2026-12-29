import 'dart:async';

import 'package:artha_android/core/theme/app_theme.dart';
import 'package:artha_android/data/ai/ai_client_models.dart';
import 'package:artha_android/data/ai/ai_config_models.dart';
import 'package:artha_android/data/ai/ai_provider_client.dart';
import 'package:artha_android/data/ai/ai_secure_storage_service.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/features/ai/ai_settings_screen.dart';
import 'package:artha_android/features/wallets/settings_screen.dart';
import 'package:artha_android/providers/database_providers.dart';
import 'package:artha_android/providers/insight_ai_providers.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAiProviderClient implements AiProviderClient {
  int testConnectionCalls = 0;
  Completer<String>? pendingTestConnection;
  String testConnectionResult = 'Koneksi berhasil ke model.';

  @override
  Future<AiTurnResponse> sendTurn({
    required AiSettings settings,
    required String apiKey,
    required String systemPrompt,
    required List<AiMessagePayload> messages,
    required List<AiToolDefinition> tools,
  }) async {
    return const AiTurnResponse(text: 'OK');
  }

  @override
  Future<String> testConnection({
    required AiSettings settings,
    required String apiKey,
  }) async {
    testConnectionCalls++;
    final pending = pendingTestConnection;
    if (pending != null) {
      return pending.future;
    }
    return testConnectionResult;
  }
}

class _InMemorySecureChannelMock {
  String? storedKey;

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(AiSecureStorageService.channelName),
          (call) async {
            switch (call.method) {
              case 'writeApiKey':
                final args = call.arguments as Map?;
                storedKey = args?['key'] as String?;
                return true;
              case 'readApiKey':
                return storedKey;
              case 'deleteApiKey':
                storedKey = null;
                return true;
              case 'hasApiKey':
                return storedKey != null && storedKey!.isNotEmpty;
              default:
                return null;
            }
          },
        );
  }

  void dispose() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(AiSecureStorageService.channelName),
          null,
        );
  }
}

AppDatabase _openInMemoryTestDb() {
  return AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
}

void main() {
  late _InMemorySecureChannelMock secureMock;
  late _FakeAiProviderClient fakeClient;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    secureMock = _InMemorySecureChannelMock()..install();
    fakeClient = _FakeAiProviderClient();
  });

  tearDown(() {
    secureMock.dispose();
  });

  void configureViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
  }

  testWidgets(
    'SettingsScreen menampilkan grup Asisten AI (Belum diatur) dan membuka AiSettingsScreen tanpa overflow (Light)',
    (tester) async {
      configureViewport(tester);
      final db = _openInMemoryTestDb();
      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              aiProviderClientProvider.overrideWithValue(fakeClient),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Asisten AI'), findsOneWidget);
        expect(find.text('Pengaturan AI (BYOK)'), findsOneWidget);
        expect(find.text('Belum diatur'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Pengaturan AI (BYOK)'));
        await tester.pumpAndSettle();

        expect(find.byType(AiSettingsScreen), findsOneWidget);
        expect(find.text('Google Gemini'), findsOneWidget);
        expect(find.text('OpenAI-Compatible'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'beralih protokol menampilkan/menyembunyikan Base URL tanpa overflow (Dark)',
    (tester) async {
      configureViewport(tester);
      final db = _openInMemoryTestDb();
      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              aiProviderClientProvider.overrideWithValue(fakeClient),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: const AiSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Default Gemini -> Base URL tersembunyi.
        expect(find.byKey(const Key('ai_base_url_field')), findsNothing);
        expect(tester.takeException(), isNull);

        // Beralih ke OpenAI-Compatible -> Base URL muncul.
        await tester.tap(find.byKey(const Key('ai_protocol_openai')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('ai_base_url_field')), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Kembali ke Gemini -> Base URL tersembunyi lagi.
        await tester.tap(find.byKey(const Key('ai_protocol_gemini')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('ai_base_url_field')), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'simpan pengaturan valid memperbarui status aktif, dan Tes Koneksi menjaga guard anti double-submit',
    (tester) async {
      configureViewport(tester);
      final db = _openInMemoryTestDb();
      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              aiProviderClientProvider.overrideWithValue(fakeClient),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Pengaturan AI (BYOK)'));
        await tester.pumpAndSettle();

        final apiKeyField = find.byKey(const Key('ai_api_key_field'));
        await tester.enterText(apiKeyField, 'sk-test-secret-123456');
        final modelField = find.byKey(const Key('ai_model_id_field'));
        await tester.enterText(modelField, 'gemini-2.5-flash');

        // Centang persetujuan privasi.
        final consentCheckbox = find.byKey(
          const Key('ai_privacy_consent_checkbox'),
        );
        await tester.ensureVisible(consentCheckbox);
        await tester.pumpAndSettle();
        await tester.tap(consentCheckbox);
        await tester.pumpAndSettle();

        // Uji anti double-submit pada Tes Koneksi.
        final completer = Completer<String>();
        fakeClient.pendingTestConnection = completer;

        final testBtn = find.byKey(const Key('ai_test_connection_button'));
        await tester.ensureVisible(testBtn);
        await tester.pumpAndSettle();
        await tester.tap(testBtn);
        await tester.pump();
        // Tap kedua saat masih berlangsung harus diabaikan.
        await tester.tap(testBtn, warnIfMissed: false);
        await tester.pump();

        expect(fakeClient.testConnectionCalls, 1);

        completer.complete('Koneksi berhasil!');
        await tester.pumpAndSettle();
        expect(find.text('Koneksi berhasil!'), findsOneWidget);

        // Simpan pengaturan.
        final saveBtn = find.byKey(const Key('ai_save_settings_button'));
        await tester.ensureVisible(saveBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(find.text('Pengaturan AI berhasil disimpan.'), findsOneWidget);
        expect(secureMock.storedKey, 'sk-test-secret-123456');

        // Tutup toast terlebih dahulu sebelum mengetuk tombol kembali.
        await tester.tap(find.text('Pengaturan AI berhasil disimpan.'));
        await tester.pumpAndSettle();

        // Kembali ke SettingsScreen dan pastikan status aktif tampil.
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('Aktif • gemini-2.5-flash'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );
}
