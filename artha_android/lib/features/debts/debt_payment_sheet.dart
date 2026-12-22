import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/artha_error.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/artha_toast.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../data/database/daos/debt_dao.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/debt_providers.dart';

bool _isDebtPaymentSheetOpen = false;

Future<void> showDebtPaymentSheet(
  BuildContext context,
  DebtWithProgress item,
) async {
  if (_isDebtPaymentSheetOpen) return;
  _isDebtPaymentSheetOpen = true;
  try {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DebtPaymentSheet(item: item),
    );
  } finally {
    _isDebtPaymentSheetOpen = false;
  }
}

class DebtPaymentSheet extends ConsumerStatefulWidget {
  final DebtWithProgress item;

  const DebtPaymentSheet({super.key, required this.item});

  @override
  ConsumerState<DebtPaymentSheet> createState() => _DebtPaymentSheetState();
}

class _DebtPaymentSheetState extends ConsumerState<DebtPaymentSheet> {
  late final TextEditingController _amountController;
  final _noteController = TextEditingController();
  late bool _isPartialMode;
  DateTime _transactionDate = DateTime.now();
  int? _selectedWalletId;
  int? _selectedCategoryId;
  bool _isSaving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final hasInstallments =
        widget.item.debt.installmentCount != null &&
        widget.item.debt.installmentCount! > 1;
    _isPartialMode = hasInstallments;
    final initialAmount = hasInstallments
        ? _suggestedInstallmentAmount(widget.item)
        : widget.item.effectiveRemaining;
    _amountController = TextEditingController(
      text: initialAmount > 0
          ? formatRupiah(initialAmount, withSymbol: false)
          : '',
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  int _suggestedInstallmentAmount(DebtWithProgress item) {
    final remaining = item.effectiveRemaining;
    final totalInstallments = item.debt.installmentCount;
    if (totalInstallments == null || totalInstallments <= 1) {
      return remaining;
    }
    final remainingInstallments = math.max(
      1,
      totalInstallments - item.paidInstallments,
    );
    return (remaining / remainingInstallments).ceil();
  }

  void _selectMode({required bool partial}) {
    final suggested = partial
        ? _suggestedInstallmentAmount(widget.item)
        : widget.item.effectiveRemaining;
    setState(() {
      _isPartialMode = partial;
      _amountController.text = suggested > 0
          ? formatRupiah(suggested, withSymbol: false)
          : '';
      _errorText = null;
    });
  }

  Future<void> _pickTransactionDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _transactionDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      final now = DateTime.now();
      setState(() {
        _transactionDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          now.hour,
          now.minute,
          now.second,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final debt = widget.item.debt;
    final isPayable = debt.direction == 'payable';
    final wallets = ref.watch(activeWalletsProvider).value ?? const [];
    final categories =
        ref.watch(activeExpenseCategoriesProvider).value ?? const [];

    if (_selectedWalletId == null && wallets.isNotEmpty) {
      _selectedWalletId = wallets.first.wallet.id;
    }
    if (debt.paymentCountsAsExpense &&
        _selectedCategoryId == null &&
        categories.isNotEmpty) {
      final defaultCat = categories
          .where((c) => c.name == 'Cicilan & Utang')
          .firstOrNull;
      _selectedCategoryId = defaultCat?.id ?? categories.first.id;
    }

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.94,
      ),
      decoration: BoxDecoration(
        color: tokens.canvas,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isPayable ? 'Catat Pembayaran' : 'Terima Pembayaran',
                          style: textTheme.titleLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${debt.partyName} • Sisa ${formatRupiah(widget.item.effectiveRemaining)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelMedium?.copyWith(
                            fontFeatures: amountFontFeatures,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                    tooltip: 'Tutup',
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _PayModeButton(
                      key: const Key('debt_pay_mode_full'),
                      label: 'Lunasi Penuh',
                      selected: !_isPartialMode,
                      onTap: () => _selectMode(partial: false),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _PayModeButton(
                      key: const Key('debt_pay_mode_partial'),
                      label: 'Cicil / Sebagian',
                      selected: _isPartialMode,
                      onTap: () => _selectMode(partial: true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text('Nominal Pembayaran', style: textTheme.labelMedium),
              const SizedBox(height: 6),
              TextField(
                key: const Key('debt_payment_amount_field'),
                controller: _amountController,
                keyboardType: TextInputType.number,
                inputFormatters: const [RupiahInputFormatter()],
                style: textTheme.titleMedium?.copyWith(
                  fontFeatures: amountFontFeatures,
                ),
                decoration: InputDecoration(
                  prefixText: 'Rp ',
                  hintText: '0',
                  errorText: _errorText,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                isPayable ? 'Bayar dari Dompet' : 'Masuk ke Dompet',
                style: textTheme.labelMedium,
              ),
              const SizedBox(height: 8),
              if (wallets.isEmpty)
                Text(
                  'Belum ada dompet aktif.',
                  style: textTheme.labelSmall?.copyWith(color: tokens.expense),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final w in wallets)
                      ChoiceChip(
                        key: Key('debt_pay_wallet_${w.wallet.id}'),
                        avatar: Icon(
                          resolveArthaIcon(w.wallet.iconName),
                          size: 16,
                          color: parseHexColor(w.wallet.colorHex),
                        ),
                        label: WalletBalanceChipLabel(
                          name: w.wallet.name,
                          balance: w.currentBalance,
                          hasAvatar: true,
                          textColor: _selectedWalletId == w.wallet.id
                              ? tokens.onAccent
                              : tokens.textPrimary,
                        ),
                        selected: _selectedWalletId == w.wallet.id,
                        onSelected: (_) =>
                            setState(() => _selectedWalletId = w.wallet.id),
                        selectedColor: tokens.mustard,
                        backgroundColor: tokens.subtle,
                      ),
                  ],
                ),
              if (debt.paymentCountsAsExpense) ...[
                const SizedBox(height: 14),
                Text('Kategori Pengeluaran', style: textTheme.labelMedium),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in categories)
                      ChoiceChip(
                        label: Text(c.name),
                        selected: _selectedCategoryId == c.id,
                        onSelected: (_) =>
                            setState(() => _selectedCategoryId = c.id),
                        selectedColor: tokens.coral,
                        backgroundColor: tokens.subtle,
                        labelStyle: textTheme.labelMedium?.copyWith(
                          color: _selectedCategoryId == c.id
                              ? tokens.onAccent
                              : tokens.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              Text('Tanggal Pembayaran', style: textTheme.labelMedium),
              const SizedBox(height: 6),
              Container(
                decoration: BoxDecoration(
                  color: tokens.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: tokens.borderSubtle),
                ),
                child: ListTile(
                  key: const Key('debt_payment_date_button'),
                  dense: true,
                  leading: Icon(
                    Icons.calendar_today_rounded,
                    color: tokens.textSecondary,
                    size: 18,
                  ),
                  title: Text(
                    formatIndonesianShortDate(_transactionDate),
                    style: textTheme.bodyMedium,
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: tokens.textSecondary,
                  ),
                  onTap: _pickTransactionDate,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('debt_payment_note_field'),
                controller: _noteController,
                decoration: const InputDecoration(
                  labelText: 'Catatan (opsional)',
                  hintText: 'Contoh: Cicilan ke-1',
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('debt_payment_save_button'),
                onPressed: _isSaving ? null : _save,
                child: _isSaving
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: tokens.actionOnPrimary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text('Menyimpan...'),
                        ],
                      )
                    : const Text('Catat Pembayaran'),
              ),
            ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (_isSaving) return;
    final amount = parseRupiahInput(_amountController.text);
    if (amount <= 0) {
      setState(() => _errorText = 'Nominal pembayaran harus lebih dari 0');
      return;
    }
    final remaining = widget.item.effectiveRemaining;
    if (amount > remaining) {
      setState(
        () => _errorText =
            'Nominal melebihi sisa maksimal (${formatRupiah(remaining)})',
      );
      return;
    }
    if (_selectedWalletId == null) {
      setState(() => _errorText = 'Pilih dompet terlebih dahulu');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      await ref.read(debtDaoProvider).recordDebtPayment(
            debtId: widget.item.debt.id,
            amount: amount,
            walletId: _selectedWalletId!,
            categoryId: widget.item.debt.paymentCountsAsExpense
                ? _selectedCategoryId
                : null,
            transactionDate: _transactionDate.millisecondsSinceEpoch,
            note: _noteController.text.trim().isEmpty
                ? null
                : _noteController.text.trim(),
          );
      if (mounted) {
        showArthaToast(context, 'Pembayaran berhasil dicatat.');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorText = formatUserError(e);
        });
      }
    }
  }
}

class _PayModeButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PayModeButton({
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
          height: 40,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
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
