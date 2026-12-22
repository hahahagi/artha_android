import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/artha_error.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/artha_toast.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../data/database/app_database.dart';
import '../../data/database/daos/transaction_dao.dart';
import '../../data/database/daos/wallet_dao.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/database_providers.dart';

class TransactionFormSheet extends ConsumerStatefulWidget {
  final TransactionDetail? existing;
  final int? initialWalletId;
  final String? initialMode;

  const TransactionFormSheet({
    super.key,
    this.existing,
    this.initialWalletId,
    this.initialMode,
  });

  @override
  ConsumerState<TransactionFormSheet> createState() =>
      _TransactionFormSheetState();
}

class _TransactionFormSheetState extends ConsumerState<TransactionFormSheet> {
  late final TextEditingController _amountController;
  late final TextEditingController _adminFeeController;
  late final TextEditingController _noteController;

  late String _mode;
  late DateTime _selectedDate;
  int? _sourceWalletId;
  int? _destinationWalletId;
  int? _categoryId;
  String? _errorMessage;
  bool _isSaving = false;
  bool _isDialogOpen = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      final tx = existing.transaction;
      _mode = tx.type;
      _selectedDate = DateTime.fromMillisecondsSinceEpoch(tx.transactionDate);
      _sourceWalletId = tx.walletId;
      _destinationWalletId = tx.destinationWalletId;
      _categoryId = tx.categoryId;
      _amountController = TextEditingController(
        text: formatRupiah(tx.amount, withSymbol: false),
      );
      final fee = existing.linkedAdminFee?.amount ?? 0;
      _adminFeeController = TextEditingController(
        text: fee > 0 ? formatRupiah(fee, withSymbol: false) : '',
      );
      _noteController = TextEditingController(text: tx.note ?? '');
    } else {
      final requestedMode = widget.initialMode;
      _mode = (requestedMode == 'income' ||
              requestedMode == 'expense' ||
              requestedMode == 'transfer')
          ? requestedMode!
          : 'expense';
      _selectedDate = DateTime.now();
      _sourceWalletId = widget.initialWalletId;
      _amountController = TextEditingController();
      _adminFeeController = TextEditingController();
      _noteController = TextEditingController();
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _adminFeeController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final walletsAsync = ref.watch(activeWalletsProvider);
    final categoriesAsync = ref.watch(
      _mode == 'income'
          ? activeIncomeCategoriesProvider
          : activeExpenseCategoriesProvider,
    );

    final activeWallets = walletsAsync.value ?? const <WalletWithBalance>[];
    final activeCategories = categoriesAsync.value ?? const <Category>[];

    final wallets = List<WalletWithBalance>.from(activeWallets);
    final categories = List<Category>.from(activeCategories);
    if (_isEditing) {
      final existingTx = widget.existing!;
      if (!wallets.any((w) => w.wallet.id == existingTx.wallet.id)) {
        wallets.add(
          WalletWithBalance(
            wallet: existingTx.wallet,
            currentBalance: existingTx.wallet.initialBalance,
          ),
        );
      }
      final destWallet = existingTx.destinationWallet;
      if (destWallet != null && !wallets.any((w) => w.wallet.id == destWallet.id)) {
        wallets.add(
          WalletWithBalance(
            wallet: destWallet,
            currentBalance: destWallet.initialBalance,
          ),
        );
      }
      final existingCat = existingTx.category;
      if (existingCat != null &&
          existingCat.type == _mode &&
          !categories.any((c) => c.id == existingCat.id)) {
        categories.add(existingCat);
      }
    }

    _ensureDefaults(wallets, categories);

    final ctaLabel = switch (_mode) {
      'income' => _isEditing ? 'Simpan Perubahan' : 'Simpan Pemasukan',
      'transfer' => _isEditing ? 'Simpan Perubahan' : 'Simpan Transfer',
      _ => _isEditing ? 'Simpan Perubahan' : 'Simpan Pengeluaran',
    };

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
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 10,
            bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
          ),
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
                      color: tokens.borderStrong,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          _isEditing ? 'Edit Transaksi' : 'Catat Transaksi',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium?.copyWith(fontSize: 18),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tutup',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                _ModeSegmentedControl(
                  mode: _mode,
                  lockedTransferEdit: _isEditing && widget.existing!.transaction.type == 'transfer',
                  lockedSingleEdit: _isEditing && widget.existing!.transaction.type != 'transfer',
                  onChanged: (nextMode) {
                    setState(() {
                      _mode = nextMode;
                      _categoryId = null;
                      _errorMessage = null;
                    });
                  },
                ),
                const SizedBox(height: 14),
                Container(
                  height: 76,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: tokens.card,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: tokens.borderStrong, width: 1.5),
                  ),
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: [
                      Text(
                        'Rp',
                        style: textTheme.titleMedium?.copyWith(
                          fontSize: 20,
                          color: tokens.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: const Key('tx_amount_field'),
                          controller: _amountController,
                          autofocus: !_isEditing,
                          keyboardType: TextInputType.number,
                          inputFormatters: const [RupiahInputFormatter()],
                          style: textTheme.displaySmall?.copyWith(
                            fontSize: 34,
                            height: 40 / 34,
                            fontFeatures: amountFontFeatures,
                          ),
                          decoration: InputDecoration(
                            hintText: '0',
                            hintStyle: textTheme.displaySmall?.copyWith(
                              fontSize: 34,
                              color: tokens.textSecondary.withValues(alpha: 0.45),
                            ),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (_mode == 'transfer') ...[
                  _buildTransferWalletsSection(wallets, tokens, textTheme),
                  const SizedBox(height: 12),
                  _buildAdminFeeField(tokens, textTheme),
                ] else ...[
                  _buildSingleWalletChips(wallets, tokens, textTheme),
                  const SizedBox(height: 12),
                  _buildCategoryChips(categories, tokens, textTheme),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    InkWell(
                      onTap: _pickDate,
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: tokens.card,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: tokens.borderSubtle),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.calendar_today_rounded,
                              size: 18,
                              color: tokens.textSecondary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${_selectedDate.day} ${_shortMonth(_selectedDate.month)}',
                              style: textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: tokens.card,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: tokens.borderSubtle),
                        ),
                        alignment: Alignment.centerLeft,
                        child: TextField(
                          key: const Key('tx_note_field'),
                          controller: _noteController,
                          style: textTheme.bodyMedium,
                          decoration: InputDecoration(
                            hintText: 'Catatan (opsional)',
                            hintStyle: textTheme.bodyMedium?.copyWith(
                              color: tokens.textSecondary,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _errorMessage!,
                    style: textTheme.labelMedium?.copyWith(
                      color: tokens.expense,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  height: 52,
                  child: FilledButton(
                    key: const Key('tx_save_button'),
                    style: FilledButton.styleFrom(
                      backgroundColor: tokens.actionPrimary,
                      foregroundColor: tokens.actionOnPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    onPressed: _isSaving ? null : () => _submit(wallets),
                    child: Text(
                      _isSaving ? 'Menyimpan...' : ctaLabel,
                      style: textTheme.titleSmall?.copyWith(
                        color: tokens.actionOnPrimary,
                      ),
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

  void _ensureDefaults(
    List<WalletWithBalance> wallets,
    List<Category> categories,
  ) {
    if (_isEditing) {
      return;
    }
    if (wallets.isNotEmpty) {
      final walletIds = wallets.map((w) => w.wallet.id).toSet();
      if (_sourceWalletId == null || !walletIds.contains(_sourceWalletId)) {
        _sourceWalletId = wallets.first.wallet.id;
      }
      if (_mode == 'transfer' && wallets.length >= 2) {
        if (_destinationWalletId == null ||
            !walletIds.contains(_destinationWalletId) ||
            _destinationWalletId == _sourceWalletId) {
          _destinationWalletId = wallets
              .firstWhere((w) => w.wallet.id != _sourceWalletId)
              .wallet
              .id;
        }
      }
    }
    if (_mode != 'transfer' && categories.isNotEmpty) {
      final catIds = categories.map((c) => c.id).toSet();
      if (_categoryId == null || !catIds.contains(_categoryId)) {
        _categoryId = categories.first.id;
      }
    }
  }

  Widget _buildSingleWalletChips(
    List<WalletWithBalance> wallets,
    ArthaColors tokens,
    TextTheme textTheme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Dompet', style: textTheme.labelMedium),
        const SizedBox(height: 6),
        if (wallets.isEmpty)
          Text(
            'Belum ada dompet aktif. Tambahkan di tab Dompet.',
            style: textTheme.labelMedium?.copyWith(color: tokens.expense),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: wallets.map((item) {
                final isSelected = item.wallet.id == _sourceWalletId;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: WalletBalanceChipLabel(
                      name: item.wallet.name,
                      balance: item.currentBalance,
                      isArchived: item.wallet.isArchived,
                      textColor: isSelected
                          ? tokens.onAccent
                          : tokens.textPrimary,
                    ),
                    selected: isSelected,
                    showCheckmark: false,
                    backgroundColor: tokens.subtle,
                    selectedColor: tokens.mustard,
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    onSelected: (_) {
                      setState(() {
                        _sourceWalletId = item.wallet.id;
                        _errorMessage = null;
                      });
                    },
                  ),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildCategoryChips(
    List<Category> categories,
    ArthaColors tokens,
    TextTheme textTheme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Kategori', style: textTheme.labelMedium),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: categories.map((cat) {
            final isSelected = cat.id == _categoryId;
            return ChoiceChip(
              label: Text(cat.isArchived ? '${cat.name} (Arsip)' : cat.name),
              selected: isSelected,
              showCheckmark: false,
              backgroundColor: tokens.subtle,
              selectedColor: tokens.coral,
              side: BorderSide.none,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
              labelStyle: textTheme.labelMedium?.copyWith(
                color: isSelected ? tokens.onAccent : tokens.textPrimary,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              ),
              onSelected: (_) {
                setState(() {
                  _categoryId = cat.id;
                  _errorMessage = null;
                });
              },
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildTransferWalletsSection(
    List<WalletWithBalance> wallets,
    ArthaColors tokens,
    TextTheme textTheme,
  ) {
    WalletWithBalance? findWallet(int? id) {
      for (final w in wallets) {
        if (w.wallet.id == id) return w;
      }
      return null;
    }

    final fromWallet = findWallet(_sourceWalletId);
    final toWallet = findWallet(_destinationWalletId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _TransferWalletBox(
                prefix: 'Dari',
                wallet: fromWallet?.wallet,
                balance: fromWallet?.currentBalance,
                onTap: wallets.isEmpty
                    ? null
                    : () => _pickTransferWallet(isSource: true, wallets: wallets),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: () {
                setState(() {
                  final prevSource = _sourceWalletId;
                  _sourceWalletId = _destinationWalletId;
                  _destinationWalletId = prevSource;
                  _errorMessage = null;
                });
              },
              borderRadius: BorderRadius.circular(999),
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tokens.mustard,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.swap_horiz_rounded,
                  size: 20,
                  color: tokens.onAccent,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _TransferWalletBox(
                prefix: 'Ke',
                wallet: toWallet?.wallet,
                balance: toWallet?.currentBalance,
                onTap: wallets.isEmpty
                    ? null
                    : () => _pickTransferWallet(
                        isSource: false,
                        wallets: wallets,
                      ),
              ),
            ),
          ],
        ),
        if (wallets.length < 2)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Minimal 2 dompet aktif diperlukan untuk transfer.',
              style: textTheme.labelMedium?.copyWith(color: tokens.expense),
            ),
          ),
      ],
    );
  }

  Widget _buildAdminFeeField(ArthaColors tokens, TextTheme textTheme) {
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: tokens.subtle,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Text(
            'Biaya Admin (opsional)',
            style: textTheme.bodyMedium?.copyWith(color: tokens.textSecondary),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              key: const Key('tx_admin_fee_field'),
              controller: _adminFeeController,
              textAlign: TextAlign.right,
              keyboardType: TextInputType.number,
              inputFormatters: const [RupiahInputFormatter()],
              style: textTheme.titleSmall?.copyWith(
                fontFeatures: amountFontFeatures,
              ),
              decoration: InputDecoration(
                prefixText: 'Rp ',
                prefixStyle: textTheme.titleSmall?.copyWith(
                  color: tokens.textSecondary,
                ),
                hintText: '0',
                hintStyle: textTheme.titleSmall?.copyWith(
                  color: tokens.textSecondary,
                ),
                border: InputBorder.none,
                isDense: true,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickTransferWallet({
    required bool isSource,
    required List<WalletWithBalance> wallets,
  }) async {
    if (_isDialogOpen || _isSaving) return;
    _isDialogOpen = true;
    int? chosen;
    try {
      chosen = await showModalBottomSheet<int>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        builder: (ctx) {
          final tokens = ctx.arthaColors;
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      isSource ? 'Pilih Dompet Asal' : 'Pilih Dompet Tujuan',
                      style: Theme.of(ctx).textTheme.titleMedium,
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: wallets.map((w) {
                          return ListTile(
                            leading: Icon(
                              resolveArthaIcon(w.wallet.iconName),
                              color: tokens.textPrimary,
                            ),
                            title: Text(
                              w.wallet.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(walletTypeDisplayLabel(w.wallet.type)),
                            trailing: Text(
                              formatRupiah(w.currentBalance),
                              softWrap: false,
                              style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                                fontFeatures: amountFontFeatures,
                              ),
                            ),
                            onTap: () => Navigator.of(ctx).pop(w.wallet.id),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    } finally {
      _isDialogOpen = false;
    }
    if (chosen == null || !mounted) return;
    setState(() {
      if (isSource) {
        _sourceWalletId = chosen;
      } else {
        _destinationWalletId = chosen;
      }
      _errorMessage = null;
    });
  }

  Future<void> _pickDate() async {
    if (_isDialogOpen || _isSaving) return;
    _isDialogOpen = true;
    DateTime? picked;
    try {
      picked = await showDatePicker(
        context: context,
        initialDate: _selectedDate,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
      );
    } finally {
      _isDialogOpen = false;
    }
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = DateTime(
          picked!.year,
          picked.month,
          picked.day,
          _selectedDate.hour,
          _selectedDate.minute,
        );
      });
    }
  }

  Future<void> _submit(List<WalletWithBalance> wallets) async {
    if (_isSaving) return;
    final amount = parseRupiahInput(_amountController.text);
    if (amount <= 0) {
      setState(() => _errorMessage = 'Nominal harus lebih dari Rp 0');
      return;
    }
    final sourceId = _sourceWalletId;
    if (sourceId == null) {
      setState(() => _errorMessage = 'Pilih dompet terlebih dahulu');
      return;
    }

    if (_mode == 'transfer') {
      final destId = _destinationWalletId;
      if (destId == null || destId == sourceId) {
        setState(
          () => _errorMessage = 'Dompet asal dan dompet tujuan harus berbeda',
        );
        return;
      }
    } else if (_categoryId == null) {
      setState(() => _errorMessage = 'Pilih kategori terlebih dahulu');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    final db = ref.read(appDatabaseProvider);
    final txDateMs = _selectedDate.millisecondsSinceEpoch;
    final note = _noteController.text;

    try {
      if (_mode == 'transfer') {
        final adminFee = parseRupiahInput(_adminFeeController.text);
        if (_isEditing) {
          await db.transactionDao.updateTransfer(
            widget.existing!.transaction.id,
            amount: amount,
            sourceWalletId: sourceId,
            destinationWalletId: _destinationWalletId!,
            adminFee: adminFee,
            transactionDate: txDateMs,
            note: note,
          );
        } else {
          await db.transactionDao.recordTransfer(
            amount: amount,
            sourceWalletId: sourceId,
            destinationWalletId: _destinationWalletId!,
            adminFee: adminFee,
            transactionDate: txDateMs,
            note: note,
          );
        }
      } else {
        if (_isEditing) {
          await db.transactionDao.updateSingleTransaction(
            widget.existing!.transaction.id,
            type: _mode,
            amount: amount,
            walletId: sourceId,
            categoryId: _categoryId!,
            transactionDate: txDateMs,
            note: note,
          );
        } else {
          await db.transactionDao.recordSingleTransaction(
            type: _mode,
            amount: amount,
            walletId: sourceId,
            categoryId: _categoryId!,
            transactionDate: txDateMs,
            note: note,
          );
        }
      }

      if (mounted) {
        final msg = _isEditing
            ? 'Transaksi berhasil diperbarui.'
            : (_mode == 'transfer'
                  ? 'Transfer berhasil dicatat.'
                  : 'Transaksi berhasil disimpan.');
        showArthaToast(context, msg);
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = formatUserError(e);
          _isSaving = false;
        });
      }
    }
  }

  String _shortMonth(int month) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    return months[month - 1];
  }
}

class _ModeSegmentedControl extends StatelessWidget {
  final String mode;
  final bool lockedTransferEdit;
  final bool lockedSingleEdit;
  final ValueChanged<String> onChanged;

  const _ModeSegmentedControl({
    required this.mode,
    required this.lockedTransferEdit,
    required this.lockedSingleEdit,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    Widget buildTab(String value, String label, {bool disabled = false}) {
      final isActive = mode == value;
      return Expanded(
        child: GestureDetector(
          onTap: disabled ? null : () => onChanged(value),
          child: Container(
            height: 36,
            decoration: BoxDecoration(
              color: isActive ? tokens.actionPrimary : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: textTheme.labelMedium?.copyWith(
                  color: isActive
                      ? tokens.actionOnPrimary
                      : (disabled
                          ? tokens.textSecondary.withValues(alpha: 0.4)
                          : tokens.textSecondary),
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: tokens.input,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          buildTab('expense', 'Pengeluaran', disabled: lockedTransferEdit),
          const SizedBox(width: 4),
          buildTab('income', 'Pemasukan', disabled: lockedTransferEdit),
          const SizedBox(width: 4),
          buildTab('transfer', 'Transfer', disabled: lockedSingleEdit),
        ],
      ),
    );
  }
}

class _TransferWalletBox extends StatelessWidget {
  final String prefix;
  final Wallet? wallet;
  final int? balance;
  final VoidCallback? onTap;

  const _TransferWalletBox({
    required this.prefix,
    required this.wallet,
    this.balance,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: tokens.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: tokens.borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$prefix: ${wallet == null ? '-' : (wallet!.isArchived ? '${wallet!.name} (Arsip)' : wallet!.name)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 2),
            Text(
              wallet != null && balance != null
                  ? formatRupiah(balance!)
                  : (wallet != null
                        ? walletTypeDisplayLabel(wallet!.type)
                        : 'Pilih'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(
                fontFeatures: amountFontFeatures,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
