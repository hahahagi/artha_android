import 'package:artha_android/core/utils/artha_error.dart';
import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/ai/ai_action_proposal.dart';
import 'package:artha_android/data/ai/ai_client_models.dart';
import 'package:artha_android/data/ai/ai_config_models.dart';
import 'package:artha_android/data/ai/ai_provider_client.dart';
import 'package:artha_android/data/ai/ai_secure_storage_service.dart';
import 'package:artha_android/data/ai/ai_tool_definitions.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/domain/services/ai_action_executor.dart';
import 'package:artha_android/domain/services/ai_read_tool_executor.dart';
import 'package:artha_android/domain/services/financial_insight_service.dart';

class AiAgentOrchestrator {
  AiAgentOrchestrator({
    required AppDatabase db,
    required AiProviderClient providerClient,
    required AiSecureStorageService storageService,
    FinancialInsightService? insightService,
    AiReadToolExecutor? readExecutor,
    AiActionExecutor? actionExecutor,
    DateTime Function()? nowProvider,
  })  : _db = db,
        _providerClient = providerClient,
        _storageService = storageService,
        _insightService = insightService ?? FinancialInsightService(db),
        _readExecutor = readExecutor ??
            AiReadToolExecutor(
              db: db,
              insightService: insightService ?? FinancialInsightService(db),
            ),
        _customActionExecutor = actionExecutor,
        _nowProvider = nowProvider ?? DateTime.now;

  static const int maxReadSteps = 5;
  static const int _maxHistoryMessages = 16;

  final AppDatabase _db;
  final AiProviderClient _providerClient;
  final AiSecureStorageService _storageService;
  final FinancialInsightService _insightService;
  final AiReadToolExecutor _readExecutor;
  final AiActionExecutor? _customActionExecutor;
  final DateTime Function() _nowProvider;
  final Set<int> _confirmingMessageIds = <int>{};

  Future<void> sendUserMessage({
    required int sessionId,
    required String userText,
    void Function(String statusLabel)? onToolProgress,
  }) async {
    final trimmed = userText.trim();
    if (trimmed.isEmpty) {
      throw ArthaValidationException('Pesan masih kosong.');
    }

    final (settings, apiKey) = await _requireReadyCredentials();
    final nowMs = _nowProvider().millisecondsSinceEpoch;

    final priorMessages = await _db.aiDao.getMessages(sessionId);
    final conversation = <AiMessagePayload>[
      ..._buildHistoryPayload(priorMessages),
      AiMessagePayload(role: 'user', text: trimmed),
    ];

    await _db.aiDao.insertMessage(
      sessionId: sessionId,
      role: 'user',
      content: trimmed,
      createdAt: nowMs,
    );

    final systemPrompt = _buildSystemPrompt(_nowProvider());
    final actionExecutor = _resolveActionExecutor(settings);

    for (var step = 0; step < maxReadSteps; step++) {
      final response = await _providerClient.sendTurn(
        settings: settings,
        apiKey: apiKey,
        systemPrompt: systemPrompt,
        messages: conversation,
        tools: arthaAiTools,
      );

      if (response.toolCalls.isEmpty) {
        final replyText = (response.text ?? '').trim();
        await _db.aiDao.insertMessage(
          sessionId: sessionId,
          role: 'assistant',
          content: replyText.isEmpty
              ? 'Nggak ada balasan teks dari asisten AI.'
              : replyText,
          createdAt: _nowProvider().millisecondsSinceEpoch,
        );
        return;
      }

      final toolResponses = <AiMessagePayload>[];
      AiActionProposal? validProposal;
      String? proposalSummaryText;

      for (final call in response.toolCalls) {
        if (isReadTool(call.name)) {
          onToolProgress?.call(_readToolProgressLabel(call.name));
          final result = await _readExecutor.execute(call);
          toolResponses.add(
            AiMessagePayload(
              role: 'tool',
              toolCallId: call.id,
              toolName: call.name,
              toolResponse: result,
            ),
          );
          continue;
        }

        if (isWriteTool(call.name)) {
          onToolProgress?.call('Lagi nyiapin pratinjau aksi...');
          final validation = await actionExecutor.validateAndBuildProposal(call);
          if (validation.isValid) {
            validProposal = validation.proposal;
            proposalSummaryText = (response.text ?? '').trim();
            break;
          }
          toolResponses.add(
            AiMessagePayload(
              role: 'tool',
              toolCallId: call.id,
              toolName: call.name,
              toolResponse: <String, dynamic>{
                'error': validation.validationError ?? 'Argumen aksi nggak valid.',
              },
            ),
          );
          continue;
        }

        toolResponses.add(
          AiMessagePayload(
            role: 'tool',
            toolCallId: call.id,
            toolName: call.name,
            toolResponse: <String, dynamic>{
              'error': 'Tool "${call.name}" nggak dikenali.',
            },
          ),
        );
      }

      if (validProposal != null) {
        final content =
            (proposalSummaryText != null && proposalSummaryText.isNotEmpty)
                ? proposalSummaryText
                : 'Cek dulu pratinjau ini sebelum dijalankan:';
        await _db.aiDao.insertMessage(
          sessionId: sessionId,
          role: 'assistant',
          content: content,
          proposalJson: validProposal.toJsonString(),
          proposalStatus: 'pending',
          createdAt: _nowProvider().millisecondsSinceEpoch,
        );
        return;
      }

      conversation.add(
        AiMessagePayload(
          role: 'assistant',
          text: response.text,
          toolCalls: response.toolCalls,
        ),
      );
      conversation.addAll(toolResponses);
    }

    await _db.aiDao.insertMessage(
      sessionId: sessionId,
      role: 'assistant',
      content:
          'Langkah cek data kepanjangan. Coba perjelas pertanyaanmu biar aku bisa bantu lebih cepat.',
      createdAt: _nowProvider().millisecondsSinceEpoch,
    );
  }

