import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database/daos/budget_report_dao.dart';
import 'dashboard_providers.dart';
import 'database_providers.dart';

final monthlyBudgetsProvider = StreamProvider<List<BudgetStatus>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final period = ref.watch(selectedMonthProvider);
  return db.budgetReportDao.watchMonthlyBudgets(period);
});
