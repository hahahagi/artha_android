import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/ai/ai_client_models.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/data/database/daos/debt_dao.dart';
import 'package:artha_android/data/database/daos/transaction_dao.dart';
import 'package:artha_android/data/database/daos/wallet_dao.dart';
import 'package:artha_android/domain/services/financial_insight_service.dart';

class AiReadToolExecutor {
  AiReadToolExecutor({
    required AppDatabase db,
    FinancialInsightService? insightService,
  })  : _db = db,
        _insightService = insightService ?? FinancialInsightService(db);

  static const int maxTransactionRows = 20;

  final AppDatabase _db;
  final FinancialInsightService _insightService;

  Future<Map<String, dynamic>> execute(AiToolCall call) {
    return switch (call.name) {
      'get_financial_insight' => _getFinancialInsight(call.arguments),
      'query_transactions' => _queryTransactions(call.arguments),
      'list_wallets_and_categories' => _listWalletsAndCategories(call.arguments),
      'list_debts' => _listDebts(call.arguments),
      'list_recurring_rules' => _listRecurringRules(call.arguments),
      _ => Future<Map<String, dynamic>>.value(<String, dynamic>{
          'error': 'Read tool "${call.name}" tidak dikenali.',
        }),
    };
  }

  Future<Map<String, dynamic>> _getFinancialInsight(
    Map<String, dynamic> args,
  ) async {
    final periodRaw = args['period_month'];
    final period = _parseMonthPeriod(periodRaw) ?? MonthPeriod.fromDateTime(DateTime.now());
    final report = await _insightService.computeMonthlyInsight(period);
    final budgets = await _db.budgetReportDao.watchMonthlyBudgets(period).first;

    return <String, dynamic>{
      'period_month': period.toKey(),
      'status': report.status.name,
      'status_label': report.status.label,
      'total_income': report.totalIncome,
      'total_expense': report.totalExpense,
      'net_cashflow': report.netCashflow,
      'savings_rate_percent': report.savingsRatePercent,
      'previous_period_expense': report.previousPeriodExpense,
      'expense_delta_amount': report.expenseDeltaAmount,
      'expense_delta_percent': report.expenseDeltaPercent,
      'daily_average_expense': report.dailyAverageExpense,
      'previous_daily_average_expense': report.previousDailyAverageExpense,
      'transaction_count': report.transactionCount,
      'over_budget_count': report.overBudgetCount,
      'warning_budget_count': report.warningBudgetCount,
      'safe_budget_count': report.safeBudgetCount,
      'active_payable_remaining': report.activePayableRemaining,
      'active_receivable_remaining': report.activeReceivableRemaining,
      'data_fingerprint': report.dataFingerprint,
      'top_category_increase': report.topCategoryIncrease == null
          ? null
          : <String, dynamic>{
              'category_name': report.topCategoryIncrease!.categoryName,
              'current_amount': report.topCategoryIncrease!.currentAmount,
              'previous_amount': report.topCategoryIncrease!.previousAmount,
              'delta_amount': report.topCategoryIncrease!.deltaAmount,
              'delta_percent': report.topCategoryIncrease!.deltaPercent,
            },
      'largest_expense': report.largestExpense == null
          ? null
          : <String, dynamic>{
              'transaction_id': report.largestExpense!.transactionId,
              'category_name': report.largestExpense!.categoryName,
              'note': report.largestExpense!.note,
              'amount': report.largestExpense!.amount,
              'date': _formatIsoDate(report.largestExpense!.occurredAt),
            },
      'top_categories': report.topCategories
          .map(
            (c) => <String, dynamic>{
              'category_id': c.categoryId,
              'category_name': c.categoryName,
              'amount': c.amount,
              'share_percent': c.sharePercent,
            },
          )
          .toList(),
      'budgets': budgets
          .map(
            (b) => <String, dynamic>{
              'budget_id': b.budget.id,
              'category_id': b.category.id,
              'category_name': b.category.name,
              'limit_amount': b.budget.limitAmount,
              'spent_amount': b.spentAmount,
              'remaining_amount': b.remainingAmount,
              'health': b.health.name,
            },
          )
          .toList(),
    };
  }

  Future<Map<String, dynamic>> _queryTransactions(
    Map<String, dynamic> args,
  ) async {
    final period = _parseMonthPeriod(args['period_month']);
    final walletId = _parseInt(args['wallet_id']);
    final rawType = args['type'];
    final type = rawType is String && rawType.trim().isNotEmpty
        ? rawType.trim()
        : null;
    final rawSearch = args['search_query'];
    final searchQuery = rawSearch is String && rawSearch.trim().isNotEmpty
        ? rawSearch.trim()
        : null;
    final requestedLimit = _parseInt(args['limit']) ?? maxTransactionRows;
    final effectiveLimit = requestedLimit.clamp(1, maxTransactionRows);

    final allRows = await _db.transactionDao
        .watchTransactions(
          TransactionFilter(
            period: period,
            walletId: walletId,
            type: type,
            searchQuery: searchQuery,
          ),
        )
        .first;

    final totalMatched = allRows.length;
    final truncated = totalMatched > effectiveLimit;
    final slice = allRows.take(effectiveLimit);

    return <String, dynamic>{
      'total_matched': totalMatched,
      'returned_count': slice.length,
      'truncated': truncated,
      'transactions': slice
          .map(
            (detail) => <String, dynamic>{
              'id': detail.transaction.id,
              'type': detail.transaction.type,
              'amount': detail.transaction.amount,
              'wallet_id': detail.wallet.id,
              'wallet_name': detail.wallet.name,
              'destination_wallet_id': detail.destinationWallet?.id,
              'destination_wallet_name': detail.destinationWallet?.name,
              'category_id': detail.category?.id,
              'category_name': detail.category?.name,
              'admin_fee': detail.linkedAdminFee?.amount ?? 0,
              'debt_id': detail.debt?.id,
              'debt_entry_kind': detail.transaction.debtEntryKind,
              'date': _formatIsoDate(
                DateTime.fromMillisecondsSinceEpoch(
                  detail.transaction.transactionDate,
                ),
              ),
              'note': detail.transaction.note ?? '',
            },
          )
          .toList(),
    };
  }