  Future<AiExecutionResult> confirmProposal(int messageId) async {
    if (_confirmingMessageIds.contains(messageId)) {
      return const AiExecutionResult(
        success: false,
        message: 'Aksi ini lagi diproses.',
      );
    }

    _confirmingMessageIds.add(messageId);
    try {
      final message = await _db.aiDao.getMessageById(messageId);
      if (message == null || message.proposalJson == null) {
        return const AiExecutionResult(
          success: false,
          message: 'Pratinjau aksi nggak ketemu.',
        );
      }
      if (message.proposalStatus != 'pending') {
        return AiExecutionResult(
          success: false,
          message:
              'Pratinjau ini udah diproses dengan status "${message.proposalStatus}".',
        );
      }

      final AiActionProposal proposal;
      try {
        proposal = AiActionProposal.fromJsonString(message.proposalJson!);
      } on Object catch (error) {
        final errMsg = formatUserError(error);
        await _db.aiDao.updateProposalStatus(
          messageId,
          status: 'failed',
          executionResult: errMsg,
        );
        return AiExecutionResult(success: false, message: errMsg);
      }

      final settings = await _storageService.loadSettings();
      final actionExecutor = _resolveActionExecutor(settings);
      final result = await actionExecutor.executeProposal(proposal);

      await _db.aiDao.updateProposalStatus(
        messageId,
        status: result.success ? 'executed' : 'failed',
        executionResult: result.message,
      );
      return result;
    } finally {
      _confirmingMessageIds.remove(messageId);
    }
  }

  Future<void> cancelProposal(int messageId) async {
    final message = await _db.aiDao.getMessageById(messageId);
    if (message == null || message.proposalStatus != 'pending') {
      return;
    }
    await _db.aiDao.updateProposalStatus(
      messageId,
      status: 'cancelled',
      executionResult: 'Dibatalkan.',
    );
  }

