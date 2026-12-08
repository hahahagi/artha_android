import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/month_period.dart';
import '../data/database/daos/transaction_dao.dart';
import 'database_providers.dart';

class TransactionFilterNotifier extends Notifier<TransactionFilter> {
  @override
  TransactionFilter build() => TransactionFilter(period: MonthPeriod.current());

  void previousMonth() {
    final current = state.period ?? MonthPeriod.current();
    state = state.copyWith(period: current.previous());
  }

  void nextMonth() {
    final current = state.period ?? MonthPeriod.current();
    state = state.copyWith(period: current.next());
  }

  void setPeriod(MonthPeriod? period) {
    if (period == null) {
      state = state.copyWith(clearPeriod: true);
    } else {
      state = state.copyWith(period: period);
    }
  }

  void setWallet(int? walletId) {
    if (walletId == null) {
      state = state.copyWith(clearWallet: true);
    } else {
      state = state.copyWith(walletId: walletId);
    }
  }

  void setType(String? type) {
    if (type == null || type.isEmpty) {
      state = state.copyWith(clearType: true);
    } else {
      state = state.copyWith(type: type);
    }
  }

  void setSearchQuery(String query) {
    if (query.trim().isEmpty) {
      state = state.copyWith(clearSearch: true);
    } else {
      state = state.copyWith(searchQuery: query);
    }
  }

  void resetAll({MonthPeriod? period}) {
    state = TransactionFilter(period: period ?? MonthPeriod.current());
  }
}

final transactionFilterProvider =
    NotifierProvider<TransactionFilterNotifier, TransactionFilter>(
      TransactionFilterNotifier.new,
    );

final filteredTransactionsProvider = StreamProvider<List<TransactionDetail>>((
  ref,
) {
  final db = ref.watch(appDatabaseProvider);
  final filter = ref.watch(transactionFilterProvider);
  return db.transactionDao.watchTransactions(filter);
});

final walletTransactionsProvider =
    StreamProvider.family<List<TransactionDetail>, int>((ref, walletId) {
      final db = ref.watch(appDatabaseProvider);
      return db.transactionDao.watchTransactions(
        TransactionFilter(walletId: walletId),
      );
    });
