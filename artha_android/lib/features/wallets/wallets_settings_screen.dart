import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../providers/debt_providers.dart';
import '../debts/debt_form_sheet.dart';
import '../debts/debts_tab_view.dart';
import 'wallets_tab_view.dart';

class WalletsSettingsScreen extends ConsumerWidget {
  const WalletsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final subTab = ref.watch(walletsSubTabProvider);
    final isWallets = subTab == WalletsSubTab.wallets;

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
                              key: isWallets
                                  ? const Key('wallet_add_button')
                                  : const Key('debt_add_button'),
                              style: FilledButton.styleFrom(
                                backgroundColor: tokens.actionPrimary,
                                foregroundColor: tokens.actionOnPrimary,
                                minimumSize: const Size(0, 40),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                shape: const StadiumBorder(),
                              ),
                              onPressed: () => isWallets
                                  ? showWalletFormSheet(context)
                                  : showDebtFormSheet(context),
                              child: Text(isWallets ? '+ Dompet' : '+ Utang'),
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
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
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
