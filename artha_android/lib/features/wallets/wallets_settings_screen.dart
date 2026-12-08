import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../data/backup/json_backup_service.dart';
import '../../data/database/app_database.dart';
import '../../data/database/daos/wallet_dao.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/database_providers.dart';
import '../../providers/transaction_providers.dart';
import '../transactions/transaction_form_sheet.dart';
import '../transactions/transactions_screen.dart';

class WalletsSettingsScreen extends ConsumerWidget {
  const WalletsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final walletsAsync = ref.watch(activeWalletsProvider);
    final themeMode = ref.watch(themeModeProvider);

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: ClipPath(
              clipper: const ArthaHeaderWaveClipper(waveDepth: 18),
              child: Container(
                color: tokens.mustard,
                padding: EdgeInsets.fromLTRB(
                  16,
                  MediaQuery.paddingOf(context).top + 12,
                  16,
                  24,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'ARTHA • MULTI-WALLET',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              color: tokens.onAccent.withValues(alpha: 0.78),
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 160),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: FilledButton(
                              key: const Key('wallet_add_button'),
                              style: FilledButton.styleFrom(
                                backgroundColor: tokens.actionPrimary,
                                foregroundColor: tokens.actionOnPrimary,
                                minimumSize: const Size(0, 40),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                shape: const StadiumBorder(),
                              ),
                              onPressed: () => _openWalletFormSheet(context),
                              child: const Text('+ Dompet'),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Dompet & Pengaturan',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.headlineMedium?.copyWith(
                        color: tokens.onAccent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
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
                          _WalletCardTile(
                            item: wallets[i],
                            onTap: () =>
                                _openWalletDetailSheet(context, ref, wallets[i]),
                          ),
                          if (i < wallets.length - 1) const SizedBox(height: 12),
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),
                Text('Data & Pengaturan', style: textTheme.titleMedium),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: tokens.card,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: tokens.borderSubtle),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      _SettingsRowTile(
                        icon: Symbols.category_rounded,
                        title: 'Kelola Kategori',
                        subtitle: 'Tambah, ubah, atau arsipkan kategori',
                        onTap: () => _openCategoryManagerSheet(context),
                      ),
                      Divider(height: 1, color: tokens.borderSubtle),
                      _SettingsRowTile(
                        icon: Symbols.upload_file_rounded,
                        title: 'Ekspor Backup (JSON)',
                        subtitle: 'Simpan salinan penuh seluruh data Artha',
                        onTap: () => _handleExportBackup(context, ref),
                      ),
                      Divider(height: 1, color: tokens.borderSubtle),
                      _SettingsRowTile(
                        icon: Symbols.restore_rounded,
                        title: 'Pulihkan Backup (JSON)',
                        subtitle: 'Ganti data lokal dari file backup JSON',
                        onTap: () => _handleImportBackup(context, ref),
                      ),
                      Divider(height: 1, color: tokens.borderSubtle),
                      _SettingsRowTile(
                        icon: Symbols.contrast_rounded,
                        title: 'Tema Tampilan',
                        subtitle: _themeModeLabel(themeMode),
                        onTap: () => _openThemePickerSheet(context, ref),
                      ),
                      Divider(height: 1, color: tokens.borderSubtle),
                      const _SettingsRowTile(
                        leading: ArthaBrandMark(size: 22),
                        title: 'Versi Aplikasi',
                        subtitle: 'v1.0 • DB v1',
                        showChevron: false,
                      ),
                    ],
                  ),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  String _themeModeLabel(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'Warm Retro (Terang)';
      case ThemeMode.dark:
        return 'Pine Night (Gelap)';
      case ThemeMode.system:
        return 'Ikuti Sistem';
    }
  }

  Future<void> _openWalletFormSheet(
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

  Future<void> _openWalletDetailSheet(
    BuildContext context,
    WidgetRef ref,
    WalletWithBalance item,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _WalletDetailSheet(
        item: item,
        onEdit: () => _openWalletFormSheet(context, existing: item.wallet),
      ),
    );
  }

  Future<void> _openCategoryManagerSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _CategoryManagerSheet(),
    );
  }

  Future<void> _openThemePickerSheet(BuildContext context, WidgetRef ref) async {
    final tokens = context.arthaColors;
    final current = ref.read(themeModeProvider);
    final chosen = await showModalBottomSheet<ThemeMode>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: tokens.canvas,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.7,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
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
                  Text(
                    'Pilih Tema Tampilan',
                    style: Theme.of(sheetCtx).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final mode in ThemeMode.values)
                            ListTile(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              title: Text(_themeModeLabel(mode)),
                              trailing: current == mode
                                  ? Icon(
                                      Symbols.check_rounded,
                                      color: tokens.income,
                                    )
                                  : null,
                              onTap: () => Navigator.of(sheetCtx).pop(mode),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (chosen == null || !context.mounted) return;
    try {
      await ref.read(themeModeProvider.notifier).setMode(chosen);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan tema: $e')),
      );
    }
  }

  Future<void> _handleExportBackup(BuildContext context, WidgetRef ref) async {
    try {
      final uri = await ref
          .read(jsonBackupServiceProvider)
          .exportWithFilePicker();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            uri != null
                ? 'Backup JSON berhasil diekspor.'
                : 'Ekspor backup dibatalkan.',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengekspor backup: $e')),
      );
    }
  }

  Future<void> _handleImportBackup(BuildContext context, WidgetRef ref) async {
    final tokens = context.arthaColors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Pulihkan Backup?'),
        content: const Text(
          'Memulihkan backup akan MENGGANTI SELURUH dompet, kategori, budget, dan riwayat transaksi lokal saat ini. Lanjutkan?',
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
            child: const Text('Pilih File JSON'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      final restored = await ref
          .read(jsonBackupServiceProvider)
          .importWithFilePicker();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            restored
                ? 'Data backup berhasil dipulihkan.'
                : 'Pemulihan backup dibatalkan.',
          ),
        ),
      );
    } on BackupValidationException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('File backup tidak valid: ${e.message}')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memulihkan backup: $e')),
      );
    }
  }
}

