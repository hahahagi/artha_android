import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/month_period.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../data/database/app_database.dart';
import '../../data/database/daos/budget_report_dao.dart';
import '../../providers/budget_providers.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/database_providers.dart';

class BudgetsScreen extends ConsumerStatefulWidget {
  const BudgetsScreen({super.key});

  @override
  ConsumerState<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends ConsumerState<BudgetsScreen> {
  int _selectedTab = 0; // 0 = Bulan Ini, 1 = Ringkasan

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final period = ref.watch(selectedMonthProvider);
    final budgetsAsync = ref.watch(monthlyBudgetsProvider);
    final breakdownAsync = ref.watch(monthlyBreakdownProvider);
    final summaryAsync = ref.watch(monthlySummaryProvider);

    return Scaffold(
      backgroundColor: tokens.tealSurface,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                MediaQuery.paddingOf(context).top + 14,
                16,
                16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: ArthaMonthPill(
                            label: period.shortYearLabel,
                            backgroundColor: tokens.tealSubtle,
                            foregroundColor: tokens.onTeal,
                            onPrevious: () => ref
                                .read(selectedMonthProvider.notifier)
                                .selectPrevious(),
                            onNext: () => ref
                                .read(selectedMonthProvider.notifier)
                                .selectNext(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Semantics(
                        button: true,
                        label: 'Tambah budget baru',
                        child: FilledButton(
                          key: const Key('budget_add_button'),
                          style: FilledButton.styleFrom(
                            backgroundColor: tokens.tealSubtle,
                            foregroundColor: tokens.onTeal,
                            minimumSize: const Size(0, 42),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            shape: const StadiumBorder(),
                          ),
                          onPressed: () => _openBudgetFormSheet(
                            context,
                            ref,
                            period: period,
                            existingBudgets:
                                budgetsAsync.value ?? const <BudgetStatus>[],
                          ),
                          child: const Text('+ Budget'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Budget Bulanan',
                    style: textTheme.headlineLarge?.copyWith(
                      color: tokens.onTeal,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    height: 46,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: tokens.tealSubtle,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _TealSegmentButton(
                            label: 'Bulan Ini',
                            selected: _selectedTab == 0,
                            onTap: () => setState(() => _selectedTab = 0),
                          ),
                        ),
                        Expanded(
                          child: _TealSegmentButton(
                            label: 'Ringkasan',
                            selected: _selectedTab == 1,
                            onTap: () => setState(() => _selectedTab = 1),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_selectedTab == 0)
            budgetsAsync.when(
              loading: () => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                  child: Container(
                    height: 120,
                    decoration: BoxDecoration(
                      color: tokens.tealSubtle.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                ),
              ),
              error: (err, _) => SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Gagal memuat budget: $err',
                      style: textTheme.bodyMedium?.copyWith(
                        color: tokens.onTeal,
                      ),
                    ),
                  ),
                ),
              ),
              data: (budgets) {
                if (budgets.isEmpty) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 104),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: _EmptyBudgetCard(
                          period: period,
                          onCopyPrevious: () async {
                            final copied = await ref
                                .read(appDatabaseProvider)
                                .budgetReportDao
                                .copyBudgetsFromPreviousMonth(period);
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  copied > 0
                                      ? '$copied target budget bulan lalu berhasil disalin.'
                                      : 'Belum ada budget di bulan sebelumnya untuk disalin.',
                                ),
                              ),
                            );
                          },
                          onCreateNew: () => _openBudgetFormSheet(
                            context,
                            ref,
                            period: period,
                            existingBudgets: const <BudgetStatus>[],
                          ),
                        ),
                      ),
                    ),
                  );
                }

                final totalSpent = budgets.fold<int>(
                  0,
                  (sum, b) => sum + b.spentAmount,
                );
                final totalLimit = budgets.fold<int>(
                  0,
                  (sum, b) => sum + b.budget.limitAmount,
                );
                final totalPercent = totalLimit <= 0
                    ? 0
                    : ((totalSpent / totalLimit) * 100).round();

                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      for (var i = 0; i < budgets.length; i++) ...[
                        _BudgetTrackCard(
                          status: budgets[i],
                          onTap: () => _openBudgetFormSheet(
                            context,
                            ref,
                            period: period,
                            existing: budgets[i],
                            existingBudgets: budgets,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      const SizedBox(height: 6),
                      _TotalBudgetSummaryCard(
                        totalSpent: totalSpent,
                        totalLimit: totalLimit,
                        totalPercent: totalPercent,
                      ),
                    ]),
                  ),
                );
              },
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
              sliver: SliverToBoxAdapter(
                child: _BreakdownSummarySection(
                  period: period,
                  breakdownAsync: breakdownAsync,
                  totalExpense: summaryAsync.value?.totalExpense ?? 0,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openBudgetFormSheet(
    BuildContext context,
    WidgetRef ref, {
    required MonthPeriod period,
    required List<BudgetStatus> existingBudgets,
    BudgetStatus? existing,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _BudgetFormSheet(
        period: period,
        existing: existing,
        existingCategoryIds: existingBudgets
            .map((e) => e.category.id)
            .toSet(),
      ),
    );
  }
}

class _TealSegmentButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TealSegmentButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    return Material(
      color: selected ? tokens.onTeal : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: selected ? tokens.onAccent : tokens.onTeal,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyBudgetCard extends StatelessWidget {
  final MonthPeriod period;
  final VoidCallback onCopyPrevious;
  final VoidCallback onCreateNew;

  const _EmptyBudgetCard({
    required this.period,
    required this.onCopyPrevious,
    required this.onCreateNew,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: tokens.coral.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(
              Symbols.track_changes_rounded,
              size: 28,
              color: tokens.expense,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Budget ${period.longYearLabel} masih kosong',
            textAlign: TextAlign.center,
            style: textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            'Atur batas pengeluaran per kategori agar arus kas bulan ini tetap terkendali.',
            textAlign: TextAlign.center,
            style: textTheme.bodySmall,
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onCopyPrevious,
              child: const Text('Salin budget bulan lalu'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: onCreateNew,
              child: const Text('Buat budget baru'),
            ),
          ),
        ],
      ),
    );
  }
}

