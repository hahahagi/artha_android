import 'package:drift/drift.dart';

class AiChatSessions extends Table {
  @override
  String get tableName => 'ai_chat_sessions';

  IntColumn get id => integer().autoIncrement()();

  TextColumn get title => text()();

  IntColumn get createdAt => integer()();

  IntColumn get updatedAt => integer()();
}
