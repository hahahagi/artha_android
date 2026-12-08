import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../features/budgets/budgets_screen.dart';
import '../../features/dashboard/dashboard_screen.dart';
import '../../features/transactions/transaction_form_sheet.dart';
import '../../features/transactions/transactions_screen.dart';
import '../../features/wallets/wallets_settings_screen.dart';
import '../theme/app_theme.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/dashboard',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return ArthaShellScaffold(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dashboard',
                builder: (context, state) => const DashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/transactions',
                builder: (context, state) => const TransactionsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/budgets',
                builder: (context, state) => const BudgetsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/wallets',
                builder: (context, state) => const WalletsSettingsScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

class ArthaShellScaffold extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  const ArthaShellScaffold({super.key, required this.navigationShell});

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;

    return Scaffold(
      body: navigationShell,
      floatingActionButton: FloatingActionButton(
        key: const Key('fab_add_button'),
        onPressed: () {
          showModalBottomSheet<void>(
            context: context,
            useRootNavigator: true,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) => const TransactionFormSheet(),
          );
        },
        child: const Icon(Symbols.add_rounded, size: 24),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: tokens.input,
          border: Border(
            top: BorderSide(color: tokens.borderSubtle, width: 1),
          ),
        ),
        child: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: (index) {
            navigationShell.goBranch(
              index,
              initialLocation: index == navigationShell.currentIndex,
            );
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Symbols.home_rounded, fill: 0),
              selectedIcon: Icon(Symbols.home_rounded, fill: 1),
              label: 'Dashboard',
            ),
            NavigationDestination(
              icon: Icon(Symbols.receipt_long_rounded, fill: 0),
              selectedIcon: Icon(Symbols.receipt_long_rounded, fill: 1),
              label: 'Transaksi',
            ),
            NavigationDestination(
              icon: Icon(Symbols.bar_chart_rounded, fill: 0),
              selectedIcon: Icon(Symbols.bar_chart_rounded, fill: 1),
              label: 'Budget',
            ),
            NavigationDestination(
              icon: Icon(Symbols.account_balance_wallet_rounded, fill: 0),
              selectedIcon: Icon(
                Symbols.account_balance_wallet_rounded,
                fill: 1,
              ),
              label: 'Dompet',
            ),
          ],
        ),
      ),
    );
  }
}
