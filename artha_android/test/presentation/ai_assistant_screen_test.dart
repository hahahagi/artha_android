import 'dart:async';

import 'package:artha_android/core/theme/app_theme.dart';
import 'package:artha_android/data/ai/ai_action_proposal.dart';
import 'package:artha_android/data/ai/ai_client_models.dart';
import 'package:artha_android/data/ai/ai_config_models.dart';
import 'package:artha_android/data/ai/ai_provider_client.dart';
import 'package:artha_android/data/ai/ai_secure_storage_service.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/domain/services/ai_action_executor.dart';
import 'package:artha_android/domain/services/ai_agent_orchestrator.dart';
import 'package:artha_android/features/ai/ai_assistant_screen.dart';
import 'package:artha_android/features/ai/ai_settings_screen.dart';
import 'package:artha_android/features/dashboard/dashboard_screen.dart';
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
  AiTurnResponse Function(List<AiMessagePayload> messages)? onSendTurn;

  @override
  Future<AiTurnResponse> sendTurn({
    required AiSettings settings,
    required String apiKey,
    required String systemPrompt,
    required List<AiMessagePayload> messages,
    required List<AiToolDefinition> tools,
  }) async {
    return onSendTurn?.call(messages) ??
        const AiTurnResponse(text: 'Siap, saya bantu.');
  }

  @override
  Future<String> testConnection({
    required AiSettings settings,
    required String apiKey,
  }) async {
    return 'OK';
  }
}

class _CountingActionExecutor extends AiActionExecutor {
  _CountingActionExecutor({
    required super.db,
    required this.onExecute,
  });

  final Future<AiExecutionResult> Function(AiActionProposal proposal) onExecute;
  int executeCount = 0;

  @override
  Future<AiExecutionResult> executeProposal(AiActionProposal proposal) {
    executeCount++;
    return onExecute(proposal);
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

Future<void> _seedByokReady(_InMemorySecureChannelMock secureMock) async {
  secureMock.storedKey = 'sk-test-12345';
  final storage = AiSecureStorageService();
  await storage.saveSettings(
    protocol: AiProtocol.gemini,
    baseUrl: '',
    modelId: 'gemini-2.5-flash',
    privacyConsentAccepted: true,
    newApiKey: 'sk-test-12345',
  );
}

Future<(int walletId, int expenseCatId)> _seedWalletAndCategory(
  AppDatabase db,
) async {
  final walletId = await db.walletDao.createWallet(
    name: 'BCA Utama',
    type: 'bank',
    initialBalance: 500000,
    colorHex: '#1F6E58',
    iconName: 'account_balance',
  );
  final expenseCats = await (db.select(db.categories)
        ..where(
          (c) =>
              c.type.equals('expense') &
              c.isArchived.equals(false) &
              c.isSystem.equals(false),
        ))
      .get();
  return (walletId, expenseCats.first.id);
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
    'BYOK belum siap menampilkan empty state dengan Buka Pengaturan AI dan tombol AI Dashboard terhubung (Light)',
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
              home: const DashboardScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('dashboard_ai_button')));
        await tester.pumpAndSettle();

        expect(find.byType(AiAssistantScreen), findsOneWidget);
        expect(find.text('Hubungkan API key kamu'), findsOneWidget);
        expect(find.text('Buka Pengaturan AI'), findsOneWidget);
        expect(tester.takeException(), isNull);

