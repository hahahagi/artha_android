import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/artha_error.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/artha_toast.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../data/database/app_database.dart';
import '../../data/database/daos/wallet_dao.dart';
import '../../providers/automation_providers.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/database_providers.dart';
import '../../providers/transaction_providers.dart';
import '../transactions/transaction_form_sheet.dart';
import '../transactions/transactions_screen.dart';

final _archivedWalletsProvider = StreamProvider<List<WalletWithBalance>>((ref) {
  return ref
      .watch(appDatabaseProvider)
      .walletDao
      .watchArchivedWalletsWithBalance();
});

bool _isWalletFormSheetOpen = false;
bool _isWalletDetailSheetOpen = false;

Future<void> showWalletFormSheet(
  BuildContext context, {
  Wallet? existing,
}) async {
  if (_isWalletFormSheetOpen) return;
  _isWalletFormSheetOpen = true;
  try {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _WalletFormSheet(existing: existing),
    );
  } finally {
    _isWalletFormSheetOpen = false;
  }
}

class WalletsTabView extends ConsumerWidget {
  const WalletsTabView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final walletsAsync = ref.watch(activeWalletsProvider);
    final archivedWallets =
        ref.watch(_archivedWalletsProvider).value ?? const <WalletWithBalance>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(
              'Daftar Dompet',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleMedium,
            ),
            if (walletsAsync.value != null)
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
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
        if (archivedWallets.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Dompet Diarsipkan', style: textTheme.titleSmall),
          const SizedBox(height: 8),
          _ArchivedWalletsSection(wallets: archivedWallets),
        ],
      ],
    );
  }

  Future<void> _openWalletDetailSheet(
    BuildContext context,
    WalletWithBalance item,
  ) async {
    if (_isWalletDetailSheetOpen) return;
    _isWalletDetailSheetOpen = true;
    try {
      await showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        useSafeArea: true,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _WalletDetailSheet(
          item: item,
          onEdit: () => showWalletFormSheet(context, existing: item.wallet),
          onTransfer: () {
            if (!context.mounted) return;
            showModalBottomSheet<void>(
              context: context,
              useRootNavigator: true,
              useSafeArea: true,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (_) => TransactionFormSheet(
                initialWalletId: item.wallet.id,
                initialMode: 'transfer',
              ),
            );
          },
        ),
      );
    } finally {
      _isWalletDetailSheetOpen = false;
    }
  }
}

class _ArchivedWalletsSection extends ConsumerStatefulWidget {
  final List<WalletWithBalance> wallets;

  const _ArchivedWalletsSection({required this.wallets});

  @override
  ConsumerState<_ArchivedWalletsSection> createState() =>
      _ArchivedWalletsSectionState();
}