class _BudgetTrackCard extends StatelessWidget {
  final BudgetStatus status;
  final VoidCallback onTap;

  const _BudgetTrackCard({required this.status, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final pct = (status.ratio * 100).round();
    final progressFactor = status.ratio.clamp(0.0, 1.0);

    final Color barColor;
    final Color badgeBg;
    final Color badgeFg;
    switch (status.health) {
      case BudgetHealth.over:
        barColor = tokens.coral;
        badgeBg = tokens.coral;
        badgeFg = tokens.onAccent;
        break;
      case BudgetHealth.warning:
        barColor = tokens.mustard;
        badgeBg = tokens.mustard;
        badgeFg = tokens.onAccent;
        break;
      case BudgetHealth.safe:
        barColor = tokens.income;
        badgeBg = tokens.incomeContainer;
        badgeFg = tokens.income;
        break;
    }

    return Material(
      color: tokens.card,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: parseHexColor(
                        status.category.colorHex,
                      ).withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      resolveArthaIcon(status.category.iconName),
                      size: 20,
                      color: parseHexColor(status.category.colorHex),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          status.category.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${formatRupiah(status.spentAmount)} / ${formatRupiah(status.budget.limitAmount)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelMedium?.copyWith(
                            fontFeatures: amountFontFeatures,
                            color: status.health == BudgetHealth.over
                                ? tokens.expense
                                : tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: badgeBg,
                      shape: BoxShape.circle,
                    ),
                    padding: const EdgeInsets.all(4),
                    alignment: Alignment.center,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '$pct%',
                        style: textTheme.labelMedium?.copyWith(
                          color: badgeFg,
                          fontWeight: FontWeight.w700,
                          fontFeatures: amountFontFeatures,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  height: 22,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: tokens.subtle),
                      CustomPaint(
                        painter: ArthaDiagonalStripePainter(
                          stripeColor: tokens.borderStrong,
                        ),
                      ),
                      if (progressFactor > 0)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: progressFactor,
                            heightFactor: 1,
                            child: Container(
                              decoration: BoxDecoration(
                                color: barColor,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TotalBudgetSummaryCard extends StatelessWidget {
  final int totalSpent;
  final int totalLimit;
  final int totalPercent;

  const _TotalBudgetSummaryCard({
    required this.totalSpent,
    required this.totalLimit,
    required this.totalPercent,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final isOver = totalSpent > totalLimit && totalLimit > 0;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tokens.coral,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total Terpakai:',
                  style: textTheme.labelLarge?.copyWith(
                    color: tokens.onAccent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${formatRupiah(totalSpent)} / ${formatRupiah(totalLimit)}',
                  style: textTheme.titleMedium?.copyWith(
                    color: tokens.onAccent,
                    fontWeight: FontWeight.w700,
                    fontFeatures: amountFontFeatures,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isOver
                      ? 'Pengeluaran melebihi total target bulan ini.'
                      : 'Masih tersisa ${formatRupiah(totalLimit - totalSpent)} dari total budget.',
                  style: textTheme.bodySmall?.copyWith(
                    color: tokens.onAccent.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: tokens.onAccent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$totalPercent%',
              style: textTheme.titleMedium?.copyWith(
                color: tokens.coral,
                fontWeight: FontWeight.w700,
                fontFeatures: amountFontFeatures,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BreakdownSummarySection extends StatelessWidget {
  final MonthPeriod period;
  final AsyncValue<List<CategorySpend>> breakdownAsync;
  final int totalExpense;

  const _BreakdownSummarySection({
    required this.period,
    required this.breakdownAsync,
    required this.totalExpense,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    return breakdownAsync.when(
      loading: () => Container(
        height: 160,
        decoration: BoxDecoration(
          color: tokens.card.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      error: (err, _) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: tokens.card,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Text('Gagal memuat ringkasan: $err'),
      ),
      data: (items) {
        if (items.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: tokens.card,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              children: [
                Icon(
                  Symbols.pie_chart_rounded,
                  size: 36,
                  color: tokens.textSecondary,
                ),
                const SizedBox(height: 10),
                Text(
                  'Belum ada pengeluaran di ${period.longYearLabel}',
                  textAlign: TextAlign.center,
                  style: textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Catat transaksi pengeluaran agar proporsi per kategori muncul di sini.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall,
                ),
              ],
            ),
          );
        }

        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: tokens.card,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Distribusi Pengeluaran',
                style: textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'Total ${formatRupiah(totalExpense)} di ${period.longYearLabel}',
                style: textTheme.bodySmall?.copyWith(
                  fontFeatures: amountFontFeatures,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 210,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PieChart(
                      PieChartData(
                        centerSpaceRadius: 52,
                        sectionsSpace: 3,
                        sections: [
                          for (final item in items)
                            PieChartSectionData(
                              color: parseHexColor(item.category.colorHex),
                              value: item.totalAmount.toDouble(),
                              radius: 40,
                              showTitle: item.percentage >= 8.0,
                              title: '${item.percentage.round()}%',
                              titleStyle: textTheme.labelSmall?.copyWith(
                                color:
                                    ThemeData.estimateBrightnessForColor(
                                          parseHexColor(item.category.colorHex),
                                        ) ==
                                        Brightness.light
                                    ? tokens.onAccent
                                    : Colors.white,
                                fontWeight: FontWeight.w700,
                                fontFeatures: amountFontFeatures,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Total Keluar', style: textTheme.labelSmall),
                        Text(
                          formatCompactRupiah(totalExpense),
                          style: textTheme.titleSmall?.copyWith(
                            fontFeatures: amountFontFeatures,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              for (var i = 0; i < items.length; i++) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: parseHexColor(items[i].category.colorHex),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: Text(
                          items[i].category.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${items[i].percentage.round()}%',
                        style: textTheme.labelMedium?.copyWith(
                          color: tokens.textSecondary,
                          fontFeatures: amountFontFeatures,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        flex: 2,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            formatRupiah(items[i].totalAmount),
                            softWrap: false,
                            style: textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: amountFontFeatures,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (i < items.length - 1)
                  Divider(height: 1, color: tokens.borderSubtle),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _BudgetFormSheet extends ConsumerStatefulWidget {
  final MonthPeriod period;
  final BudgetStatus? existing;
  final Set<int> existingCategoryIds;

  const _BudgetFormSheet({
    required this.period,
    required this.existingCategoryIds,
    this.existing,
  });

  @override
  ConsumerState<_BudgetFormSheet> createState() => _BudgetFormSheetState();
}

class _BudgetFormSheetState extends ConsumerState<_BudgetFormSheet> {
  late final TextEditingController _limitController;
  int? _selectedCategoryId;
  bool _isSaving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _limitController = TextEditingController(
      text: existing != null
          ? formatRupiah(existing.budget.limitAmount, withSymbol: false)
          : '',
    );
    _selectedCategoryId = existing?.category.id;
  }

  @override
  void dispose() {
    _limitController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final categoriesAsync = ref.watch(activeExpenseCategoriesProvider);
    final categories = categoriesAsync.value ?? const <Category>[];

    if (_selectedCategoryId == null && categories.isNotEmpty) {
      final unbudgeted = categories
          .where((c) => !widget.existingCategoryIds.contains(c.id))
          .firstOrNull;
      _selectedCategoryId = (unbudgeted ?? categories.first).id;
    }

    final isEditing = widget.existing != null;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Container(
        decoration: BoxDecoration(
          color: tokens.canvas,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: EdgeInsets.fromLTRB(16, 12, 16, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 32,
                  height: 4,
                  decoration: BoxDecoration(
                    color: tokens.borderStrong.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isEditing ? 'Edit Target Budget' : 'Buat Budget Baru',
                      style: textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Symbols.close_rounded),
                    tooltip: 'Tutup',
                  ),
                ],
              ),
              Text(
                'Periode: ${widget.period.longYearLabel}',
                style: textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              Text('Kategori Pengeluaran', style: textTheme.labelMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final cat in categories)
                    ChoiceChip(
                      label: Text(cat.name),
                      selected: _selectedCategoryId == cat.id,
                      onSelected: isEditing
                          ? null
                          : (_) => setState(() => _selectedCategoryId = cat.id),
                      selectedColor: tokens.coral,
                      backgroundColor: tokens.subtle,
                      labelStyle: textTheme.labelMedium?.copyWith(
                        color: _selectedCategoryId == cat.id
                            ? tokens.onAccent
                            : tokens.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Batas Anggaran', style: textTheme.labelMedium),
              const SizedBox(height: 8),
              TextField(
                key: const Key('budget_limit_field'),
                controller: _limitController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: textTheme.headlineMedium?.copyWith(
                  fontFeatures: amountFontFeatures,
                ),
                decoration: InputDecoration(
                  prefixText: 'Rp ',
                  hintText: '500.000',
                  errorText: _errorText,
                ),
                onChanged: (value) {
                  final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
                  if (digits.isEmpty) return;
                  final parsed = int.tryParse(digits);
                  if (parsed == null) return;
                  final formatted = formatRupiah(parsed, withSymbol: false);
                  if (formatted != value) {
                    _limitController.value = TextEditingValue(
                      text: formatted,
                      selection: TextSelection.collapsed(
                        offset: formatted.length,
                      ),
                    );
                  }
                },
              ),
              const SizedBox(height: 20),
              if (isEditing) ...[
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: tokens.expense,
                          side: BorderSide(color: tokens.expense),
                        ),
                        onPressed: _isSaving
                            ? null
                            : () async {
                                setState(() => _isSaving = true);
                                await ref
                                    .read(appDatabaseProvider)
                                    .budgetReportDao
                                    .deleteBudget(widget.existing!.budget.id);
                                if (context.mounted) {
                                  Navigator.of(context).pop();
                                }
                              },
                        icon: const Icon(Symbols.delete_rounded, size: 18),
                        label: const Text('Hapus'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        key: const Key('budget_save_button'),
                        onPressed: _isSaving ? null : _save,
                        child: const Text('Simpan Budget'),
                      ),
                    ),
                  ],
                ),
              ] else
                FilledButton(
                  key: const Key('budget_save_button'),
                  onPressed: _isSaving ? null : _save,
                  child: const Text('Simpan Budget'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    final categoryId = _selectedCategoryId;
    final limit = parseRupiahInput(_limitController.text);
    if (categoryId == null) {
      setState(() => _errorText = 'Pilih kategori terlebih dahulu');
      return;
    }
    if (limit <= 0) {
      setState(() => _errorText = 'Masukkan nominal budget lebih dari 0');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      await ref
          .read(appDatabaseProvider)
          .budgetReportDao
          .upsertBudget(
            categoryId: categoryId,
            period: widget.period,
            limitAmount: limit,
          );
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorText = '$e';
        });
      }
    }
  }
}
