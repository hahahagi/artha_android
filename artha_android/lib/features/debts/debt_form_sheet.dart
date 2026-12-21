import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/artha_error.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/artha_toast.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/debt_providers.dart';

bool _isDebtFormSheetOpen = false;

Future<void> showDebtFormSheet(BuildContext context) async {
  if (_isDebtFormSheetOpen) return;
  _isDebtFormSheetOpen = true;
  try {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const DebtFormSheet(),
    );
  } finally {
    _isDebtFormSheetOpen = false;
  }
}

class DebtFormSheet extends ConsumerStatefulWidget {
  const DebtFormSheet({super.key});

  @override
  ConsumerState<DebtFormSheet> createState() => _DebtFormSheetState();
}

class _DebtFormSheetState extends ConsumerState<DebtFormSheet> {
  final _partyController = TextEditingController();
  final _amountController = TextEditingController();
  final _customInstallmentController = TextEditingController();
  final _noteController = TextEditingController();

  String _direction = 'payable';
  int? _installmentCount;
  bool _isCustomInstallment = false;
  DateTime _transactionDate = DateTime.now();
  DateTime? _dueDate;
  bool _affectWalletNow = false;
  bool _affectWalletTouched = false;
  int? _selectedWalletId;
  bool _isSaving = false;
  String? _errorText;

