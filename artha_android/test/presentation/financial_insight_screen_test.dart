import 'package:artha_android/core/theme/app_theme.dart';
import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/ai/ai_client_models.dart';
import 'package:artha_android/data/ai/ai_config_models.dart';
import 'package:artha_android/data/ai/ai_provider_client.dart';
import 'package:artha_android/data/ai/ai_secure_storage_service.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/features/dashboard/dashboard_screen.dart';
import 'package:artha_android/features/insights/financial_insight_screen.dart';
import 'package:artha_android/providers/dashboard_providers.dart';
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
  int sendTurnCalls = 0;
  String replyText =
      'Arus kas bulan ini sehat. Pengeluaran terbesar berada di kategori Makan dan masih dalam batas aman.';

  @override
  Future<AiTurnResponse> sendTurn({
    required AiSettings settings,
    required String apiKey,
    required String systemPrompt,
    required List<AiMessagePayload> messages,
    required List<AiToolDefinition> tools,
  }) async {
    sendTurnCalls++;
    return AiTurnResponse(text: replyText);
  }

  @override
  Future<String> testConnection({
    required AiSettings settings,
    required String apiKey,
  }) async {
    return 'OK';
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

Future<void> _seedCashflowData(
  AppDatabase db, {
  required MonthPeriod period,
  required int income,
  required int expense,
}) async {
  final walletId = await db.walletDao.createWallet(
    name: 'BCA Utama',
    type: 'bank',
    initialBalance: 0,
    colorHex: '#1F6E58',
    iconName: 'account_balance',
  );
  final incomeCats = await (db.select(db.categories)
        ..where(
          (c) =>
              c.type.equals('income') &
              c.isArchived.equals(false) &
              c.isSystem.equals(false),
        ))
      .get();
  final expenseCats = await (db.select(db.categories)
        ..where(
          (c) =>
              c.type.equals('expense') &
              c.isArchived.equals(false) &
              c.isSystem.equals(false),
        ))
      .get();
  final day = DateTime(period.year, period.month, 5, 10);

  if (income > 0) {
    await db.transactionDao.recordSingleTransaction(
      type: 'income',
      amount: income,
      walletId: walletId,
      categoryId: incomeCats.first.id,
      note: 'Gaji',
      transactionDate: day.millisecondsSinceEpoch,
    );
  }
  if (expense > 0) {
    await db.transactionDao.recordSingleTransaction(
      type: 'expense',
      amount: expense,
      walletId: walletId,
      categoryId: expenseCats.first.id,
      note: 'Makan siang besar',
      transactionDate: day.add(const Duration(hours: 2)).millisecondsSinceEpoch,
    );
  }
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
    'Dashboard menampilkan tombol AI dan strip Insight Bulan Ini, serta mengetuk strip membuka FinancialInsightScreen tanpa overflow (Light)',
    (tester) async {
      configureViewport(tester);
      final db = _openInMemoryTestDb();
      final period = MonthPeriod(2026, 12);
      try {
        await _seedCashflowData(
          db,
          period: period,
          income: 5000000,
          expense: 3500000,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              aiProviderClientProvider.overrideWithValue(fakeClient),
              selectedMonthProvider.overrideWith(
                () => _FixedMonthNotifier(period),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const DashboardScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byTooltip('Asisten AI'), findsOneWidget);
        final strip = find.byKey(const Key('dashboard_insight_strip'));
        expect(strip, findsOneWidget);
        expect(find.text('Hemat'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(strip);
        await tester.pumpAndSettle();
        await tester.tap(strip);
        await tester.pumpAndSettle();

        expect(find.byType(FinancialInsightScreen), findsOneWidget);
        expect(find.text('Hemat'), findsOneWidget);
        expect(find.textContaining('30'), findsWidgets);
        expect(find.text('Atur API Key (BYOK)'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'status Boros memakai teks gelap onAccent di atas Coral pada mode gelap tanpa overflow (Dark)',
    (tester) async {
      configureViewport(tester);
      final db = _openInMemoryTestDb();
      final period = MonthPeriod(2026, 12);
      try {
        await _seedCashflowData(
          db,
          period: period,
          income: 2000000,
          expense: 3000000,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              aiProviderClientProvider.overrideWithValue(fakeClient),
              selectedMonthProvider.overrideWith(
                () => _FixedMonthNotifier(period),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: const FinancialInsightScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final statusText = tester.widget<Text>(find.text('Boros'));
        expect(statusText.style?.color, AppTheme.dark().extension<ArthaColors>()!.onAccent);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'saat BYOK aktif: Buat Analisis AI menyimpan narasi dan menampilkan banner stale bila data berubah',
    (tester) async {
      configureViewport(tester);
      final db = _openInMemoryTestDb();
      final period = MonthPeriod(2026, 12);
      try {
        await _seedCashflowData(
          db,
          period: period,
          income: 5000000,
          expense: 2500000,
        );
        secureMock.storedKey = 'sk-valid-key';
        final storage = AiSecureStorageService();
        await storage.saveSettings(
          protocol: AiProtocol.gemini,
          baseUrl: '',
          modelId: 'gemini-2.5-flash',
          privacyConsentAccepted: true,
          newApiKey: 'sk-valid-key',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              aiProviderClientProvider.overrideWithValue(fakeClient),
              selectedMonthProvider.overrideWith(
                () => _FixedMonthNotifier(period),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const FinancialInsightScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final generateBtn = find.byKey(const Key('insight_generate_ai_button'));
        await tester.scrollUntilVisible(generateBtn, 250);
        await tester.pumpAndSettle();
        await tester.tap(generateBtn);
        await tester.pumpAndSettle();

        expect(fakeClient.sendTurnCalls, 1);
        expect(find.textContaining('Arus kas bulan ini sehat.'), findsOneWidget);
        expect(
          find.text('Ada transaksi baru sejak ringkasan ini dibuat'),
          findsNothing,
        );

        // Simulasikan fingerprint lama / berbeda di database.
        await db.aiDao.upsertMonthlyInsight(
          periodMonth: period.toKey(),
          summaryText: 'Ringkasan lama sebelum ada transaksi baru.',
          dataFingerprint: 'stale-fingerprint-000',
          providerLabel: 'Google Gemini',
          generatedAt: DateTime(2026, 12, 10, 9).millisecondsSinceEpoch,
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Ada transaksi baru sejak ringkasan ini dibuat'),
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
}

class _FixedMonthNotifier extends SelectedMonthNotifier {
  final MonthPeriod initial;
  _FixedMonthNotifier(this.initial);

  @override
  MonthPeriod build() => initial;
}