  Future<AiMonthlyInsight> generateAndSaveMonthlyInsight(
    MonthPeriod period,
  ) async {
    final (settings, apiKey) = await _requireReadyCredentials();
    final now = _nowProvider();
    final report = await _insightService.computeMonthlyInsight(
      period,
      now: now,
    );

    final aggregateSummary = <String, dynamic>{
      'period_month': period.toKey(),
      'status': report.status.label,
      'total_income': report.totalIncome,
      'total_expense': report.totalExpense,
      'net_cashflow': report.netCashflow,
      'savings_rate_percent': report.savingsRatePercent,
      'previous_period_expense': report.previousPeriodExpense,
      'expense_delta_amount': report.expenseDeltaAmount,
      'expense_delta_percent': report.expenseDeltaPercent,
      'daily_average_expense': report.dailyAverageExpense,
      'over_budget_count': report.overBudgetCount,
      'warning_budget_count': report.warningBudgetCount,
      'safe_budget_count': report.safeBudgetCount,
      'active_payable_remaining': report.activePayableRemaining,
      'active_receivable_remaining': report.activeReceivableRemaining,
      'transaction_count': report.transactionCount,
      'top_categories': report.topCategories
          .map(
            (c) => <String, dynamic>{
              'name': c.categoryName,
              'amount': c.amount,
              'share_percent': c.sharePercent,
            },
          )
          .toList(),
    };

    final response = await _providerClient.sendTurn(
      settings: settings,
      apiKey: apiKey,
      systemPrompt:
          'Kamu teman yang paham keuangan pribadi di aplikasi Artha. Tulis ringkasan bulanan Bahasa Indonesia yang santai tapi rapi dalam 3-5 kalimat, langsung ke inti, pakai sapaan "kamu", dan tetap objektif berdasarkan angka agregat yang diberikan. Selalu tulis nominal pakai spasi seperti "Rp 1.250.000". Jangan mengarang angka baru, jangan pakai emoji, jangan pakai em dash, dan dilarang memakai simbol Markdown mentah seperti **, *, atau # karena teks ditampilkan apa adanya.',
      messages: <AiMessagePayload>[
        AiMessagePayload(
          role: 'user',
          text:
              'Bikin ringkasan keuangan bulan ${period.toKey()} dari data agregat berikut: $aggregateSummary',
        ),
      ],
      tools: const <AiToolDefinition>[],
    );

    final summaryText = (response.text ?? '').trim();
    if (summaryText.isEmpty) {
      throw ArthaValidationException(
        'Asisten AI ngasih ringkasan kosong. Coba lagi ya.',
      );
    }

    await _db.aiDao.upsertMonthlyInsight(
      periodMonth: period.toKey(),
      summaryText: summaryText,
      dataFingerprint: report.dataFingerprint,
      providerLabel: settings.providerLabel,
      generatedAt: now.millisecondsSinceEpoch,
    );

    final saved = await _db.aiDao.getMonthlyInsight(period.toKey());
    if (saved == null) {
      throw StateError('Gagal menyimpan ringkasan analisis AI ke database.');
    }
    return saved;
  }

  Future<(AiSettings, String)> _requireReadyCredentials() async {
    final settings = await _storageService.loadSettings();
    if (!settings.isReady) {
      throw ArthaValidationException(
        'Pengaturan AI belum lengkap. Isi API key dan centang izin kirim data dulu ya.',
      );
    }
    final apiKey = await _storageService.readApiKey();
    if (apiKey == null || apiKey.trim().isEmpty) {
      throw ArthaValidationException(
        'API key nggak ketemu di penyimpanan aman. Coba simpan ulang di Pengaturan AI.',
      );
    }
    return (settings, apiKey.trim());
  }

  AiActionExecutor _resolveActionExecutor(AiSettings settings) {
    return _customActionExecutor ??
        AiActionExecutor(
          db: _db,
          insightService: _insightService,
          providerLabel: settings.providerLabel,
          nowProvider: _nowProvider,
        );
  }

  List<AiMessagePayload> _buildHistoryPayload(List<AiChatMessage> messages) {
    final recent = messages.length > _maxHistoryMessages
        ? messages.sublist(messages.length - _maxHistoryMessages)
        : messages;
    return recent
        .map(
          (m) => AiMessagePayload(
            role: m.role,
            text: m.proposalStatus == null
                ? m.content
                : '${m.content} [Status aksi: ${m.proposalStatus}]',
          ),
        )
        .toList();
  }

  String _buildSystemPrompt(DateTime now) {
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return 'Kamu adalah asisten keuangan pribadi di aplikasi Artha yang gaya bicaranya seperti teman yang paham keuangan: Bahasa Indonesia kasual tapi rapi, ringkas, dan langsung ke inti. '
        'Hari ini tanggal $y-$m-$d. '
        'Selalu pakai sapaan "kamu", jangan pakai "Anda", dan hindari basa-basi formal atau gaya robot. '
        'Selalu format nominal Rupiah pakai spasi seperti "Rp 1.250.000". '
        'Jangan pakai emoji, jangan pakai em dash, dan dilarang memakai simbol Markdown mentah seperti **, *, atau # karena chat dirender sebagai teks biasa. '
        'Gunakan tool get_financial_insight untuk seluruh angka agregat bulanan. '
        'Selalu panggil list_wallets_and_categories dulu sebelum mengusulkan aksi tulis yang butuh ID dompet atau kategori. '
        'Jangan pernah mengarang nominal atau ID. '
        'Semua perubahan data wajib lewat tool proposal biar dikonfirmasi pengguna dulu.';
  }

  String _readToolProgressLabel(String toolName) {
    return switch (toolName) {
      'get_financial_insight' => 'Lagi cek ringkasan keuangan...',
      'query_transactions' => 'Lagi cek data transaksi...',
      'list_wallets_and_categories' => 'Lagi muat dompet dan kategori...',
      'list_debts' => 'Lagi cek utang dan piutang...',
      'list_recurring_rules' => 'Lagi cek transaksi rutin...',
      _ => 'Lagi cek data keuangan...',
    };
  }
}
