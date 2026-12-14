import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../data/database/app_database.dart';
import '../../data/database/daos/wallet_dao.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/database_providers.dart';
import '../../providers/transaction_providers.dart';
import '../transactions/transaction_form_sheet.dart';
import '../transactions/transactions_screen.dart';
import 'settings_section.dart';

Future<void> showWalletFormSheet(
  BuildContext context, {
  Wallet? existing,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _WalletFormSheet(existing: existing),
  );
}

class WalletsTabView extends ConsumerWidget {
  const WalletsTabView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final walletsAsync = ref.watch(activeWalletsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Daftar Dompet',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleMedium,
              ),
            ),
            const SizedBox(width: 8),
            if (walletsAsync.value != null)
              Flexible(
                flex: 0,
                child: Text(
                  formatRupiah(
                    walletsAsync.value!.fold<int>(
                      0,
                      (sum, w) => sum + w.currentBalance,
                    ),
                  ),
                  maxLines: 1,
                  softWrap: false,
                  style: textTheme.labelLarge?.copyWith(
                    color: tokens.textSecondary,
                    fontFeatures: amountFontFeatures,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        walletsAsync.when(
          loading: () => Container(
            height: 160,
            decoration: BoxDecoration(
              color: tokens.subtle,
              borderRadius: BorderRadius.circular(22),
            ),
          ),
          error: (err, _) => Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Gagal memuat dompet: $err'),
          ),
          data: (wallets) {
            if (wallets.isEmpty) {
              return Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: tokens.card,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: tokens.borderSubtle),
                ),
                child: Text(
                  'Belum ada dompet aktif. Tap "+ Dompet" untuk menambahkan.',
                  style: textTheme.bodySmall,
                ),
              );
            }

            return Column(
              children: [
                for (var i = 0; i < wallets.length; i++) ...[
                  WalletCardTile(
                    item: wallets[i],
                    onTap: () => _openWalletDetailSheet(context, wallets[i]),
                  ),
                  if (i < wallets.length - 1) const SizedBox(height: 12),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        const SettingsSection(),
      ],
    );
  }

  Future<void> _openWalletDetailSheet(
    BuildContext context,
    WalletWithBalance item,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _WalletDetailSheet(
        item: item,
        onEdit: () => showWalletFormSheet(context, existing: item.wallet),
      ),
    );
  }
}

class WalletCardTile extends StatelessWidget {
  final WalletWithBalance item;
  final VoidCallback onTap;

