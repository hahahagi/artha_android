import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../providers/debt_providers.dart';
import '../../providers/navigation_providers.dart';
import '../debts/debt_form_sheet.dart';
import '../debts/debts_tab_view.dart';
import 'settings_screen.dart';
import 'wallets_tab_view.dart';

class WalletsSettingsScreen extends ConsumerStatefulWidget {
  const WalletsSettingsScreen({super.key});

  @override
  ConsumerState<WalletsSettingsScreen> createState() =>
      _WalletsSettingsScreenState();
}

class _WalletsSettingsScreenState extends ConsumerState<WalletsSettingsScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _isOpeningSheet = false;
  bool _isOpeningSettings = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _openSettingsScreen() async {
    if (_isOpeningSettings) return;
    _isOpeningSettings = true;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const SettingsScreen(),
        ),
      );
    } finally {
      _isOpeningSettings = false;
    }
  }

  Future<void> _openPrimarySheet(bool isWallets) async {
    if (_isOpeningSheet) return;
    _isOpeningSheet = true;
    try {
      if (isWallets) {
        await showWalletFormSheet(context);
      } else {
        await showDebtFormSheet(context);
      }
    } finally {
      _isOpeningSheet = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(tabReselectTickProvider(3), (previous, next) {
      if (previous != null && next != previous) {
        triggerScrollToTopSafely(_scrollController);
      }
    });
    final tokens = context.arthaColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pillForeground = isDark ? tokens.textPrimary : tokens.actionOnPrimary;
    final subTab = ref.watch(walletsSubTabProvider);
    final isWallets = subTab == WalletsSubTab.wallets;

    final topPadding = MediaQuery.paddingOf(context).top;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 2.0);
    final collapsedHeight = 56.0 * textScale.clamp(1.0, 1.25);
    final expandedHeight = 112.0 + (textScale - 1.0) * 72.0;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: CustomScrollView(
        controller: _scrollController,
        slivers: [
          SliverPersistentHeader(
            pinned: true,
            delegate: ArthaCollapsibleHeaderDelegate(
              topPadding: topPadding,
              expandedHeight: expandedHeight,
              collapsedHeight: collapsedHeight,
              backgroundColor: tokens.mustard,
              foregroundColor: tokens.onAccent,
              eyebrow: 'ARTHA • MULTI-WALLET',
              title: 'Dompet & Utang',
              statusBarBackdropKey: 'status_bar_backdrop_wallets',
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilledButton(
                    key: isWallets
                        ? const Key('wallet_add_button')
                        : const Key('debt_add_button'),
                    style: FilledButton.styleFrom(
                      backgroundColor: tokens.onAccent,
                      foregroundColor: pillForeground,
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => _openPrimarySheet(isWallets),
                    child: Text(isWallets ? '+ Dompet' : '+ Utang'),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    key: const Key('wallets_settings_button'),
                    tooltip: 'Pengaturan',
                    icon: const Icon(Icons.settings_outlined),
                    color: tokens.onAccent,
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed: _openSettingsScreen,
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: _WalletsSegmentedToggle(
                selected: subTab,
                onChanged: (next) =>
                    ref.read(walletsSubTabProvider.notifier).select(next),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 112),
            sliver: SliverToBoxAdapter(
              child: isWallets ? const WalletsTabView() : const DebtsTabView(),
            ),
          ),
        ],
      ),
    );
  }
}

class _WalletsSegmentedToggle extends StatelessWidget {
  final WalletsSubTab selected;
  final ValueChanged<WalletsSubTab> onChanged;

  const _WalletsSegmentedToggle({
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;

    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: tokens.input,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SegmentPill(
              key: const Key('subtab_wallets'),
              label: 'Dompet',
              selected: selected == WalletsSubTab.wallets,
              onTap: () => onChanged(WalletsSubTab.wallets),
            ),
          ),
          Expanded(
            child: _SegmentPill(
              key: const Key('subtab_debts'),
              label: 'Utang',
              selected: selected == WalletsSubTab.debts,
              onTap: () => onChanged(WalletsSubTab.debts),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    return Material(
      color: selected ? tokens.actionPrimary : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 34),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          alignment: Alignment.center,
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
