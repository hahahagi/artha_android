import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/artha_error.dart';
import '../../core/widgets/artha_motion.dart';
import '../../core/widgets/artha_toast.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../data/ai/ai_action_proposal.dart';
import '../../data/database/app_database.dart';
import '../../providers/database_providers.dart';
import '../../providers/insight_ai_providers.dart';
import 'ai_action_proposal_card.dart';
import 'ai_settings_screen.dart';

class AiAssistantScreen extends ConsumerStatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  ConsumerState<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends ConsumerState<AiAssistantScreen> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _isSending = false;
  String? _toolProgressLabel;

  static const List<String> _quickPrompts = <String>[
    'Evaluasi bulan ini',
    'Cek kategori paling boros',
    'Catat pengeluaran cepat',
  ];

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<int> _ensureSessionId(String initialMessage) async {
    final activeId = ref.read(activeAiSessionIdProvider);
    if (activeId != null) return activeId;

    final db = ref.read(appDatabaseProvider);
    final trimmed = initialMessage.trim();
    final title = trimmed.length > 32
        ? '${trimmed.substring(0, 32)}...'
        : (trimmed.isEmpty ? 'Sesi Baru' : trimmed);
    final sessionId = await db.aiDao.createSession(
      title: title,
      nowMs: DateTime.now().millisecondsSinceEpoch,
    );
    ref.read(activeAiSessionIdProvider.notifier).setSessionId(sessionId);
    return sessionId;
  }

  Future<void> _handleStartNewSession() async {
    ref.read(activeAiSessionIdProvider.notifier).setSessionId(null);
    _inputController.clear();
  }

  Future<void> _handleSend([String? presetText]) async {
    if (_isSending) return;
    final settings = ref.read(aiSettingsProvider).value;
    if (settings == null || !settings.isReady) {
      showArthaToast(
        context,
        'Atur API key dulu di Pengaturan AI ya.',
        type: ArthaToastType.error,
      );
      return;
    }

    final text = (presetText ?? _inputController.text).trim();
    if (text.isEmpty) return;

    if (presetText == null) {
      _inputController.clear();
    }

    setState(() {
      _isSending = true;
      _toolProgressLabel = 'Lagi memproses...';
    });

    try {
      final sessionId = await _ensureSessionId(text);
      await ref
          .read(aiAgentOrchestratorProvider)
          .sendUserMessage(
            sessionId: sessionId,
            userText: text,
            onToolProgress: (label) {
              if (!mounted) return;
              setState(() => _toolProgressLabel = label);
            },
          );
      _scrollToBottom();
    } on Object catch (error) {
      if (!mounted) return;
      showArthaToast(
        context,
        formatUserError(error),
        type: ArthaToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
          _toolProgressLabel = null;
        });
      }
    }
  }

  Future<void> _handleConfirmProposal(int messageId) async {
    final result = await ref
        .read(aiAgentOrchestratorProvider)
        .confirmProposal(messageId);
    if (!mounted) return;
    showArthaToast(
      context,
      result.message,
      type: result.success ? ArthaToastType.success : ArthaToastType.error,
    );
  }

  Future<void> _handleCancelProposal(int messageId) async {
    await ref.read(aiAgentOrchestratorProvider).cancelProposal(messageId);
    if (!mounted) return;
    showArthaToast(
      context,
      'Oke, aksi dibatalkan.',
      type: ArthaToastType.success,
    );
  }

  void _openSettings() {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(builder: (_) => const AiSettingsScreen()),
    );
  }

  Future<void> _openSessionsSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SessionsHistorySheet(
        onSelectSession: (sessionId) {
          ref.read(activeAiSessionIdProvider.notifier).setSessionId(sessionId);
          Navigator.of(context).pop();
        },
        onDeleteSession: (sessionId) async {
          final db = ref.read(appDatabaseProvider);
          await db.aiDao.deleteSession(sessionId);
          if (ref.read(activeAiSessionIdProvider) == sessionId) {
            ref.read(activeAiSessionIdProvider.notifier).setSessionId(null);
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final settingsAsync = ref.watch(aiSettingsProvider);
    final activeSessionId = ref.watch(activeAiSessionIdProvider);
    final isReady = settingsAsync.value?.isReady ?? false;

    final messagesAsync = activeSessionId != null
        ? ref.watch(aiChatMessagesProvider(activeSessionId))
        : const AsyncData<List<AiChatMessage>>(<AiChatMessage>[]);

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        toolbarHeight: 64,
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.textPrimary,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Asisten AI',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            key: const Key('ai_new_session_button'),
            tooltip: 'Sesi Baru',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: _handleStartNewSession,
            icon: Icon(
              Icons.add_comment_outlined,
              color: tokens.textPrimary,
            ),
          ),
          IconButton(
            key: const Key('ai_history_button'),
            tooltip: 'Riwayat Sesi',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: _openSessionsSheet,
            icon: Icon(
              Icons.history_rounded,
              color: tokens.textPrimary,
            ),
          ),
        ],
      ),
      body: settingsAsync.isLoading && !settingsAsync.hasValue
          ? const Center(child: CircularProgressIndicator())
          : !isReady
          ? SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: _ByokEmptyStateCard(onOpenSettings: _openSettings),
              ),
            )
          : Column(
              children: [
                Expanded(
                  child: messagesAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (err, _) => Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'Gagal memuat obrolan: ${formatUserError(err)}',
                        style: textTheme.bodyMedium?.copyWith(
                          color: tokens.expense,
                        ),
                      ),
                    ),
                    data: (messages) {
                      if (messages.isEmpty && !_isSending) {
                        return _ReadyEmptyState(
                          prompts: _quickPrompts,
                          onSelectPrompt: (prompt) => _handleSend(prompt),
                        );
                      }

                      return ListView.separated(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        itemCount: messages.length + (_isSending ? 1 : 0),
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          if (index >= messages.length) {
                            return Align(
                              alignment: Alignment.centerLeft,
                              child: _ToolProgressPill(
                                label:
                                    _toolProgressLabel ??
                                    'Lagi memproses...',
                              ),
                            );
                          }

                          final message = messages[index];
                          if (message.role == 'user') {
                            return _UserMessageBubble(text: message.content);
                          }
                          return _AssistantMessageBlock(
                            message: message,
                            onConfirm: () => _handleConfirmProposal(message.id),
                            onCancel: () => _handleCancelProposal(message.id),
                          );
                        },
                      );
                    },
                  ),
                ),
                _InputBar(
                  controller: _inputController,
                  isSending: _isSending,
                  onSend: () => _handleSend(),
                ),
              ],
            ),
    );
  }
}