  const WalletCardTile({super.key, required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final wallet = item.wallet;
    final walletColor = parseHexColor(wallet.colorHex);
    final isNegative = item.currentBalance < 0;

    return Material(
      color: tokens.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: tokens.borderSubtle),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 78),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: walletColor.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    resolveArthaIcon(wallet.iconName),
                    size: 22,
                    color: walletColor,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        wallet.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        walletTypeDisplayLabel(wallet.type),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  flex: 2,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      formatRupiah(item.currentBalance),
                      softWrap: false,
                      style: textTheme.titleMedium?.copyWith(
                        color: isNegative ? tokens.expense : tokens.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontFeatures: amountFontFeatures,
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
}

class _WalletDetailSheet extends ConsumerWidget {
  final WalletWithBalance item;
  final VoidCallback onEdit;

  const _WalletDetailSheet({required this.item, required this.onEdit});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final walletsAsync = ref.watch(activeWalletsProvider);
    final liveItem =
        walletsAsync.value
            ?.where((w) => w.wallet.id == item.wallet.id)
            .firstOrNull ??
        item;
    final wallet = liveItem.wallet;
    final isNegative = liveItem.currentBalance < 0;

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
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
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: parseHexColor(
                        wallet.colorHex,
                      ).withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      resolveArthaIcon(wallet.iconName),
                      color: parseHexColor(wallet.colorHex),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(wallet.name, style: textTheme.titleLarge),
                        Text(
                          walletTypeDisplayLabel(wallet.type),
                          style: textTheme.labelMedium,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(sheetCtx).pop(),
                    icon: const Icon(Icons.close_rounded),
                    tooltip: 'Tutup',
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                formatRupiah(liveItem.currentBalance),
                style: textTheme.displayMedium?.copyWith(
                  color: isNegative ? tokens.expense : tokens.textPrimary,
                  fontFeatures: amountFontFeatures,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () {
                      showModalBottomSheet<void>(
                        context: context,
                        useRootNavigator: true,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (_) =>
                            TransactionFormSheet(initialWalletId: wallet.id),
                      );
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Catat'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(sheetCtx).pop();
                      onEdit();
                    },
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: const Text('Edit'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: tokens.expense,
                      side: BorderSide(color: tokens.expense),
                    ),
                    onPressed: () async {
                      final confirmed = await showDialog<bool>(
                        context: sheetCtx,
                        builder: (dialogCtx) => AlertDialog(
                          title: Text('Hapus ${wallet.name}?'),
                          content: const Text(
                            'Dompet tanpa transaksi akan dihapus permanen. Dompet yang sudah dipakai di transaksi akan diarsipkan agar saldo lama tetap akurat.',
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
                      if (confirmed != true) return;
                      final deleted = await ref
                          .read(appDatabaseProvider)
                          .walletDao
                          .deleteOrArchiveWallet(wallet.id);
                      if (sheetCtx.mounted) {
                        Navigator.of(sheetCtx).pop();
                      }
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              deleted
                                  ? 'Dompet "${wallet.name}" dihapus.'
                                  : 'Dompet "${wallet.name}" diarsipkan untuk menjaga histori.',
                            ),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.delete_rounded, size: 18),
                    label: const Text('Hapus'),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text('Mutasi Dompet Ini', style: textTheme.titleMedium),
              const SizedBox(height: 8),
              Consumer(
                builder: (context, innerRef, _) {
                  final txAsync = innerRef.watch(
                    walletTransactionsProvider(wallet.id),
                  );
                  return txAsync.when(
                    loading: () => Container(
                      height: 88,
                      decoration: BoxDecoration(
                        color: tokens.subtle,
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    error: (err, _) => Text('Gagal memuat mutasi: $err'),
                    data: (txs) {
                      if (txs.isEmpty) {
                        return Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: tokens.card,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: tokens.borderSubtle),
                          ),
                          child: Text(
                            'Belum ada mutasi tercatat untuk dompet ini.',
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
                                  innerRef,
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

class _WalletFormSheet extends ConsumerStatefulWidget {
  final Wallet? existing;

  const _WalletFormSheet({this.existing});

  @override
  ConsumerState<_WalletFormSheet> createState() => _WalletFormSheetState();
}

class _WalletFormSheetState extends ConsumerState<_WalletFormSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _balanceController;
  late String _type;
  late String _colorHex;
  late String _iconName;
  bool _isSaving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final w = widget.existing;
    _nameController = TextEditingController(text: w?.name ?? '');
    _balanceController = TextEditingController(
      text: w != null && w.initialBalance != 0
          ? (w.initialBalance < 0
                ? '-${formatRupiah(w.initialBalance.abs(), withSymbol: false)}'
                : formatRupiah(w.initialBalance, withSymbol: false))
          : '',
    );
    _type = w?.type ?? 'cash';
    _colorHex = w?.colorHex ?? arthaSelectableColors.first;
    _iconName = w?.iconName ?? 'payments';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _balanceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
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
                      isEditing ? 'Edit Dompet' : 'Tambah Dompet Baru',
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
              Text('Nama Dompet', style: textTheme.labelMedium),
              const SizedBox(height: 6),
              TextField(
                key: const Key('wallet_name_field'),
                controller: _nameController,
                decoration: const InputDecoration(
                  hintText: 'Contoh: Mandiri, Dana, Kas Kecil',
                ),
              ),
              const SizedBox(height: 14),
              Text('Tipe Dompet', style: textTheme.labelMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in const ['cash', 'bank', 'ewallet', 'other'])
                    ChoiceChip(
                      label: Text(walletTypeDisplayLabel(t)),
                      selected: _type == t,
                      onSelected: (_) => setState(() => _type = t),
                      selectedColor: tokens.mustard,
                      backgroundColor: tokens.subtle,
                      labelStyle: textTheme.labelMedium?.copyWith(
                        color: _type == t ? tokens.onAccent : tokens.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text('Saldo Awal', style: textTheme.labelMedium),
              const SizedBox(height: 6),
              TextField(
                key: const Key('wallet_balance_field'),
                controller: _balanceController,
                keyboardType: const TextInputType.numberWithOptions(signed: true),
                inputFormatters: const [
                  RupiahInputFormatter(allowNegative: true),
                ],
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
              Text('Warna & Ikon', style: textTheme.labelMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final hex in arthaSelectableColors)
                    GestureDetector(
                      onTap: () => setState(() => _colorHex = hex),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: parseHexColor(hex),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _colorHex == hex
                                ? tokens.textPrimary
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final meta in arthaSelectableIcons)
                    IconButton(
                      onPressed: () => setState(() => _iconName = meta.name),
                      style: IconButton.styleFrom(
                        backgroundColor: _iconName == meta.name
                            ? tokens.actionPrimary
                            : tokens.subtle,
                        foregroundColor: _iconName == meta.name
                            ? tokens.actionOnPrimary
                            : tokens.textPrimary,
                      ),
                      icon: Icon(meta.icon, size: 20),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('wallet_save_button'),
                onPressed: _isSaving ? null : _save,
                child: const Text('Simpan Dompet'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = 'Nama dompet wajib diisi');
      return;
    }

    final raw = _balanceController.text.trim();
    final isNeg = raw.startsWith('-');
    final parsedAbs = parseRupiahInput(raw.replaceFirst('-', ''));
    final initialBalance = isNeg ? -parsedAbs : parsedAbs;

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      final dao = ref.read(appDatabaseProvider).walletDao;
      if (widget.existing == null) {
        await dao.createWallet(
          name: name,
          type: _type,
          initialBalance: initialBalance,
          colorHex: _colorHex,
          iconName: _iconName,
        );
      } else {
        await dao.updateWallet(
          widget.existing!.id,
          name: name,
          type: _type,
          initialBalance: initialBalance,
          colorHex: _colorHex,
          iconName: _iconName,
        );
      }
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
