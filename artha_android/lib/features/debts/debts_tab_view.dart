import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../data/database/daos/debt_dao.dart';
import '../../providers/debt_providers.dart';
import 'debt_card.dart';
import 'debt_detail_sheet.dart';
import 'debt_form_sheet.dart';
import 'debt_payment_sheet.dart';

class DebtsTabView extends ConsumerStatefulWidget {
  const DebtsTabView({super.key});

  @override
  ConsumerState<DebtsTabView> createState() => _DebtsTabViewState();
}

enum _DebtTabFilter { active, settled, archived }

class _DebtsTabViewState extends ConsumerState<DebtsTabView> {
  _DebtTabFilter _filter = _DebtTabFilter.active;

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final summaryAsync = ref.watch(activeDebtSummaryProvider);
    final debtsAsync = _filter == _DebtTabFilter.archived
        ? ref.watch(archivedDebtsWithProgressProvider)
        : ref.watch(
            debtsWithProgressProvider(
              DebtFilter(isSettled: _filter == _DebtTabFilter.settled),
            ),
          );

    final summary =
        summaryAsync.value ??
        const ActiveDebtSummary(
          totalPayableRemaining: 0,
          totalReceivableRemaining: 0,
          activePayableCount: 0,
          activeReceivableCount: 0,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _DebtSummaryCard(
                label: 'Total Utang',
                amount: summary.totalPayableRemaining,
                countText: '${summary.activePayableCount} aktif',
                accentColor: tokens.expense,
                containerColor: tokens.expenseContainer,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _DebtSummaryCard(
                label: 'Total Piutang',
                amount: summary.totalReceivableRemaining,
                countText: '${summary.activeReceivableCount} aktif',
                accentColor: tokens.income,
                containerColor: tokens.incomeContainer,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _DebtFilterChip(
              key: const Key('debt_filter_active'),
              label: 'Aktif',
              selected: _filter == _DebtTabFilter.active,
              onTap: () => setState(() => _filter = _DebtTabFilter.active),
            ),
            _DebtFilterChip(
              key: const Key('debt_filter_settled'),
              label: 'Lunas',
              selected: _filter == _DebtTabFilter.settled,
              onTap: () => setState(() => _filter = _DebtTabFilter.settled),
            ),
            _DebtFilterChip(
              key: const Key('debt_filter_archived'),
              label: 'Arsip',
              selected: _filter == _DebtTabFilter.archived,
              onTap: () => setState(() => _filter = _DebtTabFilter.archived),
            ),
          ],
        ),
        const SizedBox(height: 12),
        debtsAsync.when(
          loading: () => Container(
            height: 140,
            decoration: BoxDecoration(
              color: tokens.subtle,
              borderRadius: BorderRadius.circular(22),
            ),
          ),
          error: (err, _) => Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Gagal memuat utang: $err'),
          ),
          data: (items) {
            if (items.isEmpty) {
              return Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: tokens.card,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: tokens.borderSubtle),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      switch (_filter) {
                        _DebtTabFilter.settled =>
                          'Belum ada catatan utang atau piutang yang lunas.',
                        _DebtTabFilter.archived =>
                          'Belum ada catatan utang atau piutang yang diarsipkan.',
                        _DebtTabFilter.active =>
                          'Belum ada utang atau piutang aktif.',
                      },
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium,
                    ),
                    if (_filter == _DebtTabFilter.active) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => showDebtFormSheet(context),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Catat Utang / Piutang'),
                      ),
                    ],
                  ],
                ),
              );
            }

            return Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  DebtCard(
                    item: items[i],
                    onTap: () => showDebtDetailSheet(context, items[i]),
                    onPayTap:
                        items[i].isSettled || items[i].debt.isArchived
                        ? null
                        : () => showDebtPaymentSheet(context, items[i]),
                    onMarkClosed:
                        items[i].isSettled || items[i].debt.isArchived
                        ? null
                        : () => confirmMarkDebtClosed(
                            context,
                            context,
                            ref,
                            items[i],
                          ),
                    onDeleteOrArchive: items[i].debt.isArchived
                        ? () => confirmDeleteDebtPermanently(
                            context,
                            context,
                            ref,
                            items[i],
                          )
                        : () => confirmArchiveDebt(
                            context,
                            context,
                            ref,
                            items[i],
                          ),
                  ),
                  if (i < items.length - 1) const SizedBox(height: 12),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _DebtSummaryCard extends StatelessWidget {
  final String label;
  final int amount;
  final String countText;
  final Color accentColor;
  final Color containerColor;

  const _DebtSummaryCard({
    required this.label,
    required this.amount,
    required this.countText,
    required this.accentColor,
    required this.containerColor,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    return Container(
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
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelMedium,
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatRupiah(amount),
              softWrap: false,
              style: textTheme.titleMedium?.copyWith(
                color: accentColor,
                fontWeight: FontWeight.w700,
                fontFeatures: amountFontFeatures,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: containerColor,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              countText,
              style: textTheme.labelSmall?.copyWith(
                color: accentColor,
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

class _DebtFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _DebtFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    return Material(
      color: selected ? tokens.actionPrimary : tokens.subtle,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: selected ? tokens.actionOnPrimary : tokens.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
