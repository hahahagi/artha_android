import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/ai/ai_client_models.dart';
import 'package:artha_android/data/ai/ai_config_models.dart';
import 'package:artha_android/data/ai/ai_provider_client.dart';
import 'package:artha_android/data/ai/ai_secure_storage_service.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/data/database/daos/transaction_dao.dart';
import 'package:artha_android/domain/services/ai_action_executor.dart';
import 'package:artha_android/domain/services/ai_agent_orchestrator.dart';
import 'package:artha_android/domain/services/ai_read_tool_executor.dart';
import 'package:artha_android/domain/services/financial_insight_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _CapturedTurn {
  const _CapturedTurn({
    required this.systemPrompt,
    required this.messages,
    required this.tools,
  });

  final String systemPrompt;
  final List<AiMessagePayload> messages;
  final List<AiToolDefinition> tools;
}

class _FakeAiProviderClient implements AiProviderClient {
  _FakeAiProviderClient(this._responses);

  final List<AiTurnResponse> _responses;
  final List<_CapturedTurn> capturedTurns = <_CapturedTurn>[];
  var _index = 0;

  @override
  Future<AiTurnResponse> sendTurn({
    required AiSettings settings,
    required String apiKey,
    required String systemPrompt,
    required List<AiMessagePayload> messages,
    required List<AiToolDefinition> tools,
  }) async {
    capturedTurns.add(
      _CapturedTurn(
        systemPrompt: systemPrompt,
        messages: List<AiMessagePayload>.from(messages),
        tools: List<AiToolDefinition>.from(tools),
      ),
    );
    if (_index >= _responses.length) {
      return const AiTurnResponse(text: 'Selesai.');
    }
    return _responses[_index++];
  }

  @override
  Future<String> testConnection({
    required AiSettings settings,
    required String apiKey,
  }) async {
    return 'OK';
  }
}

class _FakeSecureStorageService extends AiSecureStorageService {
  _FakeSecureStorageService({
    required this.settings,
    this.apiKey,
  });

  final AiSettings settings;
  final String? apiKey;

  @override
  Future<AiSettings> loadSettings() async => settings;

  @override
  Future<String?> readApiKey() async => apiKey;
}

