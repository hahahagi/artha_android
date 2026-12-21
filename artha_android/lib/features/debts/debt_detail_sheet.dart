import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/artha_error.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/artha_toast.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../data/database/daos/debt_dao.dart';
import '../../providers/debt_providers.dart';
import '../transactions/transactions_screen.dart';
import 'debt_payment_sheet.dart';

bool _isDebtDetailSheetOpen = false;
bool _isDebtDialogActionBusy = false;

Future<bool> confirmMarkDebtClosed(
  BuildContext dialogContext,
  BuildContext feedbackContext,
  WidgetRef ref,
  DebtWithProgress item,
) async {
  if (_isDebtDialogActionBusy) return false;
  _isDebtDialogActionBusy = true;
  try {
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
      showArthaToast(
        feedbackContext,
        'Catatan "${item.debt.partyName}" ditandai lunas.',
      );
    }
    return true;
  } catch (e) {
    if (feedbackContext.mounted) {
      showArthaToast(
        feedbackContext,
        'Gagal menandai lunas: ${formatUserError(e)}',
        type: ArthaToastType.error,
      );
    }
    return false;
  } finally {
    _isDebtDialogActionBusy = false;
  }
}

Future<bool> confirmReopenDebt(
  BuildContext feedbackContext,
  WidgetRef ref,
  DebtWithProgress item,
) async {
  if (_isDebtDialogActionBusy) return false;
  _isDebtDialogActionBusy = true;
  try {
    await ref.read(debtDaoProvider).reopenDebt(item.debt.id);
    if (feedbackContext.mounted) {
      showArthaToast(
        feedbackContext,
        'Catatan "${item.debt.partyName}" dibuka kembali.',
      );
    }
    return true;
  } catch (e) {
    if (feedbackContext.mounted) {
      showArthaToast(
        feedbackContext,
        'Gagal membuka kembali catatan: ${formatUserError(e)}',
        type: ArthaToastType.error,
      );
    }
    return false;
  } finally {
    _isDebtDialogActionBusy = false;
  }
}

Future<bool> confirmArchiveDebt(
  BuildContext dialogContext,
  BuildContext feedbackContext,
  WidgetRef ref,
  DebtWithProgress item,
) async {
  if (_isDebtDialogActionBusy) return false;
  _isDebtDialogActionBusy = true;
  try {
    final tokens = dialogContext.arthaColors;
    final confirmed = await showDialog<bool>(
      context: dialogContext,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Arsipkan ${item.debt.partyName}?'),
        content: const Text(
          'Catatan akan dipindahkan ke tab Arsip dan dapat dipulihkan kapan saja. Saldo dompet dan riwayat transaksi tidak berubah.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: tokens.actionPrimary,
              foregroundColor: tokens.actionOnPrimary,
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Arsipkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return false;
    await ref.read(debtDaoProvider).archiveDebt(item.debt.id);
    if (feedbackContext.mounted) {
      showArthaToast(
        feedbackContext,
        'Catatan "${item.debt.partyName}" dipindahkan ke Arsip.',
      );
    }
    return true;
  } catch (e) {
    if (feedbackContext.mounted) {
      showArthaToast(
        feedbackContext,
        'Gagal mengarsipkan catatan: ${formatUserError(e)}',
        type: ArthaToastType.error,
      );
    }
    return false;
  } finally {
    _isDebtDialogActionBusy = false;
  }
}

Future<bool> confirmRestoreDebt(
  BuildContext feedbackContext,
  WidgetRef ref,
  DebtWithProgress item,
) async {
  if (_isDebtDialogActionBusy) return false;
  _isDebtDialogActionBusy = true;
  try {
    await ref.read(debtDaoProvider).restoreDebt(item.debt.id);
    if (feedbackContext.mounted) {
      showArthaToast(
        feedbackContext,
        'Catatan "${item.debt.partyName}" dipulihkan.',
      );
    }
    return true;
  } catch (e) {
    if (feedbackContext.mounted) {
      showArthaToast(
        feedbackContext,
        'Gagal memulihkan catatan: ${formatUserError(e)}',
        type: ArthaToastType.error,
      );
    }
    return false;
  } finally {
    _isDebtDialogActionBusy = false;
  }
}

Future<bool> confirmDeleteDebtPermanently(
  BuildContext dialogContext,
  BuildContext feedbackContext,
  WidgetRef ref,
  DebtWithProgress item,
) async {
  if (_isDebtDialogActionBusy) return false;
  _isDebtDialogActionBusy = true;
  try {
    final dao = ref.read(debtDaoProvider);
    final txCount = await dao.countDebtTransactions(item.debt.id);
    if (!dialogContext.mounted) return false;
    final tokens = dialogContext.arthaColors;
    final contentText = txCount > 0
        ? 'Menghapus permanen "${item.debt.partyName}" juga akan menghapus $txCount transaksi pencairan/cicilan terkait. Saldo dompet akan kembali berubah mengikuti penghapusan transaksi tersebut. Tindakan ini tidak dapat dibatalkan.'
        : 'Menghapus permanen "${item.debt.partyName}" akan menghapus catatan ini tanpa memengaruhi saldo dompet karena belum ada transaksi terkait. Tindakan ini tidak dapat dibatalkan.';

    final confirmed = await showDialog<bool>(
      context: dialogContext,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Hapus Permanen ${item.debt.partyName}?'),
        content: Text(contentText),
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
            child: const Text('Hapus Permanen'),
          ),
        ],
      ),
    );
    if (confirmed != true) return false;
    final deletedCount = await dao.deleteDebtPermanently(item.debt.id);
    if (feedbackContext.mounted) {
      showArthaToast(
        feedbackContext,
        deletedCount > 0
            ? 'Catatan "${item.debt.partyName}" dan $deletedCount transaksi terkait dihapus permanen.'
            : 'Catatan "${item.debt.partyName}" dihapus permanen.',
      );
    }
    return true;
  } catch (e) {
    if (feedbackContext.mounted) {
      showArthaToast(
        feedbackContext,
        'Gagal menghapus permanen: ${formatUserError(e)}',
        type: ArthaToastType.error,
      );
    }
    return false;
  } finally {
    _isDebtDialogActionBusy = false;
  }
}

