import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/artha_error.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/artha_toast.dart';
import '../../data/database/daos/wallet_dao.dart';
import '../../data/notifications/notification_models.dart';
import '../../data/notifications/notification_parser_engine.dart';
import '../../providers/automation_providers.dart';
import '../../providers/dashboard_providers.dart';
import 'post_notification_banner.dart';

class NotificationCaptureScreen extends ConsumerStatefulWidget {
  const NotificationCaptureScreen({super.key});

  @override
  ConsumerState<NotificationCaptureScreen> createState() =>
      _NotificationCaptureScreenState();
}

class _NotificationCaptureScreenState
    extends ConsumerState<NotificationCaptureScreen>
    with WidgetsBindingObserver {
  final TextEditingController _sampleController = TextEditingController();
  bool _hasTestedSample = false;
  ParsedNotificationResult? _sampleResult;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(notificationPermissionProvider.notifier).refresh();
      ref.read(postNotificationPermissionProvider.notifier).refresh();
      ref.read(notificationConfigProvider.notifier).refresh();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sampleController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      ref.read(notificationPermissionProvider.notifier).refresh();
      ref.read(postNotificationPermissionProvider.notifier).refresh();
    }
  }

  Future<void> _openNotificationSettings() async {
    try {
      final opened = await ref
          .read(notificationBridgeServiceProvider)
          .openNotificationListenerSettings();
      if (!opened && mounted) {
        showArthaToast(
          context,
          'Pengaturan akses notifikasi tidak dapat dibuka.',
          type: ArthaToastType.error,
        );
      }
    } catch (e) {
      if (!mounted) return;
      showArthaToast(
        context,
        formatUserError(e),
        type: ArthaToastType.error,
      );
    }
  }

  Future<void> _openAppDetails() async {
    try {
      final opened = await ref
          .read(notificationBridgeServiceProvider)
          .openAppDetailsSettings();
      if (!opened && mounted) {
        showArthaToast(
          context,
          'Halaman info aplikasi tidak dapat dibuka.',
          type: ArthaToastType.error,
        );
      }
    } catch (e) {
      if (!mounted) return;
      showArthaToast(
        context,
        formatUserError(e),
        type: ArthaToastType.error,
      );
    }
  }

  Future<void> _togglePackage(String packageName, bool enabled) async {
    try {
      await ref
          .read(notificationConfigProvider.notifier)
          .setPackageEnabled(packageName, enabled);
    } catch (e) {
      if (!mounted) return;
      showArthaToast(
        context,
        'Gagal menyimpan aplikasi sumber: ${formatUserError(e)}',
        type: ArthaToastType.error,
      );
    }
  }

  Future<void> _selectWallet(String packageName, int? walletId) async {
    try {
      await ref
          .read(notificationConfigProvider.notifier)
          .setPackageWallet(packageName, walletId);
    } catch (e) {
      if (!mounted) return;
      showArthaToast(
        context,
        'Gagal menyimpan dompet tujuan: ${formatUserError(e)}',
        type: ArthaToastType.error,
      );
    }
  }

  void _runSampleTest() {
    final text = _sampleController.text.trim();
    if (text.isEmpty) {
      setState(() {
        _hasTestedSample = false;
        _sampleResult = null;
      });
      return;
    }
    setState(() {
      _hasTestedSample = true;
      _sampleResult = NotificationParserEngine.parseSampleText(
        text,
        postedAtMillis: DateTime.now().millisecondsSinceEpoch,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final permissionAsync = ref.watch(notificationPermissionProvider);
    final isGranted = permissionAsync.value ?? false;
    final config =
        ref.watch(notificationConfigProvider).value ??
        const NotificationCaptureConfig();
    final wallets = ref.watch(activeWalletsProvider).value ?? const [];

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        toolbarHeight: 64,
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.textPrimary,
        surfaceTintColor: Colors.transparent,
        title: const Text('Deteksi Notifikasi (Beta)'),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            const PostNotificationPermissionBanner(),
            const SizedBox(height: 12),
            _PermissionStatusBlock(
              isGranted: isGranted,
              onOpenListenerSettings: _openNotificationSettings,
              onOpenAppDetails: _openAppDetails,
            ),
            const SizedBox(height: 16),
            _SectionLabel(label: 'Aplikasi Sumber'),
            const SizedBox(height: 8),
            _SourceAppsBlock(
              apps: NotificationParserEngine.supportedApps,
              config: config,
              wallets: wallets,
              onToggle: _togglePackage,
              onWalletChanged: _selectWallet,
            ),
            const SizedBox(height: 16),
            _SectionLabel(label: 'Uji Teks Notifikasi'),
            const SizedBox(height: 8),
            _SampleParserBlock(
              controller: _sampleController,
              hasTested: _hasTestedSample,
              result: _sampleResult,
              onTest: _runSampleTest,
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;

  const _SectionLabel({required this.label});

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

class _PermissionStatusBlock extends StatelessWidget {
  final bool isGranted;
  final VoidCallback onOpenListenerSettings;
  final VoidCallback onOpenAppDetails;

  const _PermissionStatusBlock({
    required this.isGranted,
    required this.onOpenListenerSettings,
    required this.onOpenAppDetails,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final badgeBg = isGranted
        ? tokens.incomeContainer
        : tokens.warningContainer;
    final badgeFg = isGranted ? tokens.income : tokens.warning;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: tokens.card,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: tokens.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Status Izin Akses',
                      style: textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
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
                      isGranted ? 'Aktif' : 'Belum Aktif',
                      style: textTheme.labelMedium?.copyWith(
                        color: badgeFg,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                isGranted
                    ? 'Notifikasi dari aplikasi pilihan masuk ke Antrean Verifikasi untuk Anda tinjau.'
                    : 'Aktifkan akses notifikasi agar transaksi e-wallet dan m-banking dicatat sebagai draf offline.',
                style: textTheme.bodyMedium?.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                key: const Key('open_notif_listener_settings_button'),
                onPressed: onOpenListenerSettings,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: const StadiumBorder(),
                ),
                child: const Text('Buka Izin Notifikasi'),
              ),
            ],
          ),
        ),
        if (!isGranted) ...[
          const SizedBox(height: 12),
          Container(
            key: const Key('restricted_settings_guide_card'),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tokens.warningContainer,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Panduan Android 13+ (Restricted Settings)',
                  style: textTheme.titleSmall?.copyWith(color: tokens.warning),
                ),
                const SizedBox(height: 8),
                Text(
                  '1. Buka Info Aplikasi di bawah ini.\n'
                  '2. Ketuk menu tiga titik di kanan atas lalu pilih Izinkan setelan terbatas.\n'
                  '3. Kembali dan tekan Buka Izin Notifikasi.',
                  style: textTheme.bodyMedium?.copyWith(color: tokens.warning),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  key: const Key('open_app_details_settings_button'),
                  onPressed: onOpenAppDetails,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor: tokens.warning,
                    side: BorderSide(color: tokens.warning),
                    shape: const StadiumBorder(),
                  ),
                  child: const Text('Buka Info Aplikasi'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SourceAppsBlock extends StatelessWidget {
  final List<SupportedFinancialApp> apps;
  final NotificationCaptureConfig config;
  final List<WalletWithBalance> wallets;
  final Future<void> Function(String packageName, bool enabled) onToggle;
  final Future<void> Function(String packageName, int? walletId)
  onWalletChanged;

  const _SourceAppsBlock({
    required this.apps,
    required this.config,
    required this.wallets,
    required this.onToggle,
    required this.onWalletChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final activeWalletIds = wallets.map((w) => w.wallet.id).toSet();

    return Container(
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: tokens.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < apps.length; i++) ...[
            if (i > 0) Divider(height: 1, color: tokens.borderSubtle),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          apps[i].displayName,
                          style: textTheme.titleSmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Switch(
                        key: Key('notif_switch_${apps[i].packageName}'),
                        value: config.enabledPackages.contains(
                          apps[i].packageName,
                        ),
                        onChanged: (value) =>
                            onToggle(apps[i].packageName, value),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int?>(
                    key: Key('notif_wallet_${apps[i].packageName}'),
                    isExpanded: true,
                    initialValue:
                        activeWalletIds.contains(
                          config.packageWalletMap[apps[i].packageName],
                        )
                        ? config.packageWalletMap[apps[i].packageName]
                        : null,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: tokens.input,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text(
                          'Tanpa dompet otomatis',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      for (final item in wallets)
                        DropdownMenuItem<int?>(
                          value: item.wallet.id,
                          child: _WalletOptionRow(item: item),
                        ),
                    ],
                    selectedItemBuilder: (context) => [
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Tanpa dompet otomatis',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      for (final item in wallets)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: _WalletOptionRow(item: item),
                        ),
                    ],
                    onChanged: (walletId) =>
                        onWalletChanged(apps[i].packageName, walletId),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WalletOptionRow extends StatelessWidget {
  final WalletWithBalance item;

  const _WalletOptionRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final formattedBalance = formatRupiah(item.currentBalance);
    return Row(
      children: [
        Expanded(
          child: Text(
            item.wallet.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w500),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          '• $formattedBalance',
          softWrap: false,
          style: textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            fontFeatures: amountFontFeatures,
          ),
        ),
      ],
    );
  }
}

class _SampleParserBlock extends StatelessWidget {
  final TextEditingController controller;
  final bool hasTested;
  final ParsedNotificationResult? result;
  final VoidCallback onTest;

  const _SampleParserBlock({
    required this.controller,
    required this.hasTested,
    required this.result,
    required this.onTest,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('notif_sample_input'),
            controller: controller,
            minLines: 1,
            maxLines: 3,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => onTest(),
            decoration: InputDecoration(
              hintText: 'Tempel teks notifikasi di sini',
              filled: true,
              fillColor: tokens.input,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('notif_sample_test_button'),
            onPressed: onTest,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: const StadiumBorder(),
            ),
            child: const Text('Uji'),
          ),
          if (hasTested) ...[
            const SizedBox(height: 12),
            _SampleResultBanner(result: result, textTheme: textTheme),
          ],
        ],
      ),
    );
  }
}

class _SampleResultBanner extends StatelessWidget {
  final ParsedNotificationResult? result;
  final TextTheme textTheme;

  const _SampleResultBanner({required this.result, required this.textTheme});

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final parsed = result;
    if (parsed == null) {
      return Container(
        key: const Key('notif_sample_result'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: tokens.subtle,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          'Diabaikan (Promo/OTP/Tidak terbaca)',
          style: textTheme.bodyMedium?.copyWith(color: tokens.textSecondary),
        ),
      );
    }

    final isIncome = parsed.type == 'income';
    final bg = isIncome ? tokens.incomeContainer : tokens.expenseContainer;
    final fg = isIncome ? tokens.income : tokens.expense;
    final label = isIncome ? 'Pemasukan' : 'Pengeluaran';

    return Container(
      key: const Key('notif_sample_result'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        '$label • ${formatRupiah(parsed.amount)}',
        style: textTheme.bodyMedium?.copyWith(
          color: fg,
          fontWeight: FontWeight.w600,
          fontFeatures: amountFontFeatures,
        ),
      ),
    );
  }
}