void main() {
  late AppDatabase db;
  late FinancialInsightService insightService;
  late int walletId;
  late int expenseCatId;
  late int sessionId;

  const readySettings = AiSettings(
    protocol: AiProtocol.gemini,
    baseUrl: '',
    modelId: 'gemini-2.5-flash',
    privacyConsentAccepted: true,
    hasApiKey: true,
  );

  const notReadySettings = AiSettings(
    protocol: AiProtocol.gemini,
    baseUrl: '',
    modelId: 'gemini-2.5-flash',
    privacyConsentAccepted: false,
    hasApiKey: false,
  );

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    insightService = FinancialInsightService(db);

    final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
    walletId = wallets.isNotEmpty
        ? wallets.first.wallet.id
        : await db.walletDao.createWallet(
            name: 'Dompet Utama',
            type: 'cash',
            initialBalance: 0,
            colorHex: '#355E3B',
            iconName: 'wallet',
          );
    final categories = await db.categoryDao.watchActiveCategories().first;
    expenseCatId =
        categories.firstWhere((c) => c.type == 'expense' && !c.isSystem).id;
    sessionId = await db.aiDao.createSession(
      title: 'Tes Sesi',
      nowMs: DateTime(2026, 12, 20).millisecondsSinceEpoch,
    );
  });

  tearDown(() async {
    await db.close();
  });

  AiAgentOrchestrator buildOrchestrator({
    required _FakeAiProviderClient client,
    AiSettings settings = readySettings,
    String? apiKey = 'fake-secret-key',
  }) {
    return AiAgentOrchestrator(
      db: db,
      providerClient: client,
      storageService: _FakeSecureStorageService(
        settings: settings,
        apiKey: apiKey,
      ),
      insightService: insightService,
      readExecutor: AiReadToolExecutor(db: db, insightService: insightService),
      actionExecutor: AiActionExecutor(
        db: db,
        insightService: insightService,
        providerLabel: settings.providerLabel,
        nowProvider: () => DateTime(2026, 12, 20, 12),
      ),
      nowProvider: () => DateTime(2026, 12, 20, 12),
    );
  }

  test('loop runs read tool automatically then saves pending write proposal without mutating transactions',
      () async {
    final client = _FakeAiProviderClient(<AiTurnResponse>[
      const AiTurnResponse(
        toolCalls: <AiToolCall>[
          AiToolCall(
            id: 'r1',
            name: 'list_wallets_and_categories',
            arguments: <String, dynamic>{},
          ),
        ],
      ),
      AiTurnResponse(
        text: 'Saya siapkan pencatatan makan siang untuk Anda konfirmasi.',
        toolCalls: <AiToolCall>[
          AiToolCall(
            id: 'w1',
            name: 'propose_transaction_action',
            arguments: <String, dynamic>{
              'operation': 'create',
              'type': 'expense',
              'amount': 35000,
              'wallet_id': walletId,
              'category_id': expenseCatId,
              'date': '2026-12-20',
              'note': 'Makan siang',
            },
          ),
        ],
      ),
    ]);
    final orchestrator = buildOrchestrator(client: client);
    final progressLabels = <String>[];

    await orchestrator.sendUserMessage(
      sessionId: sessionId,
      userText: 'Catat makan siang 35 ribu',
      onToolProgress: progressLabels.add,
    );

    expect(progressLabels, isNotEmpty);
    expect(client.capturedTurns.length, 2);

    final messages = await db.aiDao.watchMessages(sessionId).first;
    expect(messages.length, 2);
    expect(messages[0].role, 'user');
    expect(messages[1].role, 'assistant');
    expect(messages[1].proposalJson, isNotNull);
    expect(messages[1].proposalStatus, 'pending');

    final txs = await db.transactionDao
        .watchTransactions(const TransactionFilter())
        .first;
    expect(txs, isEmpty);
  });

  test('confirmProposal executes once with anti double-execution guard and cancelProposal does not mutate DB',
      () async {
    final client = _FakeAiProviderClient(<AiTurnResponse>[
      AiTurnResponse(
        toolCalls: <AiToolCall>[
          AiToolCall(
            id: 'w1',
            name: 'propose_transaction_action',
            arguments: <String, dynamic>{
              'operation': 'create',
              'type': 'expense',
              'amount': 20000,
              'wallet_id': walletId,
              'category_id': expenseCatId,
              'date': '2026-12-20',
              'note': 'Parkir',
            },
          ),
        ],
      ),
      AiTurnResponse(
        toolCalls: <AiToolCall>[
          AiToolCall(
            id: 'w2',
            name: 'propose_transaction_action',
            arguments: <String, dynamic>{
              'operation': 'create',
              'type': 'expense',
              'amount': 50000,
              'wallet_id': walletId,
              'category_id': expenseCatId,
              'date': '2026-12-20',
              'note': 'Batal jajan',
            },
          ),
        ],
      ),
    ]);
    final orchestrator = buildOrchestrator(client: client);

    await orchestrator.sendUserMessage(
      sessionId: sessionId,
      userText: 'Catat parkir 20 ribu',
    );
    var messages = await db.aiDao.watchMessages(sessionId).first;
    final firstProposalMsgId = messages.last.id;

    final firstExec = await orchestrator.confirmProposal(firstProposalMsgId);
    expect(firstExec.success, isTrue);

    final secondExec = await orchestrator.confirmProposal(firstProposalMsgId);
    expect(secondExec.success, isFalse);

    final updatedFirst = await db.aiDao.getMessageById(firstProposalMsgId);
    expect(updatedFirst!.proposalStatus, 'executed');

    final txsAfterConfirm = await db.transactionDao
        .watchTransactions(const TransactionFilter())
        .first;
    expect(txsAfterConfirm.length, 1);

    // Cancel flow
    await orchestrator.sendUserMessage(
      sessionId: sessionId,
      userText: 'Catat jajan 50 ribu',
    );
    messages = await db.aiDao.watchMessages(sessionId).first;
    final cancelMsgId = messages.last.id;

    await orchestrator.cancelProposal(cancelMsgId);
    final updatedCancelled = await db.aiDao.getMessageById(cancelMsgId);
    expect(updatedCancelled!.proposalStatus, 'cancelled');

    final txsAfterCancel = await db.transactionDao
        .watchTransactions(const TransactionFilter())
        .first;
    expect(txsAfterCancel.length, 1);
  });

  test('loop stops after max 5 consecutive read tool calls with friendly message',
      () async {
    final repeatedReads = List<AiTurnResponse>.generate(
      6,
      (i) => AiTurnResponse(
        toolCalls: <AiToolCall>[
          AiToolCall(
            id: 'loop_$i',
            name: 'list_wallets_and_categories',
            arguments: const <String, dynamic>{},
          ),
        ],
      ),
    );
    final client = _FakeAiProviderClient(repeatedReads);
    final orchestrator = buildOrchestrator(client: client);

    await orchestrator.sendUserMessage(
      sessionId: sessionId,
      userText: 'Analisis semuanya terus menerus',
    );

    expect(client.capturedTurns.length, 5);
    final messages = await db.aiDao.watchMessages(sessionId).first;
    expect(messages.last.role, 'assistant');
    expect(messages.last.proposalJson, isNull);
    expect(messages.last.content.toLowerCase(), contains('perjelas'));
  });

  test('invalid write proposal arguments are sent back to model for recovery without crashing',
      () async {
    final client = _FakeAiProviderClient(<AiTurnResponse>[
      AiTurnResponse(
        toolCalls: <AiToolCall>[
          AiToolCall(
            id: 'bad_w',
            name: 'propose_transaction_action',
            arguments: <String, dynamic>{
              'operation': 'create',
              'type': 'expense',
              'amount': 25000,
              'wallet_id': 999999,
              'category_id': expenseCatId,
              'date': '2026-12-20',
            },
          ),
        ],
      ),
      const AiTurnResponse(
        text: 'Maaf, ID dompet yang dimaksud tidak ditemukan. Boleh pilih dompet lain?',
      ),
    ]);
    final orchestrator = buildOrchestrator(client: client);

    await orchestrator.sendUserMessage(
      sessionId: sessionId,
      userText: 'Catat ke dompet fiktif',
    );

    expect(client.capturedTurns.length, 2);
    final secondTurnToolMsg = client.capturedTurns[1].messages
        .firstWhere((m) => m.role == 'tool');
    expect(secondTurnToolMsg.toolResponse?['error'], isNotNull);

    final messages = await db.aiDao.watchMessages(sessionId).first;
    expect(messages.last.role, 'assistant');
    expect(messages.last.proposalJson, isNull);
    expect(messages.last.content, contains('tidak ditemukan'));
  });

  test('generateAndSaveMonthlyInsight sends only aggregates and stores insight with fingerprint',
      () async {
    await db.transactionDao.recordSingleTransaction(
      type: 'expense',
      amount: 175000,
      walletId: walletId,
      categoryId: expenseCatId,
      transactionDate: DateTime(2026, 12, 11).millisecondsSinceEpoch,
      note: 'RAHASIA-TRANSAKSI-PRIBADI',
    );
    final expectedInsight =
        await insightService.computeMonthlyInsight(const MonthPeriod(2026, 12));

    final client = _FakeAiProviderClient(const <AiTurnResponse>[
      AiTurnResponse(
        text: 'Arus kas Desember cukup stabil. Pertahankan batas belanja.',
      ),
    ]);
    final orchestrator = buildOrchestrator(client: client);

    final saved = await orchestrator
        .generateAndSaveMonthlyInsight(const MonthPeriod(2026, 12));

    expect(client.capturedTurns.length, 1);
    expect(client.capturedTurns.first.tools, isEmpty);
    final promptText = client.capturedTurns.first.messages
        .map((m) => m.text ?? '')
        .join(' ');
    expect(promptText, isNot(contains('RAHASIA-TRANSAKSI-PRIBADI')));
    expect(promptText, contains('175000'));

    expect(saved.periodMonth, '2026-12');
    expect(
      saved.summaryText,
      'Arus kas Desember cukup stabil. Pertahankan batas belanja.',
    );
    expect(saved.dataFingerprint, expectedInsight.dataFingerprint);
    expect(saved.providerLabel, readySettings.providerLabel);
  });

  test('throws friendly error without calling provider when BYOK settings are not ready',
      () async {
    final client = _FakeAiProviderClient(const <AiTurnResponse>[]);
    final orchestrator = buildOrchestrator(
      client: client,
      settings: notReadySettings,
      apiKey: null,
    );

    await expectLater(
      () => orchestrator.sendUserMessage(
        sessionId: sessionId,
        userText: 'Halo AI',
      ),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      () => orchestrator.generateAndSaveMonthlyInsight(
        const MonthPeriod(2026, 12),
      ),
      throwsA(isA<StateError>()),
    );
    expect(client.capturedTurns, isEmpty);
  });
}