Future<void> showDebtDetailSheet(
  BuildContext context,
  DebtWithProgress item,
) async {
  if (_isDebtDetailSheetOpen) return;
  _isDebtDetailSheetOpen = true;
  try {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DebtDetailSheet(item: item),
    );
  } finally {
    _isDebtDetailSheetOpen = false;
  }
}

class DebtDetailSheet extends ConsumerStatefulWidget {
  final DebtWithProgress item;

  const DebtDetailSheet({super.key, required this.item});

  @override
  ConsumerState<DebtDetailSheet> createState() => _DebtDetailSheetState();
}

class _DebtDetailSheetState extends ConsumerState<DebtDetailSheet> {
  bool _isSaving = false;

  @override
  void dispose() {
    _isDebtDetailSheetOpen = false;
    super.dispose();
  }

  Future<void> _runAction(Future<bool> Function() action) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      final shouldPop = await action();
      if (shouldPop && mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final debtAsync = ref.watch(debtByIdProvider(widget.item.debt.id));
    final liveItem = debtAsync.value ?? widget.item;
    final debt = liveItem.debt;
    final isPayable = debt.direction == 'payable';
    final isArchived = debt.isArchived;
    final badgeBg = isPayable ? tokens.expenseContainer : tokens.incomeContainer;
    final badgeFg = isPayable ? tokens.expense : tokens.income;
    final txAsync = ref.watch(debtTransactionsProvider(debt.id));

    final statusLabel = isArchived
        ? 'Arsip'
        : (liveItem.isSettled ? 'Lunas' : 'Aktif');
    final statusColor = isArchived
        ? tokens.textSecondary
        : (liveItem.isSettled ? tokens.income : tokens.textSecondary);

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
            padding: EdgeInsets.fromLTRB(
              16,
              12,
              16,
              24 + MediaQuery.paddingOf(sheetCtx).bottom,
            ),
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
                      statusLabel,
                      style: textTheme.labelSmall?.copyWith(
                        color: statusColor,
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
                  if (isArchived) ...[
                    FilledButton.icon(
                      onPressed: _isSaving
                          ? null
                          : () => _runAction(
                              () => confirmRestoreDebt(context, ref, liveItem),
                            ),
                      icon: const Icon(Icons.unarchive_rounded, size: 18),
                      label: const Text('Pulihkan'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: tokens.expense,
                        side: BorderSide(color: tokens.expense),
                      ),
                      onPressed: _isSaving
                          ? null
                          : () => _runAction(
                              () => confirmDeleteDebtPermanently(
                                sheetCtx,
                                context,
                                ref,
                                liveItem,
                              ),
                            ),
                      icon: const Icon(Icons.delete_forever_rounded, size: 18),
                      label: const Text('Hapus Permanen'),
                    ),
                  ] else ...[
                    if (!liveItem.isSettled) ...[
                      FilledButton.icon(
                        onPressed: _isSaving
                            ? null
                            : () => showDebtPaymentSheet(context, liveItem),
                        icon: const Icon(Icons.payments_rounded, size: 18),
                        label: Text(isPayable ? 'Bayar' : 'Terima'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _isSaving
                            ? null
                            : () => _runAction(
                                () => confirmMarkDebtClosed(
                                  sheetCtx,
                                  context,
                                  ref,
                                  liveItem,
                                ),
                              ),
                        icon: const Icon(
                          Icons.check_circle_outline_rounded,
                          size: 18,
                        ),
                        label: const Text('Tandai Lunas'),
                      ),
                    ] else if (debt.closedAt != null &&
                        liveItem.remainingAmount > 0) ...[
                      FilledButton.icon(
                        key: const Key('debt_reopen_button'),
                        onPressed: _isSaving
                            ? null
                            : () => _runAction(
                                () => confirmReopenDebt(context, ref, liveItem),
                              ),
                        icon: const Icon(Icons.replay_rounded, size: 18),
                        label: const Text('Buka Kembali'),
                      ),
                    ],
                    OutlinedButton.icon(
                      onPressed: _isSaving
                          ? null
                          : () => _runAction(
                              () => confirmArchiveDebt(
                                sheetCtx,
                                context,
                                ref,
                                liveItem,
                              ),
                            ),
                      icon: const Icon(Icons.archive_outlined, size: 18),
                      label: const Text('Arsipkan'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: tokens.expense,
                        side: BorderSide(color: tokens.expense),
                      ),
                      onPressed: _isSaving
                          ? null
                          : () => _runAction(
                              () => confirmDeleteDebtPermanently(
                                sheetCtx,
                                context,
                                ref,
                                liveItem,
                              ),
                            ),
                      icon: const Icon(Icons.delete_forever_rounded, size: 18),
                      label: const Text('Hapus Permanen'),
                    ),
                  ],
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
