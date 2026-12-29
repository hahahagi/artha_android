import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/artha_error.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/artha_motion.dart';
import '../../core/widgets/artha_toast.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../data/database/app_database.dart';
import '../../domain/models/financial_insight_models.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/insight_ai_providers.dart';
import '../ai/ai_settings_screen.dart';

class FinancialInsightScreen extends ConsumerStatefulWidget {
  const FinancialInsightScreen({super.key});

  @override
  ConsumerState<FinancialInsightScreen> createState() =>
      _FinancialInsightScreenState();
}

class _FinancialInsightScreenState
    extends ConsumerState<FinancialInsightScreen> {
  bool _isGenerating = false;

  Future<void> _handleGenerateAiSummary() async {
    if (_isGenerating) return;
    final period = ref.read(selectedMonthProvider);
    setState(() => _isGenerating = true);
    try {
      await ref
          .read(aiAgentOrchestratorProvider)
          .generateAndSaveMonthlyInsight(period);
      if (!mounted) return;
      showArthaToast(
        context,
        'Ringkasan AI bulan ${period.longLabel} udah disimpan.',
        type: ArthaToastType.success,
      );
    } catch (e) {
      if (!mounted) return;
      showArthaToast(
        context,
        formatUserError(e),
        type: ArthaToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _isGenerating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final selectedMonth = ref.watch(selectedMonthProvider);
    final reportAsync = ref.watch(monthlyInsightReportProvider(selectedMonth));
    final storedAiAsync = ref.watch(
      storedMonthlyAiInsightProvider(selectedMonth.toKey()),
    );
    final aiSettings = ref.watch(aiSettingsProvider).value;

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        toolbarHeight: 64,
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.textPrimary,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Insight Bulan Ini',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      selectedMonth.longYearLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ArthaMonthPill(
                    label: selectedMonth.shortLabel,
                    backgroundColor: tokens.subtle,
                    foregroundColor: tokens.textPrimary,
                    onPrevious: () => ref
                        .read(selectedMonthProvider.notifier)
                        .selectPrevious(),
                    onNext: () =>
                        ref.read(selectedMonthProvider.notifier).selectNext(),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              reportAsync.when(
                loading: () => Container(
                  height: 140,
                  decoration: BoxDecoration(
                    color: tokens.subtle,
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                error: (err, _) => Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: tokens.expenseContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Gagal memuat ringkasan: ${formatUserError(err)}',
                    style: textTheme.bodyMedium?.copyWith(
                      color: tokens.expense,
                    ),
                  ),
                ),
                data: (report) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ArthaFadeSlide(
                      child: _HeroInsightStatusCard(report: report),
                    ),
                    const SizedBox(height: 12),
                    ArthaFadeSlide(
                      delay: const Duration(milliseconds: 40),
                      child: _MetricsRow(report: report),
                    ),
                    const SizedBox(height: 12),
                    ArthaFadeSlide(
                      delay: const Duration(milliseconds: 80),
                      child: _TopCategoriesCard(
                        categories: report.topCategories,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ArthaFadeSlide(
                      delay: const Duration(milliseconds: 120),
                      child: _ContextSummaryStrip(report: report),
                    ),
                    const SizedBox(height: 16),
                    ArthaFadeSlide(
                      delay: const Duration(milliseconds: 160),
                      child: _AiSummaryCard(
                        isByokReady: aiSettings?.isReady ?? false,
                        storedInsight: storedAiAsync.value,
                        currentFingerprint: report.dataFingerprint,
                        isGenerating: _isGenerating,
                        onOpenSettings: () =>
                            Navigator.of(context, rootNavigator: true).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const AiSettingsScreen(),
                              ),
                            ),
                        onGenerate: _handleGenerateAiSummary,
                      ),
                    ),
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

(Color bg, Color fg) insightStatusColors(
  InsightHealthStatus status,
  ArthaColors tokens,
) {
  return switch (status) {
    InsightHealthStatus.frugal => (tokens.tealSurface, tokens.onTeal),
    InsightHealthStatus.tight => (tokens.mustard, tokens.onAccent),
    InsightHealthStatus.overspending => (tokens.coral, tokens.onAccent),
    InsightHealthStatus.noData => (tokens.subtle, tokens.textPrimary),
  };
}

class _HeroInsightStatusCard extends StatelessWidget {
  final PeriodInsightReport report;

  const _HeroInsightStatusCard({required this.report});

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final (bg, fg) = insightStatusColors(report.status, tokens);
    final secondaryFg = report.status == InsightHealthStatus.noData
        ? tokens.textSecondary
        : fg;

    final String savingsText;
    if (report.savingsRatePercent != null) {
      savingsText = '${report.savingsRatePercent!.toStringAsFixed(1)}%';
    } else if (report.totalExpense > 0) {
      savingsText = '0.0%';
    } else {
      savingsText = '-';
    }

    final String summarySentence;
    if (report.status == InsightHealthStatus.noData) {
      summarySentence =
          'Catat pemasukan atau pengeluaran biar ringkasan bulan ini mulai kelihatan.';
    } else if (report.netCashflow >= 0) {
      summarySentence =
          'Uangmu masih sisa ${formatRupiah(report.netCashflow, forcePlusSign: true)} bulan ini.';
    } else {
      summarySentence =
          'Pengeluaranmu lebih besar ${formatRupiah(report.netCashflow.abs())} dari pemasukan bulan ini.';
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Status Keuangan',
            style: textTheme.labelMedium?.copyWith(color: secondaryFg),
          ),
          const SizedBox(height: 4),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              Text(
                report.status.label,
                style: textTheme.headlineSmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: fg.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Rasio tabungan $savingsText',
                  style: textTheme.labelSmall?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w700,
                    fontFeatures: amountFontFeatures,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            summarySentence,
            style: textTheme.bodyMedium?.copyWith(
              color: fg,
              fontFeatures: amountFontFeatures,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricsRow extends StatelessWidget {
  final PeriodInsightReport report;

  const _MetricsRow({required this.report});

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    String momValue = 'Belum ada';
    String momSub = 'Bulan lalu belum ada catatan';
    Color momColor = tokens.textPrimary;

    final deltaPct = report.expenseDeltaPercent;
    final deltaAmt = report.expenseDeltaAmount;
    if (deltaPct != null) {
      final sign = deltaPct > 0 ? '+' : '';
      momValue = '$sign${deltaPct.toStringAsFixed(0)}%';
      momSub = deltaAmt != null
          ? '${formatRupiah(deltaAmt, forcePlusSign: deltaAmt > 0)} vs bulan lalu'
          : 'vs bulan lalu';
      momColor = deltaPct > 0 ? tokens.expense : tokens.income;
    } else if (deltaAmt != null && report.previousPeriodExpense == 0) {
      momValue = formatRupiah(deltaAmt, forcePlusSign: deltaAmt > 0);
      momSub = 'Bulan lalu Rp 0';
    }

    final prevAvg = report.previousDailyAverageExpense;
    final burnSub = prevAvg != null
        ? 'Bulan lalu ${formatRupiah(prevAvg)}/hari'
        : 'Rata-rata keluar/hari';

    Widget buildCard({
      required String title,
      required Widget valueWidget,
      required String subtitle,
    }) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tokens.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: tokens.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelMedium?.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: valueWidget,
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelSmall?.copyWith(
                  color: tokens.textSecondary,
                  fontFeatures: amountFontFeatures,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildCard(
          title: 'Perbandingan MoM',
          valueWidget: Text(
            momValue,
            maxLines: 1,
            style: textTheme.titleMedium?.copyWith(
              color: momColor,
              fontWeight: FontWeight.w700,
              fontFeatures: amountFontFeatures,
            ),
          ),
          subtitle: momSub,
        ),
        const SizedBox(width: 12),
        buildCard(
          title: 'Rata-rata Harian',
          valueWidget: ArthaAnimatedRupiah(
            amount: report.dailyAverageExpense,
            maxLines: 1,
            style: textTheme.titleMedium?.copyWith(
              color: tokens.textPrimary,
              fontWeight: FontWeight.w700,
              fontFeatures: amountFontFeatures,
            ),
          ),
          subtitle: burnSub,
        ),
      ],
    );
  }
}

class _TopCategoriesCard extends StatelessWidget {
  final List<CategoryConcentration> categories;

  const _TopCategoriesCard({required this.categories});

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '3 Kategori Terbesar',
            style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          if (categories.isEmpty)
            Text(
              'Belum ada pengeluaran bulan ini.',
              style: textTheme.bodyMedium?.copyWith(color: tokens.textSecondary),
            )
          else
            for (var i = 0; i < categories.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              _CategoryBarRow(item: categories[i]),
            ],
        ],
      ),
    );
  }
}

class _CategoryBarRow extends StatelessWidget {
  final CategoryConcentration item;

  const _CategoryBarRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final ratio = (item.sharePercent / 100).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                item.categoryName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${item.sharePercent.toStringAsFixed(0)}%',
              style: textTheme.labelMedium?.copyWith(
                color: tokens.textSecondary,
                fontWeight: FontWeight.w600,
                fontFeatures: amountFontFeatures,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ArthaAnimatedBar(
          value: ratio,
          color: tokens.coral,
          trackColor: tokens.subtle,
          height: 6,
        ),
        const SizedBox(height: 4),
        ArthaAnimatedRupiah(
          amount: item.amount,
          style: textTheme.labelSmall?.copyWith(
            color: tokens.textSecondary,
            fontFeatures: amountFontFeatures,
          ),
        ),
      ],
    );
  }
}