class _ArchivedWalletsSectionState
    extends ConsumerState<_ArchivedWalletsSection> {
  int? _restoringId;

  Future<void> _restore(WalletWithBalance item) async {
    if (_restoringId != null) return;
    setState(() => _restoringId = item.wallet.id);
    try {
      await ref
          .read(appDatabaseProvider)
          .walletDao
          .restoreWallet(item.wallet.id);
      if (mounted) {
        showArthaToast(context, 'Dompet "${item.wallet.name}" dipulihkan.');
      }
    } catch (e) {
      if (mounted) {
        showArthaToast(
          context,
          'Gagal memulihkan dompet: ${formatUserError(e)}',
          type: ArthaToastType.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _restoringId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: tokens.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < widget.wallets.length; i++) ...[
            ListTile(
              dense: true,
              leading: Icon(
                resolveArthaIcon(widget.wallets[i].wallet.iconName),
                color: tokens.textSecondary,
                size: 20,
              ),
              title: Text(
                widget.wallets[i].wallet.name,
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '${walletTypeDisplayLabel(widget.wallets[i].wallet.type)} • ${formatRupiah(widget.wallets[i].currentBalance)}',
                style: textTheme.labelSmall?.copyWith(
                  fontFeatures: amountFontFeatures,
                ),
              ),
              trailing: TextButton(
                onPressed: _restoringId != null
                    ? null
                    : () => _restore(widget.wallets[i]),
                child: const Text('Pulihkan'),
              ),
            ),
            if (i < widget.wallets.length - 1)
              Divider(height: 1, color: tokens.borderSubtle),
          ],
        ],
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
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            walletTypeDisplayLabel(wallet.type),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelMedium,
                          ),
                          if (wallet.excludeFromOperationalBalance)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.subtle,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: tokens.borderSubtle),
                              ),
                              child: Text(
                                'Simpanan',
                                style: textTheme.labelSmall?.copyWith(
                                  color: tokens.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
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

class _WalletDetailSheet extends ConsumerStatefulWidget {
  final WalletWithBalance item;
  final VoidCallback onEdit;
  final VoidCallback onTransfer;

  const _WalletDetailSheet({
    required this.item,
    required this.onEdit,
    required this.onTransfer,
  });

  @override
  ConsumerState<_WalletDetailSheet> createState() => _WalletDetailSheetState();
}

class _WalletDetailSheetState extends ConsumerState<_WalletDetailSheet> {
  bool _isBusy = false;

  Future<void> _handleArchiveWallet(
    BuildContext sheetCtx,
    Wallet wallet,
  ) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final tokens = sheetCtx.arthaColors;
      final confirmed = await showDialog<bool>(
        context: sheetCtx,
        builder: (dialogCtx) => AlertDialog(
          title: Text('Arsipkan ${wallet.name}?'),
          content: const Text(
            'Dompet akan dipindahkan ke daftar Arsip dan dapat dipulihkan kapan saja. Pengarsipan hanya diizinkan saat saldo Rp 0.',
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
      if (confirmed != true) return;
      final db = ref.read(appDatabaseProvider);
      final bridge = ref.read(notificationBridgeServiceProvider);
      await db.walletDao.archiveWallet(wallet.id);
      unawaited(syncRecurringAlarmsSafely(db, bridge));
      if (sheetCtx.mounted) {
        showArthaToast(sheetCtx, 'Dompet "${wallet.name}" dipindahkan ke Arsip.');
        Navigator.of(sheetCtx).pop();
      }
    } catch (e) {
      if (sheetCtx.mounted) {
        showArthaToast(
          sheetCtx,
          formatUserError(e),
          type: ArthaToastType.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final walletsAsync = ref.watch(activeWalletsProvider);
    final liveItem =
        walletsAsync.value
            ?.where((w) => w.wallet.id == widget.item.wallet.id)
            .firstOrNull ??
        widget.item;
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
                        useSafeArea: true,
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
                    onPressed: _isBusy
                        ? null
                        : () {
                            Navigator.of(sheetCtx).pop();
                            widget.onEdit();
                          },
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: const Text('Edit'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _isBusy
                        ? null
                        : () => _handleArchiveWallet(sheetCtx, wallet),
                    icon: const Icon(Icons.archive_outlined, size: 18),
                    label: const Text('Arsipkan'),
                  ),
                ],
              ),
              if (liveItem.currentBalance != 0) ...[
                const SizedBox(height: 12),
                Container(
                  key: const Key('wallet_archive_guard_banner'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: tokens.warningContainer,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: tokens.warning.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                            color: tokens.warning,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Saldo masih ${formatRupiah(liveItem.currentBalance)}. Kosongkan atau pindahkan saldo terlebih dahulu sebelum mengarsipkan dompet ini.',
                              style: textTheme.labelMedium?.copyWith(
                                color: tokens.textPrimary,
                                fontFeatures: amountFontFeatures,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          key: const Key('wallet_detail_transfer_shortcut'),
                          style: FilledButton.styleFrom(
                            backgroundColor: tokens.actionPrimary,
                            foregroundColor: tokens.actionOnPrimary,
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onPressed: _isBusy
                              ? null
                              : () {
                                  setState(() => _isBusy = true);
                                  Navigator.of(sheetCtx).pop();
                                  widget.onTransfer();
                                },
                          icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                          label: const Text('Transfer'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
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
  late bool _excludeFromOperationalBalance;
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
    _excludeFromOperationalBalance = w?.excludeFromOperationalBalance ?? false;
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
              Container(
                decoration: BoxDecoration(
                  color: tokens.card,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: tokens.borderSubtle),
                ),
                clipBehavior: Clip.antiAlias,
                child: SwitchListTile(
                  key: const Key('wallet_exclude_operational_switch'),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  title: Text(
                    'Kecualikan dari Saldo Siap Pakai',
                    style: textTheme.titleSmall,
                  ),
                  subtitle: Text(
                    'Saldo tetap masuk Total Aset, tetapi dipisahkan dari kas harian di Dashboard.',
                    style: textTheme.labelMedium?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                  value: _excludeFromOperationalBalance,
                  onChanged: _isSaving
                      ? null
                      : (value) => setState(
                          () => _excludeFromOperationalBalance = value,
                        ),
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
    if (_isSaving) return;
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
          excludeFromOperationalBalance: _excludeFromOperationalBalance,
        );
      } else {
        await dao.updateWallet(
          widget.existing!.id,
          name: name,
          type: _type,
          initialBalance: initialBalance,
          colorHex: _colorHex,
          iconName: _iconName,
          excludeFromOperationalBalance: _excludeFromOperationalBalance,
        );
      }
      if (mounted) {
        showArthaToast(
          context,
          widget.existing == null
              ? 'Dompet "$name" berhasil ditambahkan.'
              : 'Dompet "$name" berhasil diperbarui.',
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
