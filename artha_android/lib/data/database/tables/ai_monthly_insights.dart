import 'package:drift/drift.dart';

class AiMonthlyInsights extends Table {
  @override
  String get tableName => 'ai_monthly_insights';

  IntColumn get id => integer().autoIncrement()();

  TextColumn get periodMonth => text().unique()();

  TextColumn get summaryText => text()();

  TextColumn get dataFingerprint => text()();

  TextColumn get providerLabel => text()();

  IntColumn get generatedAt => integer()();
}
