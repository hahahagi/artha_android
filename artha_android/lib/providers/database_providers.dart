import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/backup/json_backup_service.dart';
import '../data/database/app_database.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final jsonBackupServiceProvider = Provider<JsonBackupService>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return JsonBackupService(db);
});

class LastBackupAtNotifier extends AsyncNotifier<DateTime?> {
  @override
  Future<DateTime?> build() => JsonBackupService.loadLastBackupAt();

  Future<void> record([DateTime? timestamp]) async {
    final value = timestamp ?? DateTime.now();
    await JsonBackupService.saveLastBackupAt(value);
    state = AsyncData(value);
  }

  Future<void> refresh() async {
    state = AsyncData(await JsonBackupService.loadLastBackupAt());
  }
}

final lastBackupAtProvider =
    AsyncNotifierProvider<LastBackupAtNotifier, DateTime?>(
      LastBackupAtNotifier.new,
    );