class _WalletCardTile extends StatelessWidget {
  final WalletWithBalance item;
  final VoidCallback onTap;

  const _WalletCardTile({required this.item, required this.onTap});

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

class _SettingsRowTile extends StatelessWidget {
  final IconData? icon;
  final Widget? leading;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool showChevron;

  const _SettingsRowTile({
    this.icon,
    this.leading,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.showChevron = true,
  }) : assert(icon != null || leading != null);

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              leading ?? Icon(icon!, size: 22, color: tokens.textPrimary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: textTheme.titleSmall),
                    const SizedBox(height: 2),
                    Text(subtitle, style: textTheme.labelMedium),
                  ],
                ),
              ),
              if (showChevron)
                Icon(
                  Symbols.chevron_right_rounded,
                  size: 20,
                  color: tokens.textSecondary,
                ),
            ],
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
                    icon: const Icon(Symbols.close_rounded),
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
                    icon: const Icon(Symbols.add_rounded, size: 18),
                    label: const Text('Catat'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(sheetCtx).pop();
                      onEdit();
                    },
                    icon: const Icon(Symbols.edit_rounded, size: 18),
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
                    icon: const Icon(Symbols.delete_rounded, size: 18),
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
                    icon: const Icon(Symbols.close_rounded),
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

class _CategoryManagerSheet extends ConsumerStatefulWidget {
  const _CategoryManagerSheet();

  @override
  ConsumerState<_CategoryManagerSheet> createState() =>
      _CategoryManagerSheetState();
}

