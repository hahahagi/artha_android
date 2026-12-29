import 'package:drift/drift.dart';

import 'ai_chat_sessions.dart';

final idxAiMessagesSession = Index(
  'idx_ai_messages_session',
  'CREATE INDEX IF NOT EXISTS idx_ai_messages_session ON ai_chat_messages (session_id, created_at)',
);

class AiChatMessages extends Table {
  @override
  String get tableName => 'ai_chat_messages';

  IntColumn get id => integer().autoIncrement()();

  IntColumn get sessionId => integer().references(
    AiChatSessions,
    #id,
    onDelete: KeyAction.cascade,
  )();

  // ignore: recursive_getters
  TextColumn get role => text().check(role.isIn(const ['user', 'assistant']))();

  TextColumn get content => text()();

  TextColumn get proposalJson => text().nullable()();

  TextColumn get proposalStatus => text().nullable().check(
    // ignore: recursive_getters
    proposalStatus.isNull() |
        // ignore: recursive_getters
        proposalStatus.isIn(const [
          'pending',
          'executed',
          'cancelled',
          'failed',
        ]),
  )();

  TextColumn get executionResult => text().nullable()();

  IntColumn get createdAt => integer()();
}