  @override
  void dispose() {
    _partyController.dispose();
    _amountController.dispose();
    _customInstallmentController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _setDirection(String direction) {
    if (_direction == direction) return;
    setState(() {
      _direction = direction;
      if (!_affectWalletTouched) {
        _affectWalletNow = direction == 'receivable';
      }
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

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? now.add(const Duration(days: 30)),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _dueDate = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final wallets = ref.watch(activeWalletsProvider).value ?? const [];

    if (_selectedWalletId == null && wallets.isNotEmpty) {
      _selectedWalletId = wallets.first.wallet.id;
    }

    final isPayable = _direction == 'payable';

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
                    child: Text(
                      'Catat Utang / Piutang',
                      style: textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                    tooltip: 'Tutup',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: tokens.input,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _DirectionPill(
                        key: const Key('debt_dir_payable'),
                        label: 'Utang',
                        selected: isPayable,
                        selectedBg: tokens.expenseContainer,
                        selectedFg: tokens.expense,
                        onTap: () => _setDirection('payable'),
                      ),
                    ),
                    Expanded(
                      child: _DirectionPill(
                        key: const Key('debt_dir_receivable'),
                        label: 'Piutang',
                        selected: !isPayable,
                        selectedBg: tokens.incomeContainer,
                        selectedFg: tokens.income,
                        onTap: () => _setDirection('receivable'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isPayable
                    ? 'Saya memiliki kewajiban bayar ke pihak lain'
                    : 'Pihak lain berutang dan akan membayar ke saya',
                style: textTheme.labelSmall,
              ),
              const SizedBox(height: 14),
              Text('Nama Pihak', style: textTheme.labelMedium),
              const SizedBox(height: 6),
              TextField(
                key: const Key('debt_party_field'),
                controller: _partyController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  hintText: 'Contoh: SPayLater, Budi, Kredivo',
                ),
              ),
              const SizedBox(height: 14),
              Text('Nominal Total', style: textTheme.labelMedium),
              const SizedBox(height: 6),
              TextField(
                key: const Key('debt_amount_field'),
                controller: _amountController,
                keyboardType: TextInputType.number,
                inputFormatters: const [RupiahInputFormatter()],
                style: textTheme.titleMedium?.copyWith(
                  fontFeatures: amountFontFeatures,
                ),
                decoration: const InputDecoration(
                  prefixText: 'Rp ',
                  hintText: '0',
                ),
              ),
              const SizedBox(height: 14),
              Text('Skema Cicilan', style: textTheme.labelMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _InstallmentChip(
                    label: 'Penuh 1x',
                    selected: !_isCustomInstallment && _installmentCount == null,
                    onTap: () => setState(() {
                      _isCustomInstallment = false;
                      _installmentCount = null;
                    }),
                  ),
                  for (final count in const [3, 6, 12])
                    _InstallmentChip(
                      label: '${count}x',
                      selected:
                          !_isCustomInstallment && _installmentCount == count,
                      onTap: () => setState(() {
                        _isCustomInstallment = false;
                        _installmentCount = count;
                      }),
                    ),
                  _InstallmentChip(
                    label: 'Lainnya',
                    selected: _isCustomInstallment,
                    onTap: () => setState(() {
                      _isCustomInstallment = true;
                    }),
                  ),
                ],
              ),
              if (_isCustomInstallment) ...[
                const SizedBox(height: 10),
                TextField(
                  key: const Key('debt_installment_custom_field'),
                  controller: _customInstallmentController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Jumlah Cicilan (kali)',
                    hintText: 'Contoh: 4',
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Text('Jatuh Tempo (Opsional)', style: textTheme.labelMedium),
              const SizedBox(height: 6),
              Container(
                decoration: BoxDecoration(
                  color: tokens.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: tokens.borderSubtle),
                ),
                child: ListTile(
                  key: const Key('debt_due_date_button'),
                  dense: true,
                  leading: Icon(
                    Icons.event_rounded,
                    color: tokens.textSecondary,
                    size: 20,
                  ),
                  title: Text(
                    _dueDate != null
                        ? formatIndonesianShortDate(_dueDate!)
                        : 'Tanpa tanggal jatuh tempo',
                    style: textTheme.bodyMedium,
                  ),
                  trailing: _dueDate != null
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          tooltip: 'Hapus jatuh tempo',
                          onPressed: () => setState(() => _dueDate = null),
                        )
                      : Icon(
                          Icons.chevron_right_rounded,
                          color: tokens.textSecondary,
                        ),
                  onTap: _pickDueDate,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: tokens.subtle,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Pengaruhi saldo dompet sekarang?',
                                style: textTheme.titleSmall,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _affectWalletNow
                                    ? (isPayable
                                          ? 'Saldo dompet bertambah sekarang (utang tunai). Cicilan nanti netral budget.'
                                          : 'Saldo dompet berkurang sekarang karena uang dipinjamkan.')
                                    : (isPayable
                                          ? 'Saldo dompet tetap. Pembayaran cicilan nanti dihitung pengeluaran.'
                                          : 'Catat piutang tanpa memotong saldo dompet sekarang.'),
                                style: textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Switch(
                          key: const Key('debt_affect_wallet_switch'),
                          value: _affectWalletNow,
                          onChanged: (val) => setState(() {
                            _affectWalletNow = val;
                            _affectWalletTouched = true;
                          }),
                        ),
                      ],
                    ),
                    if (_affectWalletNow) ...[
                      const SizedBox(height: 10),
                      Text('Pilih Dompet', style: textTheme.labelMedium),
                      const SizedBox(height: 6),
                      if (wallets.isEmpty)
                        Text(
                          'Belum ada dompet aktif. Tambah dompet terlebih dahulu.',
                          style: textTheme.labelSmall?.copyWith(
                            color: tokens.expense,
                          ),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final w in wallets)
                              ChoiceChip(
                                label: Text(w.wallet.name),
                                selected: _selectedWalletId == w.wallet.id,
                                onSelected: (_) => setState(
                                  () => _selectedWalletId = w.wallet.id,
                                ),
                                selectedColor: tokens.mustard,
                                backgroundColor: tokens.card,
                                labelStyle: textTheme.labelMedium?.copyWith(
                                  color: _selectedWalletId == w.wallet.id
                                      ? tokens.onAccent
                                      : tokens.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                      const SizedBox(height: 12),
                      Text('Tanggal Transaksi', style: textTheme.labelMedium),
                      const SizedBox(height: 6),
                      Container(
                        decoration: BoxDecoration(
                          color: tokens.card,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: tokens.borderSubtle),
                        ),
                        child: ListTile(
                          key: const Key('debt_tx_date_button'),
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
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('debt_note_field'),
                controller: _noteController,
                decoration: InputDecoration(
                  labelText: 'Catatan (opsional)',
                  hintText: 'Contoh: Belanja rumah tangga / Pinjaman darurat',
                  errorText: _errorText,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('debt_save_button'),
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
                    : Text(isPayable ? 'Simpan Utang' : 'Simpan Piutang'),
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
    final partyName = _partyController.text.trim();
    if (partyName.isEmpty) {
      setState(() => _errorText = 'Nama pihak wajib diisi');
      return;
    }

    final totalAmount = parseRupiahInput(_amountController.text);
    if (totalAmount <= 0) {
      setState(() => _errorText = 'Nominal total harus lebih dari 0');
      return;
    }

    int? installmentCount = _installmentCount;
    if (_isCustomInstallment) {
      final parsed = int.tryParse(_customInstallmentController.text.trim());
      if (parsed == null || parsed < 1) {
        setState(() => _errorText = 'Jumlah cicilan minimal 1');
        return;
      }
      installmentCount = parsed;
    }

    if (_affectWalletNow && _selectedWalletId == null) {
      setState(() => _errorText = 'Pilih dompet untuk pencairan');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      await ref.read(debtDaoProvider).createDebt(
            direction: _direction,
            partyName: partyName,
            totalAmount: totalAmount,
            installmentCount: installmentCount,
            dueDate: _dueDate?.millisecondsSinceEpoch,
            affectWalletNow: _affectWalletNow,
            walletId: _affectWalletNow ? _selectedWalletId : null,
            transactionDate: _affectWalletNow
                ? _transactionDate.millisecondsSinceEpoch
                : null,
            note: _noteController.text.trim().isEmpty
                ? null
                : _noteController.text.trim(),
          );
      if (mounted) {
        showArthaToast(
          context,
          _direction == 'payable'
              ? 'Catatan utang berhasil disimpan.'
              : 'Catatan piutang berhasil disimpan.',
        );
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

class _DirectionPill extends StatelessWidget {
  final String label;
  final bool selected;
  final Color selectedBg;
  final Color selectedFg;
  final VoidCallback onTap;

  const _DirectionPill({
    super.key,
    required this.label,
    required this.selected,
    required this.selectedBg,
    required this.selectedFg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    return Material(
      color: selected ? selectedBg : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          height: 36,
          alignment: Alignment.center,
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: selected ? selectedFg : tokens.textSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _InstallmentChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _InstallmentChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: tokens.actionPrimary,
      backgroundColor: tokens.subtle,
      labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: selected ? tokens.actionOnPrimary : tokens.textPrimary,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}
