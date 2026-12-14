import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../data/database/daos/debt_dao.dart';
import '../../providers/debt_providers.dart';
import '../transactions/transactions_screen.dart';
import 'debt_payment_sheet.dart';

Future<bool> confirmMarkDebtClosed(
  BuildContext dialogContext,
  BuildContext feedbackContext,
  WidgetRef ref,
  DebtWithProgress item,
) async {
  final confirmed = await showDialog<bool>(
    context: dialogContext,
    builder: (dialogCtx) => AlertDialog(
      title: const Text('Tandai Lunas?'),
      content: Text(
        'Tandai catatan "${item.debt.partyName}" sebagai lunas tanpa mencatat pembayaran tambahan?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogCtx).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogCtx).pop(true),
          child: const Text('Tandai Lunas'),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;
  await ref.read(debtDaoProvider).markDebtClosed(item.debt.id);
  if (feedbackContext.mounted) {
    ScaffoldMessenger.of(feedbackContext).showSnackBar(
      SnackBar(
        content: Text('Catatan "${item.debt.partyName}" ditandai lunas.'),
      ),
    );
  }
  return true;
}

Future<bool> confirmDeleteOrArchiveDebt(
  BuildContext dialogContext,
  BuildContext feedbackContext,
  WidgetRef ref,
  DebtWithProgress item,
) async {
  final tokens = dialogContext.arthaColors;
  final confirmed = await showDialog<bool>(
    context: dialogContext,
    builder: (dialogCtx) => AlertDialog(
      title: Text('Hapus ${item.debt.partyName}?'),
      content: const Text(
        'Catatan tanpa transaksi akan dihapus permanen. Catatan yang sudah memiliki pencairan atau cicilan akan diarsipkan agar saldo dompet tetap akurat.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogCtx).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: tokens.expense,
            foregroundColor: tokens.card,
          ),
          onPressed: () => Navigator.of(dialogCtx).pop(true),
          child: const Text('Lanjutkan'),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;
  final deleted = await ref
      .read(debtDaoProvider)
      .deleteOrArchiveDebt(item.debt.id);
  if (feedbackContext.mounted) {
    ScaffoldMessenger.of(feedbackContext).showSnackBar(
      SnackBar(
        content: Text(
          deleted
              ? 'Catatan "${item.debt.partyName}" dihapus.'
              : 'Catatan "${item.debt.partyName}" diarsipkan untuk menjaga histori.',
        ),
      ),
    );
  }
  return true;
}

Future<void> showDebtDetailSheet(
  BuildContext context,
  DebtWithProgress item,
) async {
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => DebtDetailSheet(item: item),
  );
}

class DebtDetailSheet extends ConsumerWidget {
  final DebtWithProgress item;

  const DebtDetailSheet({super.key, required this.item});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final allDebts = ref.watch(debtsWithProgressProvider(const DebtFilter()));
    final liveItem =
        allDebts.value
            ?.where((d) => d.debt.id == item.debt.id)
            .firstOrNull ??
        item;
    final debt = liveItem.debt;
    final isPayable = debt.direction == 'payable';
    final badgeBg = isPayable ? tokens.expenseContainer : tokens.incomeContainer;
    final badgeFg = isPayable ? tokens.expense : tokens.income;
    final txAsync = ref.watch(debtTransactionsProvider(debt.id));

    return DraggableScrollableSheet(
      initialChildSize: 0.74,
      minChildSize: 0.5,
      maxChildSize: 0.92,
      expand: false,
      builder: (sheetCtx, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: tokens.canvas,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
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
              const SizedBox(height: 14),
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
                      isPayable ? 'Utang' : 'Piutang',
                      style: textTheme.labelSmall?.copyWith(
                        color: badgeFg,
                        fontWeight: FontWeight.w700,
                      ),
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
                      liveItem.isSettled ? 'Lunas' : 'Aktif',
                      style: textTheme.labelSmall?.copyWith(
                        color: liveItem.isSettled
                            ? tokens.income
                            : tokens.textSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(sheetCtx).pop(),
                    icon: const Icon(Icons.close_rounded),
                    tooltip: 'Tutup',
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(debt.partyName, style: textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(
                formatRupiah(liveItem.effectiveRemaining),
                style: textTheme.displayMedium?.copyWith(
                  color: liveItem.isSettled ? tokens.income : tokens.textPrimary,
                  fontFeatures: amountFontFeatures,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Terbayar ${formatRupiah(liveItem.paidAmount)} dari ${formatRupiah(debt.totalAmount)}',
                style: textTheme.labelMedium?.copyWith(
                  fontFeatures: amountFontFeatures,
                ),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: liveItem.progressRatio,
                  minHeight: 8,
                  backgroundColor: tokens.subtle,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    isPayable ? tokens.coral : tokens.income,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: tokens.card,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: tokens.borderSubtle),
                ),
                child: Column(
                  children: [
                    if (debt.installmentCount != null) ...[
                      _InfoRow(
                        label: 'Cicilan',
                        value:
                            '${liveItem.paidInstallments}/${debt.installmentCount} kali',
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (debt.dueDate != null) ...[
                      _InfoRow(
                        label: 'Jatuh Tempo',
                        value: formatIndonesianShortDate(
                          DateTime.fromMillisecondsSinceEpoch(debt.dueDate!),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    _InfoRow(
                      label: 'Efek Budget',
                      value: debt.paymentCountsAsExpense
                          ? 'Cicilan dihitung pengeluaran'
                          : 'Netral terhadap budget',
                    ),
                    if (debt.note != null && debt.note!.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _InfoRow(label: 'Catatan', value: debt.note!.trim()),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (!liveItem.isSettled) ...[
                    FilledButton.icon(
                      onPressed: () => showDebtPaymentSheet(context, liveItem),
                      icon: const Icon(Icons.payments_rounded, size: 18),
                      label: Text(isPayable ? 'Bayar' : 'Terima'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final closed = await confirmMarkDebtClosed(
                          sheetCtx,
                          context,
                          ref,
                          liveItem,
                        );
                        if (closed && sheetCtx.mounted) {
                          Navigator.of(sheetCtx).pop();
                        }
                      },
                      icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                      label: const Text('Tandai Lunas'),
                    ),
                  ],
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: tokens.expense,
                      side: BorderSide(color: tokens.expense),
                    ),
                    onPressed: () async {
                      final done = await confirmDeleteOrArchiveDebt(
                        sheetCtx,
                        context,
                        ref,
                        liveItem,
                      );
                      if (done && sheetCtx.mounted) {
                        Navigator.of(sheetCtx).pop();
                      }
                    },
                    icon: const Icon(Icons.delete_rounded, size: 18),
                    label: const Text('Hapus / Arsipkan'),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text('Riwayat Pencairan & Cicilan', style: textTheme.titleMedium),
              const SizedBox(height: 8),
              txAsync.when(
                loading: () => Container(
                  height: 84,
                  decoration: BoxDecoration(
                    color: tokens.subtle,
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                error: (err, _) => Text('Gagal memuat riwayat: $err'),
                data: (txs) {
                  if (txs.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: tokens.card,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: tokens.borderSubtle),
                      ),
                      child: Text(
                        'Belum ada transaksi pembayaran atau pencairan tercatat.',
                        style: textTheme.bodySmall,
                      ),
                    );
                  }
                  return Container(
                    decoration: BoxDecoration(
                      color: tokens.card,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: tokens.borderSubtle),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < txs.length; i++) ...[
                          ArthaTxRow(
                            detail: txs[i],
                            onTap: () => showTransactionDetailSheet(
                              context,
                              ref,
                              txs[i],
                            ),
                          ),
                          if (i < txs.length - 1)
                            Divider(height: 1, color: tokens.borderSubtle),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 100,
          child: Text(label, style: textTheme.labelMedium),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