  Future<Map<String, dynamic>> _listWalletsAndCategories(
    Map<String, dynamic> args,
  ) async {
    final includeArchived = args['include_archived_wallets'] == true;
    final activeWallets =
        await _db.walletDao.watchActiveWalletsWithBalance().first;
    final archivedWallets = includeArchived
        ? await _db.walletDao.watchArchivedWalletsWithBalance().first
        : const <WalletWithBalance>[];
    final categories = await _db.categoryDao.watchActiveCategories().first;

    return <String, dynamic>{
      'wallets': <WalletWithBalance>[
        ...activeWallets,
        ...archivedWallets,
      ]
          .map(
            (w) => <String, dynamic>{
              'id': w.wallet.id,
              'name': w.wallet.name,
              'type': w.wallet.type,
              'current_balance': w.currentBalance,
              'initial_balance': w.wallet.initialBalance,
              'is_archived': w.wallet.isArchived,
              'exclude_from_operational_balance':
                  w.wallet.excludeFromOperationalBalance,
            },
          )
          .toList(),
      'categories': categories
          .map(
            (c) => <String, dynamic>{
              'id': c.id,
              'name': c.name,
              'type': c.type,
              'is_system': c.isSystem,
            },
          )
          .toList(),
    };
  }

  Future<Map<String, dynamic>> _listDebts(Map<String, dynamic> args) async {
    final rawDirection = args['direction'];
    final direction = rawDirection == 'payable' || rawDirection == 'receivable'
        ? rawDirection as String
        : null;
    final includeSettled = args['include_settled'] != false;
    final includeArchived = args['include_archived'] == true;

    final activeList = await _db.debtDao
        .watchDebtsWithProgress(
          DebtFilter(
            direction: direction,
            isSettled: includeSettled ? null : false,
          ),
        )
        .first;
    final archivedList = includeArchived
        ? (await _db.debtDao.watchArchivedDebtsWithProgress().first)
            .where((d) => direction == null || d.debt.direction == direction)
            .where((d) => includeSettled || !d.isSettled)
            .toList()
        : const <DebtWithProgress>[];

    return <String, dynamic>{
      'debts': <DebtWithProgress>[...activeList, ...archivedList]
          .map(
            (item) => <String, dynamic>{
              'id': item.debt.id,
              'direction': item.debt.direction,
              'party_name': item.debt.partyName,
              'total_amount': item.debt.totalAmount,
              'paid_amount': item.paidAmount,
              'remaining_amount': item.effectiveRemaining,
              'installment_count': item.debt.installmentCount,
              'paid_installments': item.paidInstallments,
              'is_settled': item.isSettled,
              'is_archived': item.debt.isArchived,
              'payment_counts_as_expense': item.debt.paymentCountsAsExpense,
              'due_date': item.debt.dueDate == null
                  ? null
                  : _formatIsoDate(
                      DateTime.fromMillisecondsSinceEpoch(item.debt.dueDate!),
                    ),
              'note': item.debt.note ?? '',
            },
          )
          .toList(),
    };
  }

  Future<Map<String, dynamic>> _listRecurringRules(
    Map<String, dynamic> args,
  ) async {
    final activeOnly = args['active_only'] == true;
    final rules = activeOnly
        ? await _db.recurringDao.getActiveRules()
        : await _db.recurringDao.watchAllRules().first;

    return <String, dynamic>{
      'rules': rules
          .map(
            (r) => <String, dynamic>{
              'id': r.id,
              'title': r.title,
              'type': r.type,
              'amount': r.amount,
              'wallet_id': r.walletId,
              'target_wallet_id': r.targetWalletId,
              'category_id': r.categoryId,
              'day_of_month': r.dayOfMonth,
              'is_active': r.isActive,
              'auto_post': r.autoPost,
              'last_triggered_period': r.lastTriggeredPeriod,
            },
          )
          .toList(),
    };
  }

  MonthPeriod? _parseMonthPeriod(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(trimmed);
    if (match == null) return null;
    final year = int.tryParse(match.group(1)!);
    final month = int.tryParse(match.group(2)!);
    if (year == null || month == null || month < 1 || month > 12) return null;
    return MonthPeriod(year, month);
  }

  int? _parseInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num && raw == raw.roundToDouble()) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  String _formatIsoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