class _ContextSummaryStrip extends StatelessWidget {
  final PeriodInsightReport report;

  const _ContextSummaryStrip({required this.report});

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final largest = report.largestExpense;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.subtle,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Transaksi Terbesar',
            style: textTheme.labelMedium?.copyWith(
              color: tokens.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            largest != null
                ? '${largest.categoryName}${largest.note.isNotEmpty ? ' • ${largest.note}' : ''} (${formatRupiah(largest.amount)})'
                : 'Belum ada pengeluaran bulan ini.',
            style: textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: amountFontFeatures,
            ),
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: tokens.borderSubtle),
          const SizedBox(height: 10),
          Text(
            'Konteks Budget & Utang',
            style: textTheme.labelMedium?.copyWith(
              color: tokens.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Budget: ${report.overBudgetCount} lewat • ${report.warningBudgetCount} mepet • ${report.safeBudgetCount} aman',
            style: textTheme.bodyMedium?.copyWith(
              fontFeatures: amountFontFeatures,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Utang aktif ${formatRupiah(report.activePayableRemaining)} • Piutang ${formatRupiah(report.activeReceivableRemaining)}',
            style: textTheme.labelMedium?.copyWith(
              color: tokens.textSecondary,
              fontFeatures: amountFontFeatures,
            ),
          ),
        ],
      ),
    );
  }
}

