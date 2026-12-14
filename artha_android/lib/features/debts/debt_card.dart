import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../data/database/daos/debt_dao.dart';

class DebtCard extends StatelessWidget {
  final DebtWithProgress item;
  final VoidCallback onTap;
  final VoidCallback? onPayTap;
  final VoidCallback? onMarkClosed;
  final VoidCallback? onDeleteOrArchive;

  const DebtCard({
    super.key,
    required this.item,
    required this.onTap,
    this.onPayTap,
    this.onMarkClosed,
    this.onDeleteOrArchive,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final debt = item.debt;
    final isPayable = debt.direction == 'payable';
    final badgeBg = isPayable ? tokens.expenseContainer : tokens.incomeContainer;
    final badgeFg = isPayable ? tokens.expense : tokens.income;
    final directionLabel = isPayable ? 'Utang' : 'Piutang';

    final dueDate = debt.dueDate != null
        ? DateTime.fromMillisecondsSinceEpoch(debt.dueDate!)
        : null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final isOverdue =
        dueDate != null &&
        !item.isSettled &&
        DateTime(dueDate.year, dueDate.month, dueDate.day).isBefore(today);

    final showProgress =
        debt.installmentCount != null ||
        (item.paidAmount > 0 && !item.isSettled);

    return Material(
      color: tokens.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: tokens.borderSubtle),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      directionLabel,
                      style: textTheme.labelSmall?.copyWith(
                        color: badgeFg,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (item.isSettled) ...[
                    const SizedBox(width: 6),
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
                        'Lunas',
                        style: textTheme.labelSmall?.copyWith(
                          color: tokens.textSecondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (onMarkClosed != null || onDeleteOrArchive != null)
                    PopupMenuButton<String>(
                      tooltip: 'Opsi catatan',
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.more_horiz_rounded,
                        size: 20,
                        color: tokens.textSecondary,
                      ),
                      onSelected: (value) {
                        if (value == 'close') {
                          onMarkClosed?.call();
                        } else if (value == 'delete') {
                          onDeleteOrArchive?.call();
                        }
                      },
                      itemBuilder: (_) => [
                        if (!item.isSettled && onMarkClosed != null)
                          const PopupMenuItem<String>(
                            value: 'close',
                            child: Text('Tandai Lunas'),
                          ),
                        if (onDeleteOrArchive != null)
                          const PopupMenuItem<String>(
                            value: 'delete',
                            child: Text('Hapus / Arsipkan'),
                          ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          debt.partyName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleSmall,
                        ),
                        if (dueDate != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Jatuh tempo ${formatIndonesianShortDate(dueDate)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              color: isOverdue
                                  ? tokens.expense
                                  : tokens.textSecondary,
                              fontWeight: isOverdue
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                            ),
                          ),
                        ] else if (debt.note != null &&
                            debt.note!.trim().isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            debt.note!.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            item.isSettled
                                ? formatRupiah(debt.totalAmount)
                                : formatRupiah(item.effectiveRemaining),
                            softWrap: false,
                            style: textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: item.isSettled
                                  ? tokens.income
                                  : tokens.textPrimary,
                              fontFeatures: amountFontFeatures,
                            ),
                          ),
                        ),
                        if (!item.isSettled && item.paidAmount > 0) ...[
                          const SizedBox(height: 2),
                          Text(
                            'dari ${formatRupiah(debt.totalAmount)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              fontFeatures: amountFontFeatures,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (showProgress) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: item.progressRatio,
                          minHeight: 6,
                          backgroundColor: tokens.subtle,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            isPayable ? tokens.coral : tokens.income,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      debt.installmentCount != null
                          ? '${item.paidInstallments}/${debt.installmentCount} cicilan'
                          : '${(item.progressRatio * 100).round()}%',
                      style: textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontFeatures: amountFontFeatures,
                      ),
                    ),
                  ],
                ),
              ],
              if (!item.isSettled && onPayTap != null) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        debt.paymentCountsAsExpense
                            ? 'Cicilan masuk pengeluaran'
                            : 'Netral terhadap budget',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall,
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: Key('debt_pay_button_${debt.id}'),
                      style: FilledButton.styleFrom(
                        backgroundColor: tokens.actionPrimary,
                        foregroundColor: tokens.actionOnPrimary,
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        shape: const StadiumBorder(),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: onPayTap,
                      child: Text(isPayable ? 'Bayar' : 'Terima'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
