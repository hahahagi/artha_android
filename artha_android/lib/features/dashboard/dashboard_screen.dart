import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/artha_motion.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../data/database/daos/budget_report_dao.dart';
import '../../data/database/daos/debt_dao.dart';
import '../../data/database/daos/transaction_dao.dart';
import '../../domain/models/financial_insight_models.dart';
import '../../providers/automation_providers.dart';
import '../../providers/budget_providers.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/debt_providers.dart';
import '../../providers/insight_ai_providers.dart';
import '../../providers/navigation_providers.dart';
import '../../providers/transaction_providers.dart';
import '../ai/ai_assistant_screen.dart';
import '../automation/pending_inbox_screen.dart';
import '../insights/financial_insight_screen.dart';
import '../transactions/transactions_screen.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(tabReselectTickProvider(0), (previous, next) {
      if (previous != null && next != previous) {
        triggerScrollToTopSafely(_scrollController);
      }
    });
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    final selectedMonth = ref.watch(selectedMonthProvider);
    final balanceSummaryAsync = ref.watch(dashboardBalanceSummaryProvider);
    final summaryAsync = ref.watch(monthlySummaryProvider);
    final budgetsAsync = ref.watch(monthlyBudgetsProvider);
    final insightReport = ref
        .watch(monthlyInsightReportProvider(selectedMonth))
        .value;
    final pendingCount = ref.watch(pendingInboxCountProvider).value ?? 0;
    final debtSummaryAsync = ref.watch(activeDebtSummaryProvider);
    final trendAsync = ref.watch(monthlyExpenseTrendProvider);
    final recentAsync = ref.watch(recentTransactionsProvider);

    final balanceSummary =
        balanceSummaryAsync.value ??
        const DashboardBalanceSummary(
          operationalBalance: 0,
          totalAssetBalance: 0,
          excludedWalletCount: 0,
        );
    final hasExcludedWallets = balanceSummary.excludedWalletCount > 0;
    final heroBalance = hasExcludedWallets
        ? balanceSummary.operationalBalance
        : balanceSummary.totalAssetBalance;
    final summary =
        summaryAsync.value ??
        const MonthlyCashflowSummary(totalIncome: 0, totalExpense: 0);
    final budgets = budgetsAsync.value ?? const <BudgetStatus>[];
    final debtSummary = debtSummaryAsync.value;
    final trend = trendAsync.value ?? const <MonthlyExpensePoint>[];
    final recent = recentAsync.value ?? const <TransactionDetail>[];

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: tokens.subtle,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: tokens.borderSubtle),
                      ),
                      alignment: Alignment.center,
                      child: const ArthaBrandMark(size: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Halo, Artha',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            formatIndonesianShortDate(DateTime.now()),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelMedium,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    ArthaMonthPill(
                      label: selectedMonth.shortLabel,
                      backgroundColor: tokens.subtle,
                      foregroundColor: tokens.textPrimary,
                      onPrevious: () =>
                          ref.read(selectedMonthProvider.notifier).selectPrevious(),
                      onNext: () =>
                          ref.read(selectedMonthProvider.notifier).selectNext(),
                    ),
                    IconButton(
                      key: const Key('dashboard_ai_button'),
                      tooltip: 'Asisten AI',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed: () =>
                          Navigator.of(context, rootNavigator: true).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const AiAssistantScreen(),
                            ),
                          ),
                      icon: Icon(
                        Icons.auto_awesome_outlined,
                        size: 22,
                        color: tokens.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                hasExcludedWallets ? 'Saldo Siap Pakai' : 'Total Saldo Bersih',
                style: textTheme.labelMedium,
              ),
              const SizedBox(height: 2),
              ArthaAnimatedRupiah(
                amount: heroBalance,
                textKey: const Key('dashboard_hero_balance'),
                style: textTheme.displaySmall?.copyWith(
                  color: heroBalance < 0 ? tokens.expense : tokens.textPrimary,
                  fontFeatures: amountFontFeatures,
                ),
              ),
              if (hasExcludedWallets) ...[
                const SizedBox(height: 4),
                InkWell(
                  key: const Key('dashboard_total_asset_row'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    ref
                        .read(walletsSubTabProvider.notifier)
                        .select(WalletsSubTab.wallets);
                    context.go('/wallets');
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            'Total Aset: ${formatRupiah(balanceSummary.totalAssetBalance)} (${balanceSummary.excludedWalletCount} simpanan)',
                            style: textTheme.labelMedium?.copyWith(
                              color: tokens.textSecondary,
                              fontFeatures: amountFontFeatures,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: tokens.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _KpiCapsuleCard(
                      label: 'Pemasukan',
                      amount: summary.totalIncome,
                      forcePlusSign: true,
                      icon: Icons.south_west_rounded,
                      accentColor: tokens.income,
                      containerColor: tokens.incomeContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _KpiCapsuleCard(
                      label: 'Pengeluaran',
                      amount: -summary.totalExpense,
                      icon: Icons.north_east_rounded,
                      accentColor: tokens.expense,
                      containerColor: tokens.expenseContainer,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _BudgetDashCard(
                monthLongLabel: selectedMonth.longLabel,
                budgets: budgets,
                onTap: () => context.go('/budgets'),
              ),
              if (insightReport != null) ...[
                const SizedBox(height: 12),
                _InsightMonthStrip(
                  report: insightReport,
                  onTap: () => Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const FinancialInsightScreen(),
                    ),
                  ),
                ),
              ],
              if (pendingCount > 0) ...[
                const SizedBox(height: 12),
                _PendingInboxBanner(
                  count: pendingCount,
                  onTap: () => Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const PendingInboxScreen(),
                    ),
                  ),
                ),
              ],
              if (debtSummary != null && debtSummary.hasActiveDebts) ...[
                const SizedBox(height: 12),
                _ActiveDebtStrip(
                  summary: debtSummary,
                  onTap: () {
                    ref
                        .read(walletsSubTabProvider.notifier)
                        .select(WalletsSubTab.debts);
                    context.go('/wallets');
                  },
                ),
              ],
              const SizedBox(height: 12),
              _TrendChartCard(
                points: trend,
                activeMonthShort: selectedMonth.shortLabel,
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Transaksi Terakhir',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      ref.read(transactionFilterProvider.notifier).resetAll(
                        period: selectedMonth,
                      );
                      context.go('/transactions');
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: tokens.income,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Text(
                      'Lihat semua',
                      style: textTheme.labelMedium?.copyWith(
                        color: tokens.income,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (recent.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: tokens.card,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: tokens.borderSubtle),
                  ),
                  child: Text(
                    'Belum ada transaksi pada bulan ${selectedMonth.longYearLabel}. Ketuk + untuk mulai mencatat.',
                    style: textTheme.bodyMedium?.copyWith(
                      color: tokens.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                )
              else
                Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: tokens.card,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: tokens.borderSubtle),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < recent.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            thickness: 1,
                            color: tokens.borderSubtle,
                          ),
                        ArthaTxRow(
                          detail: recent[i],
                          onTap: () => showTransactionDetailSheet(
                            context,
                            ref,
                            recent[i],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KpiCapsuleCard extends StatelessWidget {
  final String label;
  final int amount;
  final bool forcePlusSign;
  final IconData icon;
  final Color accentColor;
  final Color containerColor;

  const _KpiCapsuleCard({
    required this.label,
    required this.amount,
    this.forcePlusSign = false,
    required this.icon,
    required this.accentColor,
    required this.containerColor,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      constraints: const BoxConstraints(minHeight: 100),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: tokens.subtle,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: containerColor,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 18, color: accentColor),
          ),
          const SizedBox(height: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelMedium,
              ),
              const SizedBox(height: 2),
              ArthaAnimatedRupiah(
                amount: amount,
                forcePlusSign: forcePlusSign,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                softWrap: false,
                style: textTheme.titleSmall?.copyWith(
                  color: accentColor,
                  fontFeatures: amountFontFeatures,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InsightMonthStrip extends StatelessWidget {
  final PeriodInsightReport report;
  final VoidCallback onTap;

  const _InsightMonthStrip({required this.report, required this.onTap});

  String _buildMetricSummary() {
    if (report.status == InsightHealthStatus.noData) {
      return 'Belum ada catatan bulan ini';
    }
    final parts = <String>[];
    if (report.expenseDeltaPercent != null) {
      final delta = report.expenseDeltaPercent!;
      final sign = delta > 0 ? '+' : '';
      parts.add('Keluar $sign${delta.toStringAsFixed(0)}%');
    } else if (report.savingsRatePercent != null) {
      parts.add('Tabungan ${report.savingsRatePercent!.toStringAsFixed(0)}%');
    }
    if (report.topCategories.isNotEmpty) {
      final top = report.topCategories.first;
      parts.add('${top.categoryName} ${top.sharePercent.toStringAsFixed(0)}%');
    }
    return parts.isEmpty ? 'Lihat ringkasan bulan ini' : parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final (badgeBg, badgeFg) = insightStatusColors(report.status, tokens);

    return ArthaSpringTap(
      child: Material(
        color: tokens.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: const Key('dashboard_insight_strip'),
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: Row(
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      report.status.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: badgeFg,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                if (report.status != InsightHealthStatus.noData) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _buildMetricSummary(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelMedium?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontFeatures: amountFontFeatures,
                      ),
                    ),
                  ),
                ] else
                  const Spacer(),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: tokens.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PendingInboxBanner extends StatelessWidget {
  final int count;
  final VoidCallback onTap;

  const _PendingInboxBanner({required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    return ArthaSpringTap(
      child: Material(
        color: tokens.warningContainer,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: const Key('dashboard_pending_inbox_banner'),
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(
                  Icons.pending_actions_rounded,
                  size: 18,
                  color: tokens.warning,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '$count transaksi perlu verifikasi',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      color: tokens.warning,
                      fontWeight: FontWeight.w600,
                      fontFeatures: amountFontFeatures,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: tokens.warning,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveDebtStrip extends StatelessWidget {
  final ActiveDebtSummary summary;
  final VoidCallback onTap;

  const _ActiveDebtStrip({required this.summary, required this.onTap});

  String _buildLabel() {
    final payableCount = summary.activePayableCount;
    final receivableCount = summary.activeReceivableCount;
    if (payableCount > 0 && receivableCount == 0) {
      return '$payableCount Utang aktif • Sisa ${formatRupiah(summary.totalPayableRemaining)}';
    }
    if (receivableCount > 0 && payableCount == 0) {
      return '$receivableCount Piutang aktif • Sisa ${formatRupiah(summary.totalReceivableRemaining)}';
    }
    return '$payableCount Utang • $receivableCount Piutang aktif';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    return ArthaSpringTap(
      child: Material(
        color: tokens.subtle,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: const Key('dashboard_active_debt_strip'),
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.handshake_outlined,
                  size: 18,
                  color: tokens.transfer,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _buildLabel(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelMedium?.copyWith(
                      color: tokens.textPrimary,
                      fontWeight: FontWeight.w600,
                      fontFeatures: amountFontFeatures,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: tokens.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BudgetDashCard extends StatelessWidget {
  final String monthLongLabel;
  final List<BudgetStatus> budgets;
  final VoidCallback onTap;

  const _BudgetDashCard({
    required this.monthLongLabel,
    required this.budgets,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    final totalLimit = budgets.fold<int>(0, (s, b) => s + b.budget.limitAmount);
    final totalSpent = budgets.fold<int>(0, (s, b) => s + b.spentAmount);
    final remaining = totalLimit - totalSpent;
    final pct = totalLimit > 0 ? ((totalSpent * 100) / totalLimit).round() : 0;

    return ArthaSpringTap(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: CustomPaint(
          painter: ArthaDashedBorderPainter(
            color: tokens.borderStrong,
            radius: 22,
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Sisa Budget $monthLongLabel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    totalLimit > 0
                        ? '${formatRupiah(remaining)} ($pct%)'
                        : 'Belum diatur',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall?.copyWith(
                      color:
                          remaining < 0 ? tokens.expense : tokens.textPrimary,
                      fontFeatures: amountFontFeatures,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TrendChartCard extends StatelessWidget {
  final List<MonthlyExpensePoint> points;
  final String activeMonthShort;

  const _TrendChartCard({
    required this.points,
    required this.activeMonthShort,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    final maxExpense = points.fold<int>(
      0,
      (maxVal, p) => p.totalExpense > maxVal ? p.totalExpense : maxVal,
    );
    final maxY = maxExpense > 0 ? maxExpense * 1.38 : 100000.0;
    final spots = [
      for (var i = 0; i < points.length; i++)
        FlSpot(i.toDouble(), points[i].totalExpense.toDouble()),
    ];
    final lastIndex = points.isNotEmpty ? points.length - 1 : 0;
    final lineBarData = LineChartBarData(
      spots: spots,
      isCurved: true,
      curveSmoothness: 0.32,
      color: tokens.coral,
      barWidth: 3,
      isStrokeCapRound: true,
      dotData: FlDotData(
        show: true,
        checkToShowDot: (spot, barData) => spot.x.toInt() == lastIndex,
        getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
          radius: 4.5,
          color: tokens.card,
          strokeWidth: 2.5,
          strokeColor: tokens.actionPrimary,
        ),
      ),
      belowBarData: BarAreaData(
        show: true,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            tokens.coral.withValues(alpha: 0.18),
            tokens.coral.withValues(alpha: 0.0),
          ],
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Tren Pengeluaran',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: tokens.subtle,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '6 Bulan',
                  style: textTheme.labelSmall?.copyWith(
                    color: tokens.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 104,
            child: spots.isEmpty
                ? Center(
                    child: Text(
                      'Belum ada data tren',
                      style: textTheme.labelMedium,
                    ),
                  )
                : LineChart(
                    LineChartData(
                      minX: 0,
                      maxX: (points.length - 1).toDouble(),
                      minY: 0,
                      maxY: maxY,
                      gridData: const FlGridData(show: false),
                      borderData: FlBorderData(show: false),
                      titlesData: const FlTitlesData(show: false),
                      showingTooltipIndicators: [
                        ShowingTooltipIndicators([
                          LineBarSpot(lineBarData, 0, spots[lastIndex]),
                        ]),
                      ],
                      lineTouchData: LineTouchData(
                        enabled: false,
                        touchTooltipData: LineTouchTooltipData(
                          fitInsideHorizontally: true,
                          fitInsideVertically: true,
                          tooltipBorderRadius: BorderRadius.circular(999),
                          tooltipPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          getTooltipColor: (_) => tokens.actionPrimary,
                          getTooltipItems: (touchedSpots) {
                            return touchedSpots.map((spot) {
                              final amount = spot.y.round();
                              return LineTooltipItem(
                                formatCompactRupiah(amount),
                                textTheme.labelSmall!.copyWith(
                                  color: tokens.actionOnPrimary,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: amountFontFeatures,
                                ),
                              );
                            }).toList();
                          },
                        ),
                      ),
                      lineBarsData: [lineBarData],
                    ),
                  ),
          ),
          if (points.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 0; i < points.length; i++)
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: i == lastIndex
                            ? Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: tokens.borderStrong,
                                  ),
                                ),
                                child: Text(
                                  points[i].period.shortLabel,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: tokens.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              )
                            : Text(
                                points[i].period.shortLabel,
                                style: textTheme.labelSmall,
                              ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