class _CategoryManagerSheetState extends ConsumerState<_CategoryManagerSheet> {
  String _selectedType = 'expense';

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final db = ref.watch(appDatabaseProvider);

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      expand: false,
      builder: (sheetCtx, scrollController) {
        return ScaffoldMessenger(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: Builder(
              builder: (sheetScaffoldCtx) => Container(
                decoration: BoxDecoration(
                  color: tokens.canvas,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                ),
                child: Column(
            children: [
              const SizedBox(height: 12),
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
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Kelola Kategori',
                        style: textTheme.titleLarge,
                      ),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      onPressed: () => _openCategoryFormSheet(
                        context,
                        type: _selectedType,
                      ),
                      icon: const Icon(Symbols.add_rounded, size: 18),
                      label: const Text('Kategori'),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                      icon: const Icon(Symbols.close_rounded),
                      tooltip: 'Tutup',
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Pengeluaran'),
                      selected: _selectedType == 'expense',
                      onSelected: (_) =>
                          setState(() => _selectedType = 'expense'),
                      selectedColor: tokens.coral,
                      labelStyle: textTheme.labelMedium?.copyWith(
                        color: _selectedType == 'expense'
                            ? tokens.onAccent
                            : tokens.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Pemasukan'),
                      selected: _selectedType == 'income',
                      onSelected: (_) =>
                          setState(() => _selectedType = 'income'),
                      selectedColor: tokens.incomeContainer,
                      labelStyle: textTheme.labelMedium?.copyWith(
                        color: _selectedType == 'income'
                            ? tokens.income
                            : tokens.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Consumer(
                  builder: (context, innerRef, _) {
                    final catsAsync = innerRef.watch(
                      categoriesByTypeIncludeSystemProvider(_selectedType),
                    );
                    return catsAsync.when(
                      loading: () => Padding(
                        padding: const EdgeInsets.all(16),
                        child: Container(
                          height: 120,
                          decoration: BoxDecoration(
                            color: tokens.subtle,
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                      ),
                      error: (err, _) => Center(child: Text('Error: $err')),
                      data: (items) => ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final cat = items[i];
                        final color = parseHexColor(cat.colorHex);
                        return Container(
                          decoration: BoxDecoration(
                            color: tokens.card,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: tokens.borderSubtle),
                          ),
                          child: ListTile(
                            leading: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.16),
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                resolveArthaIcon(cat.iconName),
                                size: 20,
                                color: color,
                              ),
                            ),
                            title: Text(cat.name),
                            subtitle: cat.isSystem
                                ? const Text('Kategori sistem (terkunci)')
                                : null,
                            trailing: cat.isSystem
                                ? Icon(
                                    Symbols.lock_rounded,
                                    size: 18,
                                    color: tokens.textSecondary,
                                  )
                                : Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        onPressed: () => _openCategoryFormSheet(
                                          context,
                                          type: cat.type,
                                          existing: cat,
                                        ),
                                        icon: const Icon(
                                          Symbols.edit_rounded,
                                          size: 20,
                                        ),
                                        tooltip: 'Edit kategori',
                                      ),
                                      IconButton(
                                        onPressed: () async {
                                          final messenger =
                                              ScaffoldMessenger.of(
                                                sheetScaffoldCtx,
                                              );
                                          try {
                                            final deleted = await db.categoryDao
                                                .deleteOrArchiveCategory(
                                                  cat.id,
                                                );
                                            messenger.showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  deleted
                                                      ? 'Kategori "${cat.name}" dihapus.'
                                                      : 'Kategori "${cat.name}" diarsipkan karena sudah dipakai.',
                                                ),
                                              ),
                                            );
                                          } on StateError catch (e) {
                                            messenger.showSnackBar(
                                              SnackBar(
                                                content: Text(e.message),
                                              ),
                                            );
                                          }
                                        },
                                        icon: Icon(
                                          Symbols.delete_rounded,
                                          size: 20,
                                          color: tokens.expense,
                                        ),
                                        tooltip: 'Hapus kategori',
                                      ),
                                    ],
                                  ),
                          ),
                        );
                      },
                    ),
                    );
                  },
                ),
              ),
            ],
          ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openCategoryFormSheet(
    BuildContext context, {
    required String type,
    Category? existing,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CategoryFormSheet(type: type, existing: existing),
    );
  }
}

class _CategoryFormSheet extends ConsumerStatefulWidget {
  final String type;
  final Category? existing;

  const _CategoryFormSheet({required this.type, this.existing});

  @override
  ConsumerState<_CategoryFormSheet> createState() => _CategoryFormSheetState();
}

class _CategoryFormSheetState extends ConsumerState<_CategoryFormSheet> {
  late final TextEditingController _nameController;
  late String _colorHex;
  late String _iconName;
  bool _isSaving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final c = widget.existing;
    _nameController = TextEditingController(text: c?.name ?? '');
    _colorHex = c?.colorHex ?? arthaSelectableColors.first;
    _iconName = c?.iconName ?? 'category';
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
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
              Text(
                widget.existing != null
                    ? 'Edit Kategori'
                    : 'Tambah Kategori Baru',
                style: textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: 'Nama Kategori',
                  hintText: 'Contoh: Kesehatan, Langganan',
                  errorText: _errorText,
                ),
              ),
              const SizedBox(height: 14),
              Text('Warna', style: textTheme.labelMedium),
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
              const SizedBox(height: 14),
              Text('Ikon', style: textTheme.labelMedium),
              const SizedBox(height: 8),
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
                onPressed: _isSaving ? null : _save,
                child: const Text('Simpan Kategori'),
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
      setState(() => _errorText = 'Nama kategori wajib diisi');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      final dao = ref.read(appDatabaseProvider).categoryDao;
      if (widget.existing == null) {
        await dao.createCategory(
          name: name,
          type: widget.type,
          colorHex: _colorHex,
          iconName: _iconName,
        );
      } else {
        await dao.updateCategory(
          widget.existing!.id,
          name: name,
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
