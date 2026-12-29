import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/ai_chat_messages.dart';
import '../tables/ai_chat_sessions.dart';
import '../tables/ai_monthly_insights.dart';

part 'ai_dao.g.dart';

@DriftAccessor(tables: [AiMonthlyInsights, AiChatSessions, AiChatMessages])
class AiDao extends DatabaseAccessor<AppDatabase> with _$AiDaoMixin {
  AiDao(super.db);

  static const Set<String> _allowedRoles = {'user', 'assistant'};
  static const Set<String> _allowedProposalStatuses = {
    'pending',
    'executed',
    'cancelled',
    'failed',
  };

  Future<void> upsertMonthlyInsight({
    required String periodMonth,
    required String summaryText,
    required String dataFingerprint,
    required String providerLabel,
    required int generatedAt,
  }) async {
    await into(aiMonthlyInsights).insert(
      AiMonthlyInsightsCompanion.insert(
        periodMonth: periodMonth,
        summaryText: summaryText,
        dataFingerprint: dataFingerprint,
        providerLabel: providerLabel,
        generatedAt: generatedAt,
      ),
      onConflict: DoUpdate(
        (_) => AiMonthlyInsightsCompanion(
          summaryText: Value(summaryText),
          dataFingerprint: Value(dataFingerprint),
          providerLabel: Value(providerLabel),
          generatedAt: Value(generatedAt),
        ),
        target: [aiMonthlyInsights.periodMonth],
      ),
    );
  }

  Future<AiMonthlyInsight?> getMonthlyInsight(String periodMonth) {
    return (select(aiMonthlyInsights)
          ..where((t) => t.periodMonth.equals(periodMonth)))
        .getSingleOrNull();
  }

  Stream<AiMonthlyInsight?> watchMonthlyInsight(String periodMonth) {
    return (select(aiMonthlyInsights)
          ..where((t) => t.periodMonth.equals(periodMonth)))
        .watchSingleOrNull();
  }

  Future<int> createSession({required String title, required int nowMs}) {
    final trimmed = title.trim();
    return into(aiChatSessions).insert(
      AiChatSessionsCompanion.insert(
        title: trimmed.isEmpty ? 'Sesi Baru' : trimmed,
        createdAt: nowMs,
        updatedAt: nowMs,
      ),
    );
  }

  Stream<List<AiChatSession>> watchSessions() {
    return (select(aiChatSessions)..orderBy([
          (s) => OrderingTerm.desc(s.updatedAt),
          (s) => OrderingTerm.desc(s.id),
        ]))
        .watch();
  }

  Future<void> deleteSession(int sessionId) async {
    await (delete(aiChatSessions)..where((s) => s.id.equals(sessionId))).go();
  }

  Future<int> insertMessage({
    required int sessionId,
    required String role,
    required String content,
    String? proposalJson,
    String? proposalStatus,
    String? executionResult,
    required int createdAt,
  }) async {
    if (!_allowedRoles.contains(role)) {
      throw ArgumentError.value(role, 'role', 'Role pesan AI tidak valid');
    }
    if (proposalStatus != null &&
        !_allowedProposalStatuses.contains(proposalStatus)) {
      throw ArgumentError.value(
        proposalStatus,
        'proposalStatus',
        'Status proposal AI tidak valid',
      );
    }

    return transaction(() async {
      final id = await into(aiChatMessages).insert(
        AiChatMessagesCompanion.insert(
          sessionId: sessionId,
          role: role,
          content: content,
          proposalJson: Value(proposalJson),
          proposalStatus: Value(proposalStatus),
          executionResult: Value(executionResult),
          createdAt: createdAt,
        ),
      );
      await (update(aiChatSessions)..where((s) => s.id.equals(sessionId)))
          .write(AiChatSessionsCompanion(updatedAt: Value(createdAt)));
      return id;
    });
  }

  Future<List<AiChatMessage>> getMessages(int sessionId) {
    return (select(aiChatMessages)
          ..where((m) => m.sessionId.equals(sessionId))
          ..orderBy([
            (m) => OrderingTerm.asc(m.createdAt),
            (m) => OrderingTerm.asc(m.id),
          ]))
        .get();
  }

  Stream<List<AiChatMessage>> watchMessages(int sessionId) {
    return (select(aiChatMessages)
          ..where((m) => m.sessionId.equals(sessionId))
          ..orderBy([
            (m) => OrderingTerm.asc(m.createdAt),
            (m) => OrderingTerm.asc(m.id),
          ]))
        .watch();
  }

  Future<AiChatMessage?> getMessageById(int messageId) {
    return (select(aiChatMessages)..where((m) => m.id.equals(messageId)))
        .getSingleOrNull();
  }

  Future<void> updateProposalStatus(
    int messageId, {
    required String status,
    String? executionResult,
  }) async {
    if (!_allowedProposalStatuses.contains(status)) {
      throw ArgumentError.value(
        status,
        'status',
        'Status proposal AI tidak valid',
      );
    }

    await (update(aiChatMessages)..where((m) => m.id.equals(messageId))).write(
      AiChatMessagesCompanion(
        proposalStatus: Value(status),
        executionResult: executionResult == null
            ? const Value.absent()
            : Value(executionResult),
      ),
    );
  }
}
