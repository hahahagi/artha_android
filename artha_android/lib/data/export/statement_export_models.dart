import 'package:flutter/foundation.dart';

import '../../domain/models/financial_insight_models.dart';

/// Filter parameters for generating a flexible cashflow statement report.
///
/// An empty [walletIds] set means all active (non-archived) wallets.
/// Date bounds are always evaluated inclusively from `00:00:00.000` on
/// [startDate] through `23:59:59.999` on [endDate] in local time.
@immutable
class StatementFilter {
  final DateTime startDate;
  final DateTime endDate;
  final Set<int> walletIds;

  const StatementFilter({
    required this.startDate,
    required this.endDate,
    this.walletIds = const {},
  });

  DateTime get startInclusive =>
      DateTime(startDate.year, startDate.month, startDate.day, 0, 0, 0, 0);

  DateTime get endInclusive =>
      DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59, 999);

  int get startEpochMs => startInclusive.millisecondsSinceEpoch;

  int get endEpochMs => endInclusive.millisecondsSinceEpoch;

  /// Returns `YYYY-MM` only when the filter covers a single full calendar
  /// month across all active wallets (`walletIds.isEmpty`).
  String? get fullCalendarMonthKey {
    if (walletIds.isNotEmpty) return null;
    final start = startInclusive;
    final end = endInclusive;
    if (start.year != end.year || start.month != end.month) return null;
    if (start.day != 1) return null;
    final lastDay = DateTime(start.year, start.month + 1, 0).day;
    if (end.day != lastDay) return null;
    return '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}';
  }

  StatementFilter copyWith({
    DateTime? startDate,
    DateTime? endDate,
    Set<int>? walletIds,
  }) {
    return StatementFilter(
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      walletIds: walletIds ?? this.walletIds,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StatementFilter &&
          startInclusive == other.startInclusive &&
          endInclusive == other.endInclusive &&
          setEquals(walletIds, other.walletIds);

  @override
  int get hashCode => Object.hash(
    startInclusive,
    endInclusive,
    Object.hashAllUnordered(walletIds),
  );
}

/// Single chronological line item inside a statement export.
@immutable
class StatementRow {
  final DateTime dateTime;
  final String type;
  final String walletName;
  final String? destinationWalletName;
  final String categoryName;
  final String note;
  final int amount;

  const StatementRow({
    required this.dateTime,
    required this.type,
    required this.walletName,
    this.destinationWalletName,
    required this.categoryName,
    required this.note,
    required this.amount,
  });

  String get displayWallet =>
      type == 'transfer' &&
          destinationWalletName != null &&
          destinationWalletName!.isNotEmpty
      ? '$walletName -> $destinationWalletName'
      : walletName;

  String get typeLabel {
    switch (type) {
      case 'income':
        return 'Pemasukan';
      case 'expense':
        return 'Pengeluaran';
      case 'transfer':
        return 'Transfer';
      default:
        return type;
    }
  }
}

/// Stored monthly AI narrative attached to full-month PDF/XLSX statements.
@immutable
class StatementAiSummary {
  final String summaryText;
  final String providerLabel;
  final DateTime generatedAt;
  final bool isStale;

  const StatementAiSummary({
    required this.summaryText,
    required this.providerLabel,
    required this.generatedAt,
    required this.isStale,
  });
}

/// Aggregated Option A compact statement data (no opening/running balance).
@immutable
class StatementReportData {
  final StatementFilter filter;
  final List<String> walletNames;
  final int totalIncome;
  final int totalExpense;
  final int netCashflow;
  final List<StatementRow> rows;
  final PeriodInsightReport? insight;
  final StatementAiSummary? aiSummary;

  const StatementReportData({
    required this.filter,
    required this.walletNames,
    required this.totalIncome,
    required this.totalExpense,
    required this.netCashflow,
    required this.rows,
    this.insight,
    this.aiSummary,
  });

  StatementReportData copyWith({
    PeriodInsightReport? insight,
    StatementAiSummary? aiSummary,
  }) {
    return StatementReportData(
      filter: filter,
      walletNames: walletNames,
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      netCashflow: netCashflow,
      rows: rows,
      insight: insight ?? this.insight,
      aiSummary: aiSummary ?? this.aiSummary,
    );
  }
}

/// Formats a deterministic filename for statement exports:
/// `artha-mutasi-YYYYMMDD-YYYYMMDD.<ext>`.
String formatStatementFileName(StatementFilter filter, String extension) {
  final ext = extension.toLowerCase().replaceFirst('.', '');
  return 'artha-mutasi-${_ymd(filter.startInclusive)}-${_ymd(filter.endInclusive)}.$ext';
}

String _ymd(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  return '$y$m$d';
}
