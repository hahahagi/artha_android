import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/artha_error.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/artha_toast.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../data/database/app_database.dart';
import '../../data/database/daos/wallet_dao.dart';
import '../../data/notifications/notification_models.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/database_providers.dart';

Future<void> showPendingVerifySheet(
  BuildContext context, {
  required PendingTransaction item,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => PendingVerifySheet(item: item),
  );
}

class PendingVerifySheet extends ConsumerStatefulWidget {
  final PendingTransaction item;

  const PendingVerifySheet({super.key, required this.item});

  @override
  ConsumerState<PendingVerifySheet> createState() => _PendingVerifySheetState();
}

class _PendingVerifySheetState extends ConsumerState<PendingVerifySheet> {
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;

  late String _mode;
  late DateTime _selectedDate;
  int? _sourceWalletId;
  int? _destinationWalletId;
  int? _categoryId;
  String? _errorMessage;
  bool _isSaving = false;
  bool _isDialogOpen = false;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _mode = item.type;
    _selectedDate = DateTime.fromMillisecondsSinceEpoch(item.occurredAt);
    _sourceWalletId = item.suggestedWalletId;
    _categoryId = item.suggestedCategoryId;
    _amountController = TextEditingController(
      text: formatRupiah(item.amount, withSymbol: false),
    );
    _noteController = TextEditingController(text: item.note);
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final wallets =
        ref.watch(activeWalletsProvider).value ?? const <WalletWithBalance>[];
    final categories =
        ref
            .watch(
              _mode == 'income'
                  ? activeIncomeCategoriesProvider
                  : activeExpenseCategoriesProvider,
            )
            .value ??
        const <Category>[];

    _ensureDefaults(wallets, categories);

    final sourceLabel = widget.item.source == 'recurring'
        ? 'Rutin'
        : resolveFinancialAppName(widget.item.sourceAppPackage);
    final sourceDetail =
        (widget.item.rawText != null && widget.item.rawText!.trim().isNotEmpty)
        ? widget.item.rawText!.trim()
        : widget.item.note;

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
                    children: [
                      Expanded(
                        child: Text(
                          'Tinjau Transaksi',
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
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.subtle,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    sourceDetail.isNotEmpty
                        ? '$sourceLabel • $sourceDetail'
                        : sourceLabel,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelMedium?.copyWith(
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _VerifyModeSegmented(
                  mode: _mode,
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
                          key: const Key('pending_amount_field'),
                          controller: _amountController,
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
                if (_mode == 'transfer')
                  _buildTransferWalletsSection(wallets, tokens, textTheme)
                else ...[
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
                          key: const Key('pending_note_field'),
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
                    key: const Key('pending_approve_button'),
                    style: FilledButton.styleFrom(
                      backgroundColor: tokens.actionPrimary,
                      foregroundColor: tokens.actionOnPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    onPressed: _isSaving ? null : _approve,
                    child: Text(
                      _isSaving ? 'Menyimpan...' : 'Setujui & Catat',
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
              label: Text(cat.name),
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
              child: _PendingTransferWalletBox(
                key: const Key('pending_source_wallet_box'),
                prefix: 'Dari',
                wallet: fromWallet?.wallet,
                balance: fromWallet?.currentBalance,
                onTap: wallets.isEmpty
                    ? null
                    : () => _pickTransferWallet(
                        isSource: true,
                        wallets: wallets,
                      ),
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
              child: _PendingTransferWalletBox(
                key: const Key('pending_dest_wallet_box'),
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
                              style: Theme.of(ctx).textTheme.titleSmall
                                  ?.copyWith(fontFeatures: amountFontFeatures),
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

  Future<void> _approve() async {
    if (_isSaving) return;
    final amount = parseRupiahInput(_amountController.text);
    if (amount <= 0) {
      setState(() => _errorMessage = 'Nominal harus lebih dari Rp 0.');
      return;
    }
    final sourceId = _sourceWalletId;
    if (sourceId == null) {
      setState(() => _errorMessage = 'Pilih dompet terlebih dahulu.');
      return;
    }
    if (_mode == 'transfer') {
      final destId = _destinationWalletId;
      if (destId == null || destId == sourceId) {
        setState(
          () => _errorMessage = 'Dompet asal dan tujuan harus berbeda.',
        );
        return;
      }
    } else if (_categoryId == null) {
      setState(() => _errorMessage = 'Pilih kategori terlebih dahulu.');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      await ref.read(appDatabaseProvider).pendingInboxDao.approvePendingItem(
        widget.item.id,
        type: _mode,
        walletId: sourceId,
        targetWalletId: _mode == 'transfer' ? _destinationWalletId : null,
        categoryId: _mode == 'transfer' ? null : _categoryId,
        amount: amount,
        note: _noteController.text,
        occurredAt: _selectedDate,
      );
      if (!mounted) return;
      showArthaToast(
        context,
        _mode == 'transfer'
            ? 'Transfer berhasil dicatat.'
            : 'Transaksi berhasil dicatat.',
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = formatUserError(e);
        _isSaving = false;
      });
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

class _VerifyModeSegmented extends StatelessWidget {
  final String mode;
  final ValueChanged<String> onChanged;

  const _VerifyModeSegmented({required this.mode, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    Widget buildTab(String value, String label) {
      final isActive = mode == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(value),
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: isActive ? tokens.actionPrimary : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: textTheme.labelMedium?.copyWith(
                  color: isActive
                      ? tokens.actionOnPrimary
                      : tokens.textSecondary,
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
          buildTab('expense', 'Pengeluaran'),
          const SizedBox(width: 4),
          buildTab('income', 'Pemasukan'),
          const SizedBox(width: 4),
          buildTab('transfer', 'Transfer'),
        ],
      ),
    );
  }
}

class _PendingTransferWalletBox extends StatelessWidget {
  final String prefix;
  final Wallet? wallet;
  final int? balance;
  final VoidCallback? onTap;

  const _PendingTransferWalletBox({
    super.key,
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
              '$prefix: ${wallet?.name ?? '-'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 2),
            Text(
              wallet != null && balance != null
                  ? formatRupiah(balance!)
                  : 'Pilih',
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
