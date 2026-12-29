import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_info.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/artha_error.dart';
import '../../core/widgets/artha_toast.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../data/backup/json_backup_service.dart';
import '../../data/database/app_database.dart';
import '../../providers/automation_providers.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/database_providers.dart';
import '../../providers/insight_ai_providers.dart';
import '../ai/ai_settings_screen.dart';
import '../automation/notification_capture_screen.dart';
import '../automation/pending_inbox_screen.dart';
import '../automation/recurring_rules_screen.dart';
import '../export/statement_export_sheet.dart';

class SettingsSection extends ConsumerStatefulWidget {
  const SettingsSection({super.key});

  @override
  ConsumerState<SettingsSection> createState() => _SettingsSectionState();
}

class _SettingsSectionState extends ConsumerState<SettingsSection> {
  bool _isBackupBusy = false;
  bool _isSheetOpen = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final themeMode = ref.watch(themeModeProvider);
    final dbSchemaVersion = ref.watch(appDatabaseProvider).schemaVersion;
    final lastBackupAt = ref.watch(lastBackupAtProvider).value;
    final recurringRules = ref.watch(recurringRulesProvider).value ?? const [];
    final activeRuleCount = recurringRules.where((r) => r.isActive).length;
    final pendingCount = ref.watch(pendingInboxCountProvider).value ?? 0;
    final notifPermissionGranted =
        ref.watch(notificationPermissionProvider).value ?? false;
    final aiSettings = ref.watch(aiSettingsProvider).value;
    final aiSubtitle = (aiSettings != null && aiSettings.isReady)
        ? 'Aktif • ${aiSettings.modelId}'
        : 'Belum diatur';
    final backupSubtitle = _isBackupBusy
        ? 'Memproses backup...'
        : (lastBackupAt != null
              ? 'Terakhir backup: ${formatIndonesianBackupTimestamp(lastBackupAt)}'
              : 'Belum pernah backup');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingsGroupLabel(label: 'Otomatisasi'),
        const SizedBox(height: 8),
        _SettingsGroupCard(
          children: [
            _SettingsRowTile(
              icon: Icons.event_repeat_rounded,
              title: 'Transaksi Rutin',
              subtitle: activeRuleCount > 0
                  ? '$activeRuleCount jadwal aktif'
                  : 'Belum ada jadwal aktif',
              onTap: () => Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  builder: (_) => const RecurringRulesScreen(),
                ),
              ),
            ),
            Divider(height: 1, color: tokens.borderSubtle),
            _SettingsRowTile(
              icon: Icons.pending_actions_rounded,
              title: 'Antrean Verifikasi',
              subtitle: pendingCount > 0
                  ? '$pendingCount transaksi menunggu ditinjau'
                  : 'Tidak ada transaksi menunggu',
              trailingBadge: pendingCount > 0
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.warningContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$pendingCount',
                        style: textTheme.labelSmall?.copyWith(
                          color: tokens.warning,
                          fontWeight: FontWeight.w700,
                          fontFeatures: amountFontFeatures,
                        ),
                      ),
                    )
                  : null,
              onTap: () => Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  builder: (_) => const PendingInboxScreen(),
                ),
              ),
            ),
            Divider(height: 1, color: tokens.borderSubtle),
            _SettingsRowTile(
              icon: Icons.notifications_active_outlined,
              title: 'Deteksi Notifikasi (Beta)',
              subtitle: notifPermissionGranted ? 'Aktif' : 'Belum diizinkan',
              onTap: () => Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  builder: (_) => const NotificationCaptureScreen(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _SettingsGroupLabel(label: 'Asisten AI'),
        const SizedBox(height: 8),
        _SettingsGroupCard(
          children: [
            _SettingsRowTile(
              icon: Icons.auto_awesome_outlined,
              title: 'Pengaturan AI (BYOK)',
              subtitle: aiSubtitle,
              onTap: () => Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AiSettingsScreen(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _SettingsGroupLabel(label: 'Laporan & Data'),
        const SizedBox(height: 8),
        _SettingsGroupCard(
          children: [
            _SettingsRowTile(
              icon: Icons.file_download_outlined,
              title: 'Ekspor Mutasi',
              subtitle: 'PDF, Excel, atau CSV',
              onTap: () => _openStatementExportSheet(context),
            ),
            Divider(height: 1, color: tokens.borderSubtle),
            _SettingsRowTile(
              icon: Icons.category_rounded,
              title: 'Kelola Kategori',
              subtitle: 'Tambah, ubah, atau arsipkan kategori',
              onTap: () => _openCategoryManagerSheet(context),
            ),
            Divider(height: 1, color: tokens.borderSubtle),
            _SettingsRowTile(
              icon: Icons.upload_file_rounded,
              title: 'Ekspor Backup (JSON)',
              subtitle: backupSubtitle,
              onTap: _isBackupBusy
                  ? null
                  : () => _handleExportBackup(context, ref),
            ),
            Divider(height: 1, color: tokens.borderSubtle),
            _SettingsRowTile(
              icon: Icons.restore_rounded,
              title: 'Pulihkan Backup (JSON)',
              subtitle: _isBackupBusy
                  ? 'Memproses backup...'
                  : 'Ganti data lokal dari file backup JSON',
              onTap: _isBackupBusy
                  ? null
                  : () => _handleImportBackup(context, ref),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _SettingsGroupLabel(label: 'Aplikasi'),
        const SizedBox(height: 8),
        _SettingsGroupCard(
          children: [
            _SettingsRowTile(
              icon: Icons.contrast_rounded,
              title: 'Tema Tampilan',
              subtitle: _themeModeLabel(themeMode),
              onTap: () => _openThemePickerSheet(context, ref),
            ),
            Divider(height: 1, color: tokens.borderSubtle),
            _SettingsRowTile(
              leading: const ArthaBrandMark(size: 22),
              title: 'Versi Aplikasi',
              subtitle: formatAppVersionSubtitle(dbSchemaVersion),
              showChevron: false,
            ),
          ],
        ),
      ],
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

  Future<void> _openStatementExportSheet(BuildContext context) async {
    if (_isSheetOpen) return;
    _isSheetOpen = true;
    try {
      await showStatementExportSheet(context);
    } finally {
      _isSheetOpen = false;
    }
  }

  Future<void> _openCategoryManagerSheet(BuildContext context) async {
    if (_isSheetOpen) return;
    _isSheetOpen = true;
    try {
      await showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        useSafeArea: true,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => const _CategoryManagerSheet(),
      );
    } finally {
      _isSheetOpen = false;
    }
  }

  Future<void> _openThemePickerSheet(BuildContext context, WidgetRef ref) async {
    if (_isSheetOpen) return;
    _isSheetOpen = true;
    ThemeMode? chosen;
    try {
      final tokens = context.arthaColors;
      final current = ref.read(themeModeProvider);
      chosen = await showModalBottomSheet<ThemeMode>(
        context: context,
        useRootNavigator: true,
        useSafeArea: true,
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
                                        Icons.check_rounded,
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
    } finally {
      _isSheetOpen = false;
    }

    if (chosen == null || !context.mounted) return;
    try {
      await ref.read(themeModeProvider.notifier).setMode(chosen);
    } catch (e) {
      if (!context.mounted) return;
      showArthaToast(
        context,
        'Gagal menyimpan tema: ${formatUserError(e)}',
        type: ArthaToastType.error,
      );
    }
  }

  Future<void> _handleExportBackup(BuildContext context, WidgetRef ref) async {
    if (_isBackupBusy) return;
    setState(() => _isBackupBusy = true);
    try {
      final uri = await ref
          .read(jsonBackupServiceProvider)
          .exportWithFilePicker();
      if (uri != null) {
        await ref.read(lastBackupAtProvider.notifier).refresh();
      }
      if (!context.mounted) return;
      showArthaToast(
        context,
        uri != null
            ? 'Backup JSON berhasil diekspor.'
            : 'Ekspor backup dibatalkan.',
        type: uri != null ? ArthaToastType.success : ArthaToastType.info,
      );
    } catch (e) {
      if (!context.mounted) return;
      showArthaToast(
        context,
        'Gagal mengekspor backup: ${formatUserError(e)}',
        type: ArthaToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _isBackupBusy = false);
      }
    }
  }

  Future<void> _handleImportBackup(BuildContext context, WidgetRef ref) async {
    if (_isBackupBusy) return;
    setState(() => _isBackupBusy = true);
    try {
      final tokens = context.arthaColors;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          title: const Text('Pulihkan Backup?'),
          content: const Text(
            'Memulihkan backup akan MENGGANTI SELURUH dompet, kategori, budget, catatan utang/piutang, dan riwayat transaksi lokal saat ini. Lanjutkan?',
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

      final restored = await ref
          .read(jsonBackupServiceProvider)
          .importWithFilePicker();
      if (!context.mounted) return;
      showArthaToast(
        context,
        restored
            ? 'Data backup berhasil dipulihkan.'
            : 'Pemulihan backup dibatalkan.',
        type: restored ? ArthaToastType.success : ArthaToastType.info,
      );
    } on BackupValidationException catch (e) {
      if (!context.mounted) return;
      showArthaToast(
        context,
        'File backup tidak valid: ${e.message}',
        type: ArthaToastType.error,
      );
    } catch (e) {
      if (!context.mounted) return;
      showArthaToast(
        context,
        'Gagal memulihkan backup: ${formatUserError(e)}',
        type: ArthaToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _isBackupBusy = false);
      }
    }
  }
}

class _SettingsGroupLabel extends StatelessWidget {
  final String label;

  const _SettingsGroupLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: tokens.textSecondary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _SettingsGroupCard extends StatelessWidget {
  final List<Widget> children;

  const _SettingsGroupCard({required this.children});

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    return Container(
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: tokens.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _SettingsRowTile extends StatelessWidget {
  final IconData? icon;
  final Widget? leading;
  final String title;
  final String subtitle;
  final Widget? trailingBadge;
  final VoidCallback? onTap;
  final bool showChevron;

  const _SettingsRowTile({
    this.icon,
    this.leading,
    required this.title,
    required this.subtitle,
    this.trailingBadge,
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
        constraints: const BoxConstraints(minHeight: 54),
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
              if (trailingBadge != null) ...[
                const SizedBox(width: 8),
                trailingBadge!,
              ],
              if (showChevron) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: tokens.textSecondary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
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
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('Kategori'),
                          ),
                          IconButton(
                            onPressed: () => Navigator.of(sheetCtx).pop(),
                            icon: const Icon(Icons.close_rounded),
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
                              padding: EdgeInsets.fromLTRB(
                                16,
                                8,
                                16,
                                24 + MediaQuery.paddingOf(sheetScaffoldCtx).bottom,
                              ),
                              itemCount: items.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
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
                                            Icons.lock_rounded,
                                            size: 18,
                                            color: tokens.textSecondary,
                                          )
                                        : Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              IconButton(
                                                onPressed: () =>
                                                    _openCategoryFormSheet(
                                                      context,
                                                      type: cat.type,
                                                      existing: cat,
                                                    ),
                                                icon: const Icon(
                                                  Icons.edit_rounded,
                                                  size: 20,
                                                ),
                                                tooltip: 'Edit kategori',
                                              ),
                                              IconButton(
                                                onPressed: () async {
                                                  try {
                                                    final deleted = await db
                                                        .categoryDao
                                                        .deleteOrArchiveCategory(
                                                          cat.id,
                                                        );
                                                    if (!sheetScaffoldCtx
                                                        .mounted) {
                                                      return;
                                                    }
                                                    showArthaToast(
                                                      sheetScaffoldCtx,
                                                      deleted
                                                          ? 'Kategori "${cat.name}" dihapus.'
                                                          : 'Kategori "${cat.name}" diarsipkan karena sudah dipakai.',
                                                    );
                                                  } catch (e) {
                                                    if (!sheetScaffoldCtx
                                                        .mounted) {
                                                      return;
                                                    }
                                                    showArthaToast(
                                                      sheetScaffoldCtx,
                                                      formatUserError(e),
                                                      type:
                                                          ArthaToastType.error,
                                                    );
                                                  }
                                                },
                                                icon: Icon(
                                                  Icons.delete_rounded,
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
      useSafeArea: true,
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
    if (_isSaving) return;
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
        showArthaToast(
          context,
          widget.existing == null
              ? 'Kategori "$name" berhasil ditambahkan.'
              : 'Kategori "$name" berhasil diperbarui.',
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