class _AiSummaryCard extends StatelessWidget {
  final bool isByokReady;
  final AiMonthlyInsight? storedInsight;
  final String currentFingerprint;
  final bool isGenerating;
  final VoidCallback onOpenSettings;
  final VoidCallback onGenerate;

  const _AiSummaryCard({
    required this.isByokReady,
    required this.storedInsight,
    required this.currentFingerprint,
    required this.isGenerating,
    required this.onOpenSettings,
    required this.onGenerate,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final hasStored = storedInsight != null;
    final isStale =
        hasStored && storedInsight!.dataFingerprint != currentFingerprint;

    final innerContent = Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome_outlined,
                size: 20,
                color: tokens.textPrimary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Ringkasan Laporan AI',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (hasStored) ...[
            if (isStale) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: tokens.warningContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Ada transaksi baru sejak ringkasan ini dibuat',
                  style: textTheme.labelMedium?.copyWith(
                    color: tokens.warning,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            Text(
              storedInsight!.summaryText,
              style: textTheme.bodyMedium?.copyWith(
                color: tokens.textPrimary,
                fontFeatures: amountFontFeatures,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  '${storedInsight!.providerLabel} • ${formatIndonesianShortDate(DateTime.fromMillisecondsSinceEpoch(storedInsight!.generatedAt))}',
                  style: textTheme.labelSmall?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
                if (isByokReady)
                  TextButton(
                    key: const Key('insight_refresh_ai_button'),
                    onPressed: isGenerating ? null : onGenerate,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 44),
                      foregroundColor: tokens.income,
                    ),
                    child: Text(isGenerating ? 'Lagi memperbarui...' : 'Perbarui'),
                  ),
              ],
            ),
          ] else if (!isByokReady) ...[
            Text(
              'Opsional. Pakai API key kamu sendiri buat bikin ringkasan bulanan.',
              style: textTheme.bodyMedium?.copyWith(color: tokens.textSecondary),
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('insight_open_byok_button'),
              onPressed: onOpenSettings,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                backgroundColor: tokens.subtle,
                foregroundColor: tokens.textPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: const Text('Atur API Key (BYOK)'),
            ),
          ] else ...[
            Text(
              'Cuma angka ringkasan bulan ini yang dikirim ke layanan AI pilihanmu.',
              style: textTheme.bodyMedium?.copyWith(color: tokens.textSecondary),
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('insight_generate_ai_button'),
              onPressed: isGenerating ? null : onGenerate,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                backgroundColor: tokens.actionPrimary,
                foregroundColor: tokens.actionOnPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: isGenerating
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: tokens.actionOnPrimary,
                      ),
                    )
                  : const Text('Buat Analisis AI'),
            ),
          ],
        ],
      ),
    );

    if (hasStored) {
      return Container(
        decoration: BoxDecoration(
          color: tokens.card,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: tokens.borderSubtle),
        ),
        child: innerContent,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(24),
      ),
      child: CustomPaint(
        painter: ArthaDashedBorderPainter(
          color: tokens.borderStrong,
          radius: 24,
        ),
        child: innerContent,
      ),
    );
  }
}
