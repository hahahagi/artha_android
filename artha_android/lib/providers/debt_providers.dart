import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database/daos/debt_dao.dart';
import '../data/database/daos/transaction_dao.dart';
import 'database_providers.dart';

enum WalletsSubTab { wallets, debts }

class WalletsSubTabNotifier extends Notifier<WalletsSubTab> {
  @override
  WalletsSubTab build() => WalletsSubTab.wallets;

  void select(WalletsSubTab tab) => state = tab;
}

final walletsSubTabProvider =
    NotifierProvider<WalletsSubTabNotifier, WalletsSubTab>(
      WalletsSubTabNotifier.new,
    );

final debtDaoProvider = Provider<DebtDao>((ref) {
  return ref.watch(appDatabaseProvider).debtDao;
});

final activeDebtSummaryProvider = StreamProvider<ActiveDebtSummary>((ref) {
  return ref.watch(debtDaoProvider).watchActiveDebtSummary();
});

final debtsWithProgressProvider =
    StreamProvider.family<List<DebtWithProgress>, DebtFilter>((ref, filter) {
      return ref.watch(debtDaoProvider).watchDebtsWithProgress(filter);
    });

final archivedDebtsWithProgressProvider =
    StreamProvider<List<DebtWithProgress>>((ref) {
      return ref.watch(debtDaoProvider).watchArchivedDebtsWithProgress();
    });

final debtByIdProvider = StreamProvider.family<DebtWithProgress?, int>((
  ref,
  debtId,
) {
  return ref.watch(debtDaoProvider).watchDebtById(debtId);
});

final debtTransactionsProvider =
    StreamProvider.family<List<TransactionDetail>, int>((ref, debtId) {
      final db = ref.watch(appDatabaseProvider);
      return db.transactionDao
          .watchTransactions(const TransactionFilter())
          .map(
            (items) => items
                .where((detail) => detail.transaction.debtId == debtId)
                .toList(),
          );
    });