class _ByokEmptyStateCard extends StatelessWidget {
  const _ByokEmptyStateCard({required this.onOpenSettings});

  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: tokens.subtle,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.auto_awesome_outlined,
                color: tokens.textPrimary,
                size: 22,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Hubungkan API key kamu',
            style: textTheme.titleMedium?.copyWith(
              color: tokens.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Fitur ini opsional dan pakai API key kamu sendiri (Google Gemini atau layanan OpenAI-Compatible). Key disimpan terenkripsi di HP dan nggak ikut Backup JSON.',
            style: textTheme.bodyMedium?.copyWith(
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('ai_open_settings_button'),
            onPressed: onOpenSettings,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: tokens.actionPrimary,
              foregroundColor: tokens.actionOnPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            child: const Text('Buka Pengaturan AI'),
          ),
        ],
      ),
    );
  }
}

class _ReadyEmptyState extends StatelessWidget {
  const _ReadyEmptyState({
    required this.prompts,
    required this.onSelectPrompt,
  });

  final List<String> prompts;
  final void Function(String prompt) onSelectPrompt;

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 16),
          Text(
            'Tanya kondisi keuanganmu atau minta catat transaksi, nanti tinggal konfirmasi satu ketuk.',
            style: textTheme.bodyMedium?.copyWith(
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final prompt in prompts)
                ArthaSpringTap(
                  child: ActionChip(
                    label: Text(
                      prompt,
                      style: textTheme.labelMedium?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    backgroundColor: tokens.subtle,
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    onPressed: () => onSelectPrompt(prompt),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _UserMessageBubble extends StatelessWidget {
  const _UserMessageBubble({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.82;

    return ArthaFadeSlide(
      duration: kArthaMotionFast,
      child: Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: tokens.actionPrimary,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
                bottomLeft: Radius.circular(20),
                bottomRight: Radius.circular(6),
              ),
            ),
            child: Text(
              text,
              style: textTheme.bodyMedium?.copyWith(
                color: tokens.actionOnPrimary,
                fontFeatures: amountFontFeatures,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AssistantMessageBlock extends StatelessWidget {
  const _AssistantMessageBlock({
    required this.message,
    required this.onConfirm,
    required this.onCancel,
  });

  final AiChatMessage message;
  final Future<void> Function() onConfirm;
  final Future<void> Function() onCancel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.88;

    AiActionProposal? proposal;
    if (message.proposalJson != null) {
      try {
        proposal = AiActionProposal.fromJsonString(message.proposalJson!);
      } on FormatException {
        proposal = null;
      }
    }

    return ArthaFadeSlide(
      duration: kArthaMotionFast,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.content.trim().isNotEmpty)
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.card,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(20),
                      topRight: Radius.circular(20),
                      bottomLeft: Radius.circular(6),
                      bottomRight: Radius.circular(20),
                    ),
                    border: Border.all(color: tokens.borderSubtle),
                  ),
                  child: Text(
                    message.content,
                    style: textTheme.bodyMedium?.copyWith(
                      color: tokens.textPrimary,
                      fontFeatures: amountFontFeatures,
                    ),
                  ),
                ),
              ),
            if (proposal != null) ...[
              if (message.content.trim().isNotEmpty) const SizedBox(height: 8),
              ArthaFadeSlide(
                duration: kArthaMotionBase,
                delay: const Duration(milliseconds: 40),
                child: AiActionProposalCard(
                  messageId: message.id,
                  proposal: proposal,
                  status: message.proposalStatus ?? 'pending',
                  executionResult: message.executionResult,
                  onConfirm: onConfirm,
                  onCancel: onCancel,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ToolProgressPill extends StatelessWidget {
  const _ToolProgressPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: tokens.subtle,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(
                color: tokens.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.isSending,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool isSending;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;

    return Container(
      decoration: BoxDecoration(
        color: tokens.canvas,
        border: Border(top: BorderSide(color: tokens.borderSubtle)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('ai_chat_input'),
                  controller: controller,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => onSend(),
                  decoration: InputDecoration(
                    hintText: 'Tanya sesuatu atau minta catat...',
                    filled: true,
                    fillColor: tokens.input,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                  key: const Key('ai_chat_send_button'),
                  tooltip: 'Kirim',
                  onPressed: isSending ? null : onSend,
                  style: IconButton.styleFrom(
                    backgroundColor: tokens.actionPrimary,
                    foregroundColor: tokens.actionOnPrimary,
                    disabledBackgroundColor: tokens.subtle,
                    disabledForegroundColor: tokens.textSecondary,
                    shape: const CircleBorder(),
                  ),
                  icon: const Icon(Icons.arrow_upward_rounded, size: 22),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SessionsHistorySheet extends ConsumerWidget {
  const _SessionsHistorySheet({
    required this.onSelectSession,
    required this.onDeleteSession,
  });

  final void Function(int sessionId) onSelectSession;
  final Future<void> Function(int sessionId) onDeleteSession;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final sessionsAsync = ref.watch(aiChatSessionsProvider);
    final activeId = ref.watch(activeAiSessionIdProvider);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.72,
      ),
      decoration: BoxDecoration(
        color: tokens.canvas,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.borderSubtle,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Text(
                'Riwayat Sesi',
                style: textTheme.titleMedium?.copyWith(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Flexible(
              child: sessionsAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (err, _) => Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    'Gagal memuat riwayat: ${formatUserError(err)}',
                    style: textTheme.bodyMedium?.copyWith(
                      color: tokens.expense,
                    ),
                  ),
                ),
                data: (sessions) {
                  if (sessions.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                      child: Text(
                        'Belum ada obrolan tersimpan.',
                        style: textTheme.bodyMedium?.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                    );
                  }

                  return ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: sessions.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final session = sessions[index];
                      final isActive = session.id == activeId;
                      final updatedDate = formatIndonesianShortDate(
                        DateTime.fromMillisecondsSinceEpoch(session.updatedAt),
                      );
                      return Material(
                        color: isActive ? tokens.subtle : tokens.card,
                        borderRadius: BorderRadius.circular(18),
                        child: InkWell(
                          key: Key('ai_session_item_${session.id}'),
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => onSelectSession(session.id),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: isActive
                                    ? tokens.borderStrong
                                    : tokens.borderSubtle,
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        session.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.bodyMedium?.copyWith(
                                          color: tokens.textPrimary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        updatedDate,
                                        style: textTheme.labelSmall?.copyWith(
                                          color: tokens.textSecondary,
                                          fontFeatures: amountFontFeatures,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  key: Key('ai_session_delete_${session.id}'),
                                  tooltip: 'Hapus sesi',
                                  constraints: const BoxConstraints(
                                    minWidth: 48,
                                    minHeight: 48,
                                  ),
                                  onPressed: () => onDeleteSession(session.id),
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    color: tokens.textSecondary,
                                    size: 20,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
