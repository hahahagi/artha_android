import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/ai/ai_config_models.dart';
import 'package:artha_android/data/ai/ai_provider_client.dart';
import 'package:artha_android/data/ai/ai_secure_storage_service.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/domain/models/financial_insight_models.dart';
import 'package:artha_android/domain/services/ai_agent_orchestrator.dart';
import 'package:artha_android/domain/services/financial_insight_service.dart';

final insightDatabaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError(
    'Override insightDatabaseProvider with the active AppDatabase instance.',
  );
});

final financialInsightServiceProvider = Provider<FinancialInsightService>((ref) {
  final db = ref.watch(insightDatabaseProvider);
  return FinancialInsightService(db);
});

final monthlyInsightReportProvider =
    FutureProvider.family<PeriodInsightReport, MonthPeriod>((ref, period) {
  final service = ref.watch(financialInsightServiceProvider);
  return service.computeMonthlyInsight(period);
});

final storedMonthlyAiInsightProvider =
    StreamProvider.family<AiMonthlyInsight?, String>((ref, periodMonth) {
  final db = ref.watch(insightDatabaseProvider);
  return db.aiDao.watchMonthlyInsight(periodMonth);
});

final aiSecureStorageServiceProvider = Provider<AiSecureStorageService>((ref) {
  return AiSecureStorageService();
});

class AiSettingsNotifier extends AsyncNotifier<AiSettings> {
  @override
  Future<AiSettings> build() {
    final storage = ref.watch(aiSecureStorageServiceProvider);
    return storage.loadSettings();
  }

  Future<void> reload() async {
    final storage = ref.read(aiSecureStorageServiceProvider);
    state = const AsyncLoading<AiSettings>();
    state = await AsyncValue.guard<AiSettings>(storage.loadSettings);
  }
}

final aiSettingsProvider =
    AsyncNotifierProvider<AiSettingsNotifier, AiSettings>(
  AiSettingsNotifier.new,
);

final aiProviderClientProvider = Provider<AiProviderClient>((ref) {
  return HttpAiProviderClient();
});

final aiAgentOrchestratorProvider = Provider<AiAgentOrchestrator>((ref) {
  final db = ref.watch(insightDatabaseProvider);
  final providerClient = ref.watch(aiProviderClientProvider);
  final storageService = ref.watch(aiSecureStorageServiceProvider);
  final insightService = ref.watch(financialInsightServiceProvider);
  return AiAgentOrchestrator(
    db: db,
    providerClient: providerClient,
    storageService: storageService,
    insightService: insightService,
  );
});

final aiChatSessionsProvider = StreamProvider<List<AiChatSession>>((ref) {
  final db = ref.watch(insightDatabaseProvider);
  return db.aiDao.watchSessions();
});

class ActiveAiSessionIdNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void setSessionId(int? sessionId) {
    state = sessionId;
  }
}

final activeAiSessionIdProvider =
    NotifierProvider<ActiveAiSessionIdNotifier, int?>(
  ActiveAiSessionIdNotifier.new,
);

final aiChatMessagesProvider =
    StreamProvider.family<List<AiChatMessage>, int>((ref, sessionId) {
  final db = ref.watch(insightDatabaseProvider);
  return db.aiDao.watchMessages(sessionId);
});