        final openSettingsBtn = find.byKey(const Key('ai_open_settings_button'));
        await tester.ensureVisible(openSettingsBtn);
        await tester.pumpAndSettle();
        await tester.tap(openSettingsBtn);
        await tester.pumpAndSettle();
        expect(find.byType(AiSettingsScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'kartu proposal pending: double-tap Ya, Simpan hanya mengeksekusi 1 kali dan berubah jadi Tersimpan (Dark)',
    (tester) async {
      configureViewport(tester);
      final db = _openInMemoryTestDb();
      try {
        await _seedByokReady(secureMock);
        final (walletId, categoryId) = await _seedWalletAndCategory(db);

        final completer = Completer<AiExecutionResult>();
        final countingExecutor = _CountingActionExecutor(
          db: db,
          onExecute: (_) => completer.future,
        );

        final orchestrator = AiAgentOrchestrator(
          db: db,
          providerClient: fakeClient,
          storageService: AiSecureStorageService(),
          actionExecutor: countingExecutor,
        );

        fakeClient.onSendTurn = (_) => AiTurnResponse(
          text: 'Siap mencatat pengeluaran makan siang.',
          toolCalls: [
            AiToolCall(
              id: 'call_1',
              name: 'propose_transaction_action',
              arguments: {
                'operation': 'create',
                'type': 'expense',
                'amount': 45000,
                'wallet_id': walletId,
                'category_id': categoryId,
                'note': 'Makan siang',
                'date': '2026-12-29',
              },
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              aiProviderClientProvider.overrideWithValue(fakeClient),
              aiAgentOrchestratorProvider.overrideWithValue(orchestrator),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: const AiAssistantScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('ai_chat_input')),
          'Catat makan siang 45000',
        );
        await tester.tap(find.byKey(const Key('ai_chat_send_button')));
        await tester.pumpAndSettle();

        expect(find.text('Batal'), findsOneWidget);
        expect(find.text('Ya, Simpan'), findsOneWidget);
        expect(find.textContaining('45.000'), findsOneWidget);
        expect(tester.takeException(), isNull);

        final confirmBtn = find.text('Ya, Simpan');
        await tester.ensureVisible(confirmBtn);
        await tester.pumpAndSettle();

        await tester.tap(confirmBtn);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(
          find.byWidgetPredicate(
            (w) => w is FilledButton && w.key.toString().contains('ai_proposal_confirm_'),
          ),
          warnIfMissed: false,
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(countingExecutor.executeCount, 1);

        completer.complete(
          const AiExecutionResult(
            success: true,
            message: 'Transaksi berhasil dicatat.',
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Tersimpan'), findsOneWidget);
        expect(find.text('Ya, Simpan'), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'kartu proposal: Batal menandai Dibatalkan, error DAO menandai failed ramah',
    (tester) async {
      configureViewport(tester);
      final db = _openInMemoryTestDb();
      try {
        await _seedByokReady(secureMock);
        final sessionId = await db.aiDao.createSession(
          title: 'Uji Proposal',
          nowMs: DateTime(2026, 12, 29, 10).millisecondsSinceEpoch,
        );

        const cancelProposal = AiActionProposal(
          toolName: 'propose_transaction_action',
          domain: AiActionDomain.transaction,
          operation: 'delete',
          title: 'Hapus Transaksi',
          isDestructive: true,
          previewFields: [
            AiPreviewField(label: 'Nominal', value: 'Rp 25.000', semanticTone: 'expense'),
          ],
          payload: {'operation': 'delete', 'transaction_id': 99999},
        );
        const failProposal = AiActionProposal(
          toolName: 'propose_wallet_action',
          domain: AiActionDomain.wallet,
          operation: 'archive',
          title: 'Arsipkan Dompet',
          isDestructive: true,
          previewFields: [
            AiPreviewField(label: 'Dompet', value: 'BCA Utama'),
          ],
          payload: {'operation': 'archive', 'wallet_id': 99999},
        );

        final cancelMsgId = await db.aiDao.insertMessage(
          sessionId: sessionId,
          role: 'assistant',
          content: 'Konfirmasi hapus:',
          proposalJson: cancelProposal.toJsonString(),
          proposalStatus: 'pending',
          createdAt: DateTime(2026, 12, 29, 10, 1).millisecondsSinceEpoch,
        );
        final failMsgId = await db.aiDao.insertMessage(
          sessionId: sessionId,
          role: 'assistant',
          content: 'Konfirmasi arsip:',
          proposalJson: failProposal.toJsonString(),
          proposalStatus: 'pending',
          createdAt: DateTime(2026, 12, 29, 10, 2).millisecondsSinceEpoch,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              aiProviderClientProvider.overrideWithValue(fakeClient),
              activeAiSessionIdProvider.overrideWith(
                () => _FixedSessionNotifier(sessionId),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const AiAssistantScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Ya, Hapus'), findsOneWidget);
        expect(find.text('Ya, Arsipkan'), findsOneWidget);

        final cancelBtn = find.byKey(Key('ai_proposal_cancel_$cancelMsgId'));
        await tester.ensureVisible(cancelBtn);
        await tester.tap(cancelBtn);
        await tester.pumpAndSettle();
        expect(find.text('Dibatalkan'), findsOneWidget);

        final failConfirmBtn = find.byKey(Key('ai_proposal_confirm_$failMsgId'));
        await tester.ensureVisible(failConfirmBtn);
        await tester.tap(failConfirmBtn);
        await tester.pumpAndSettle();

        expect(find.text('Ya, Arsipkan'), findsNothing);
        expect(find.textContaining('tidak ditemukan'), findsWidgets);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'Riwayat Sesi dapat beralih dan menghapus sesi, serta SettingsScreen menampilkan v1.4.0 • DB v5',
    (tester) async {
      configureViewport(tester);
      final db = _openInMemoryTestDb();
      try {
        await _seedByokReady(secureMock);
        final s1 = await db.aiDao.createSession(
          title: 'Sesi Pertama',
          nowMs: DateTime(2026, 12, 28, 9).millisecondsSinceEpoch,
        );
        final s2 = await db.aiDao.createSession(
          title: 'Sesi Kedua',
          nowMs: DateTime(2026, 12, 29, 9).millisecondsSinceEpoch,
        );
        await db.aiDao.insertMessage(
          sessionId: s1,
          role: 'assistant',
          content: 'Isi sesi pertama.',
          createdAt: DateTime(2026, 12, 28, 9, 1).millisecondsSinceEpoch,
        );
        await db.aiDao.insertMessage(
          sessionId: s2,
          role: 'assistant',
          content: 'Isi sesi kedua.',
          createdAt: DateTime(2026, 12, 29, 9, 1).millisecondsSinceEpoch,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              aiProviderClientProvider.overrideWithValue(fakeClient),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const AiAssistantScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('ai_history_button')));
        await tester.pumpAndSettle();
        expect(find.text('Sesi Pertama'), findsOneWidget);
        expect(find.text('Sesi Kedua'), findsOneWidget);

        await tester.tap(find.byKey(Key('ai_session_item_$s1')));
        await tester.pumpAndSettle();
        expect(find.text('Isi sesi pertama.'), findsOneWidget);

        await tester.tap(find.byKey(const Key('ai_history_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key('ai_session_delete_$s2')));
        await tester.pumpAndSettle();
        expect(find.text('Sesi Kedua'), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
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

        final versionText = find.text('v1.4.0 • DB v5');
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
}

class _FixedSessionNotifier extends ActiveAiSessionIdNotifier {
  _FixedSessionNotifier(this.initial);

  final int initial;

  @override
  int? build() => initial;
}
