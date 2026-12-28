import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/artha_error.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/month_period.dart';
import '../../core/widgets/artha_toast.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../data/database/daos/debt_dao.dart';
import '../../data/database/daos/transaction_dao.dart';
import '../../data/database/daos/wallet_dao.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/database_providers.dart';
import '../../providers/debt_providers.dart';
import '../../providers/navigation_providers.dart';
import '../../providers/transaction_providers.dart';
import '../debts/debt_detail_sheet.dart';
import '../export/statement_export_sheet.dart';
import 'transaction_form_sheet.dart';

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  late final TextEditingController _searchController;
  final ScrollController _scrollController = ScrollController();
  final FocusNode _searchFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _focusSearchField() async {
    if (_scrollController.hasClients && _scrollController.offset > 0) {
      await _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
    if (mounted) {
      _searchFocusNode.requestFocus();
    }
  }

  Future<void> _openQuickMonthPickerSheet(
    BuildContext context,
    TransactionFilter filter,
  ) async {
    final tokens = context.arthaColors;
    final notifier = ref.read(transactionFilterProvider.notifier);
    await showModalBottomSheet<void>(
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
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Pilih Bulan',
                  style: Theme.of(sheetCtx).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                ListTile(
                  leading: const Icon(Icons.chevron_left_rounded),
                  title: const Text('Bulan sebelumnya'),
                  onTap: () {
                    notifier.previousMonth();
                    Navigator.of(sheetCtx).pop();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.chevron_right_rounded),
                  title: const Text('Bulan berikutnya'),
                  onTap: () {
                    notifier.nextMonth();
                    Navigator.of(sheetCtx).pop();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.today_rounded),
                  title: const Text('Bulan ini'),
                  onTap: () {
                    notifier.setPeriod(MonthPeriod.current());
                    Navigator.of(sheetCtx).pop();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.date_range_rounded),
                  title: const Text('Semua bulan'),
                  selected: filter.period == null,
                  onTap: () {
                    notifier.setPeriod(null);
                    Navigator.of(sheetCtx).pop();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(tabReselectTickProvider(1), (previous, next) {
      if (previous != null && next != previous) {
        triggerScrollToTopSafely(_scrollController);
      }
    });
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final filter = ref.watch(transactionFilterProvider);
    final txAsync = ref.watch(filteredTransactionsProvider);
    final walletsAsync = ref.watch(activeWalletsProvider);
    final wallets = walletsAsync.value ?? const <WalletWithBalance>[];

    final searchText = filter.searchQuery ?? '';
    if (_searchController.text != searchText &&
        !FocusScope.of(context).hasPrimaryFocus) {
      _searchController.text = searchText;
    }

    final selectedWalletName = filter.walletId == null
        ? 'Semua Dompet'
        : wallets
                  .where((w) => w.wallet.id == filter.walletId)
                  .firstOrNull
                  ?.wallet
                  .name ??
              'Dompet';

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
              backgroundColor: tokens.coral,
              foregroundColor: tokens.onAccent,
              eyebrow: 'ARTHA • CATATAN',
              title: 'Riwayat Transaksi',
              statusBarBackdropKey: 'status_bar_backdrop_transactions',
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: const Key('tx_export_button'),
                    tooltip: 'Ekspor Mutasi',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    color: tokens.onAccent,
                    onPressed: () => showStatementExportSheet(
                      context,
                      initialMonth: filter.period?.startInclusive(),
                    ),
                    icon: const Icon(Icons.file_download_outlined),
                  ),
                  ArthaMonthPill(
                    label: filter.period?.shortYearLabel ?? 'Semua',
                    backgroundColor: tokens.onAccent.withValues(alpha: 0.14),
                    foregroundColor: tokens.onAccent,
                    onPrevious: () => ref
                        .read(transactionFilterProvider.notifier)
                        .previousMonth(),
                    onNext: () =>
                        ref.read(transactionFilterProvider.notifier).nextMonth(),
                  ),
                ],
              ),
              collapsedRow: Row(
                children: [
                  Flexible(
                    child: Material(
                      color: tokens.onAccent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                      child: InkWell(
                        key: const Key('tx_collapsed_month_button'),
                        borderRadius: BorderRadius.circular(999),
                        onTap: () =>
                            _openQuickMonthPickerSheet(context, filter),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 40),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.calendar_today_rounded,
                                  size: 16,
                                  color: tokens.onAccent,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    filter.period?.shortYearLabel ?? 'Semua',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.labelMedium?.copyWith(
                                      color: tokens.onAccent,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 18,
                                  color: tokens.onAccent,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    key: const Key('tx_collapsed_export_button'),
                    tooltip: 'Ekspor Mutasi',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    color: tokens.onAccent,
                    onPressed: () => showStatementExportSheet(
                      context,
                      initialMonth: filter.period?.startInclusive(),
                    ),
                    icon: const Icon(Icons.file_download_outlined),
                  ),
                  IconButton(
                    key: const Key('tx_collapsed_search_button'),
                    tooltip: 'Cari transaksi',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    color: tokens.onAccent,
                    onPressed: _focusSearchField,
                    icon: const Icon(Icons.search_rounded),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Container(
                height: 44,
                decoration: BoxDecoration(
                  color: tokens.card,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: tokens.borderSubtle,
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: tokens.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        key: const Key('tx_search_field'),
                        controller: _searchController,
                        focusNode: _searchFocusNode,
                        onChanged: (value) => ref
                            .read(transactionFilterProvider.notifier)
                            .setSearchQuery(value),
                        style: textTheme.bodyMedium,
                        decoration: const InputDecoration(
                          hintText: 'Cari catatan, kategori, dompet...',
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    if (searchText.isNotEmpty)
                      IconButton(
                        onPressed: () {
                          _searchController.clear();
                          ref
                              .read(transactionFilterProvider.notifier)
                              .setSearchQuery('');
                        },
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 18,
                        ),
                        color: tokens.textSecondary,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: 36,
                        ),
                        tooltip: 'Bersihkan pencarian',
                      ),
                  ],
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(
                children: [
                  _FilterChipPill(
                    label: selectedWalletName,
                    selected: filter.walletId != null,
                    trailingIcon: Icons.keyboard_arrow_down_rounded,
                    onTap: () => _openWalletFilterPicker(
                      context,
                      ref,
                      wallets,
                      filter.walletId,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _FilterChipPill(
                    label: 'Semua',
                    selected: filter.type == null,
                    onTap: () => ref
                        .read(transactionFilterProvider.notifier)
                        .setType(null),
                  ),
                  const SizedBox(width: 8),
                  _FilterChipPill(
                    label: 'Keluar',
                    selected: filter.type == 'expense',
                    onTap: () => ref
                        .read(transactionFilterProvider.notifier)
                        .setType('expense'),
                  ),
                  const SizedBox(width: 8),
                  _FilterChipPill(
                    label: 'Masuk',
                    selected: filter.type == 'income',
                    onTap: () => ref
                        .read(transactionFilterProvider.notifier)
                        .setType('income'),
                  ),
                  const SizedBox(width: 8),
                  _FilterChipPill(
                    label: 'Transfer',
                    selected: filter.type == 'transfer',
                    onTap: () => ref
                        .read(transactionFilterProvider.notifier)
                        .setType('transfer'),
                  ),
                ],
              ),
            ),
          ),
          txAsync.when(
            loading: () => SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                child: Container(
                  height: 140,
                  decoration: BoxDecoration(
                    color: tokens.subtle,
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
              ),
            ),
            error: (err, _) => SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Gagal memuat transaksi: $err'),
                ),
              ),
            ),
            data: (items) {
              if (items.isEmpty) {
                final hasActiveFilter =
                    filter.walletId != null ||
                    filter.type != null ||
                    (filter.searchQuery?.trim().isNotEmpty ?? false);
                return SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
                    child: Center(
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: tokens.card,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: tokens.borderSubtle),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: tokens.subtle,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                Icons.receipt_long_rounded,
                                size: 26,
                                color: tokens.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              hasActiveFilter
                                  ? 'Tidak ada transaksi yang cocok'
                                  : 'Belum ada transaksi di bulan ini',
                              textAlign: TextAlign.center,
                              style: textTheme.titleMedium,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              hasActiveFilter
                                  ? 'Ubah kata kunci pencarian atau reset filter untuk melihat transaksi lainnya.'
                                  : 'Tap tombol + di pojok kanan bawah untuk mencatat transaksi pertamamu.',
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall,
                            ),
                            if (hasActiveFilter) ...[
                              const SizedBox(height: 16),
                              OutlinedButton(
                                onPressed: () {
                                  _searchController.clear();
                                  ref
                                      .read(transactionFilterProvider.notifier)
                                      .resetAll();
                                },
                                child: const Text('Reset Filter'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }

              final groups = groupTransactionsByLocalDate(
                items,
                selectedWalletId: filter.walletId,
              );
              return SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 104),
                sliver: SliverList.separated(
                  itemCount: groups.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 16),
                  itemBuilder: (context, index) {
                    final group = groups[index];
                    final netColor = group.netCashflow > 0
                        ? tokens.income
                        : group.netCashflow < 0
                        ? tokens.expense
                        : tokens.textSecondary;
                    final netText = group.netCashflow > 0
                        ? formatRupiah(group.netCashflow, forcePlusSign: true)
                        : formatRupiah(group.netCashflow);

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  formatIndonesianDayHeader(group.date),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.labelMedium?.copyWith(
                                    color: tokens.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                netText,
                                softWrap: false,
                                style: textTheme.labelMedium?.copyWith(
                                  color: netColor,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: amountFontFeatures,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          decoration: BoxDecoration(
                            color: tokens.card,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: tokens.borderSubtle),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              for (var i = 0; i < group.items.length; i++) ...[
                                ArthaTxRow(
                                  detail: group.items[i],
                                  onTap: () => showTransactionDetailSheet(
                                    context,
                                    ref,
                                    group.items[i],
                                  ),
                                ),
                                if (i < group.items.length - 1)
                                  Divider(
                                    height: 1,
                                    thickness: 1,
                                    color: tokens.borderSubtle,
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _openWalletFilterPicker(
    BuildContext context,
    WidgetRef ref,
    List<WalletWithBalance> wallets,
    int? selectedWalletId,
  ) async {
    final tokens = context.arthaColors;
    final chosen = await showModalBottomSheet<int?>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: tokens.canvas,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        final maxSheetHeight = MediaQuery.sizeOf(sheetCtx).height * 0.72;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxSheetHeight),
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
                    'Filter Dompet',
                    style: Theme.of(sheetCtx).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            leading: Icon(
                              Icons.account_balance_wallet_rounded,
                              color: tokens.textPrimary,
                            ),
                            title: const Text('Semua Dompet'),
                            trailing: selectedWalletId == null
                                ? Icon(
                                    Icons.check_rounded,
                                    color: tokens.income,
                                  )
                                : null,
                            onTap: () => Navigator.of(sheetCtx).pop(-1),
                          ),
                          for (final item in wallets)
                            ListTile(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              leading: Icon(
                                resolveArthaIcon(item.wallet.iconName),
                                color: parseHexColor(item.wallet.colorHex),
                              ),
                              title: Text(item.wallet.name),
                              subtitle: Text(
                                walletTypeDisplayLabel(item.wallet.type),
                              ),
                              trailing: selectedWalletId == item.wallet.id
                                  ? Icon(
                                      Icons.check_rounded,
                                      color: tokens.income,
                                    )
                                  : null,
                              onTap: () =>
                                  Navigator.of(sheetCtx).pop(item.wallet.id),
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

    if (chosen == null) return;
    ref
        .read(transactionFilterProvider.notifier)
        .setWallet(chosen == -1 ? null : chosen);
  }
}

@visibleForTesting
class DayTransactionGroup {
  final DateTime date;
  final List<TransactionDetail> items;
  final int netCashflow;

  const DayTransactionGroup({
    required this.date,
    required this.items,
    required this.netCashflow,
  });
}

@visibleForTesting
List<DayTransactionGroup> groupTransactionsByLocalDate(
  List<TransactionDetail> items, {
  int? selectedWalletId,
}) {
  final grouped = <DateTime, List<TransactionDetail>>{};
  for (final item in items) {
    final dt = DateTime.fromMillisecondsSinceEpoch(
      item.transaction.transactionDate,
    );
    final key = DateTime(dt.year, dt.month, dt.day);
    grouped.putIfAbsent(key, () => []).add(item);
  }

  return grouped.entries.map((entry) {
    var net = 0;
    for (final detail in entry.value) {
      final tx = detail.transaction;
      if (tx.type == 'income' || tx.type == 'debt_in') {
        if (selectedWalletId == null || tx.walletId == selectedWalletId) {
          net += tx.amount;
        }
      } else if (tx.type == 'expense' || tx.type == 'debt_out') {
        if (selectedWalletId == null || tx.walletId == selectedWalletId) {
          net -= tx.amount;
        }
      } else if (tx.type == 'transfer') {
        final admin = detail.linkedAdminFee;
        if (selectedWalletId == null) {
          if (admin != null) {
            net -= admin.amount;
          }
        } else if (tx.walletId == selectedWalletId) {
          net -= tx.amount;
          if (admin != null && admin.walletId == selectedWalletId) {
            net -= admin.amount;
          }
        } else if (tx.destinationWalletId == selectedWalletId) {
          net += tx.amount;
          if (admin != null && admin.walletId == selectedWalletId) {
            net -= admin.amount;
          }
        }
      }
    }
    return DayTransactionGroup(
      date: entry.key,
      items: entry.value,
      netCashflow: net,
    );
  }).toList();
}

class _FilterChipPill extends StatelessWidget {
  final String label;
  final bool selected;
  final IconData? trailingIcon;
  final VoidCallback onTap;

  const _FilterChipPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.trailingIcon,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final bg = selected ? tokens.actionPrimary : tokens.subtle;
    final fg = selected ? tokens.actionOnPrimary : tokens.textPrimary;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (trailingIcon != null) ...[
                const SizedBox(width: 4),
                Icon(trailingIcon, size: 18, color: fg),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showTransactionDetailSheet(
  BuildContext context,
  WidgetRef ref,
  TransactionDetail detail,
) async {
  final tokens = context.arthaColors;
  final textTheme = Theme.of(context).textTheme;
  final tx = detail.transaction;
  final date = DateTime.fromMillisecondsSinceEpoch(tx.transactionDate);
  final isTransfer = tx.type == 'transfer';
  final isIncome = tx.type == 'income';
  final isDebtTx = tx.type == 'debt_in' || tx.type == 'debt_out';
  final isDebtIn = tx.type == 'debt_in';
  final String debtLabel = detail.debt?.direction == 'receivable'
      ? 'Piutang'
      : (detail.debt?.direction == 'payable'
            ? 'Utang'
            : (isDebtIn ? 'Utang' : 'Piutang'));

  final String typeLabel = isTransfer
      ? 'Transfer Antar Dompet'
      : isDebtTx
      ? debtLabel
      : isIncome
      ? 'Pemasukan'
      : 'Pengeluaran';

  final Color accentColor = (isTransfer || isDebtTx)
      ? tokens.transfer
      : isIncome
      ? tokens.income
      : tokens.expense;

  final Color containerColor = (isTransfer || isDebtTx)
      ? tokens.transferContainer
      : isIncome
      ? tokens.incomeContainer
      : tokens.expenseContainer;

  final String formattedAmount = isTransfer
      ? formatRupiah(tx.amount)
      : (isIncome || isDebtIn)
      ? formatRupiah(tx.amount, forcePlusSign: true)
      : formatRupiah(-tx.amount);

  await showModalBottomSheet<void>(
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
            maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.9,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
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
              const SizedBox(height: 16),
              Row(
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: containerColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        typeLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelMedium?.copyWith(
                          color: accentColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: () => Navigator.of(sheetCtx).pop(),
                    icon: const Icon(Icons.close_rounded),
                    tooltip: 'Tutup',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                formattedAmount,
                style: textTheme.displayMedium?.copyWith(
                  color: accentColor,
                  fontFeatures: amountFontFeatures,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: tokens.card,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: tokens.borderSubtle),
                ),
                child: Column(
                  children: [
                    _DetailInfoRow(
                      label: isTransfer ? 'Alur Dompet' : 'Dompet',
                      value: isTransfer
                          ? '${detail.wallet.name} -> ${detail.destinationWallet?.name ?? '?'}'
                          : detail.wallet.name,
                    ),
                    if (!isTransfer && !isDebtTx) ...[
                      const SizedBox(height: 10),
                      _DetailInfoRow(
                        label: 'Kategori',
                        value: detail.category?.name ?? '-',
                      ),
                    ],
                    if (detail.debt != null) ...[
                      const SizedBox(height: 10),
                      _DetailInfoRow(
                        label: 'Pihak',
                        value: detail.debt!.partyName,
                      ),
                      const SizedBox(height: 10),
                      _DetailInfoRow(
                        label: 'Jenis Catatan',
                        value: tx.debtEntryKind == 'disbursement'
                            ? 'Pencairan Awal'
                            : 'Pembayaran / Cicilan',
                      ),
                    ],
                    if (detail.linkedAdminFee != null) ...[
                      const SizedBox(height: 10),
                      _DetailInfoRow(
                        label: 'Biaya Admin',
                        value: formatRupiah(detail.linkedAdminFee!.amount),
                      ),
                    ],
                    const SizedBox(height: 10),
                    _DetailInfoRow(
                      label: 'Tanggal',
                      value: formatIndonesianShortDate(date),
                    ),
                    if (tx.note != null && tx.note!.trim().isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _DetailInfoRow(label: 'Catatan', value: tx.note!.trim()),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  if (tx.debtId == null) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          Navigator.of(sheetCtx).pop();
                          await showModalBottomSheet<void>(
                            context: context,
                            useRootNavigator: true,
                            useSafeArea: true,
                            isScrollControlled: true,
                            backgroundColor: Colors.transparent,
                            builder: (_) =>
                                TransactionFormSheet(existing: detail),
                          );
                        },
                        icon: const Icon(Icons.edit_rounded, size: 18),
                        label: const Text('Edit'),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  if (tx.debtEntryKind == 'disbursement' && tx.debtId != null)
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('tx_manage_debt_button'),
                        onPressed: () async {
                          final debtDao = ref.read(debtDaoProvider);
                          final debtId = tx.debtId!;
                          final DebtWithProgress? debtItem = await debtDao
                              .watchDebtById(debtId)
                              .first;
                          if (sheetCtx.mounted) {
                            Navigator.of(sheetCtx).pop();
                          }
                          if (!context.mounted) return;
                          if (debtItem == null) {
                            showArthaToast(
                              context,
                              'Catatan utang tidak ditemukan.',
                              type: ArthaToastType.error,
                            );
                            return;
                          }
                          await showDebtDetailSheet(context, debtItem);
                        },
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: const Text(
                          'Kelola di Detail Utang',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  else
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: tokens.expense,
                          foregroundColor: tokens.card,
                        ),
                        onPressed: () async {
                          final confirmed = await showDialog<bool>(
                            context: sheetCtx,
                            builder: (dialogCtx) => AlertDialog(
                              title: const Text('Hapus Transaksi?'),
                              content: Text(
                                detail.linkedAdminFee != null
                                    ? 'Transfer beserta biaya admin terkait (${formatRupiah(detail.linkedAdminFee!.amount)}) akan dihapus permanen.'
                                    : 'Transaksi ini akan dihapus permanen dan saldo dompet akan disesuaikan otomatis.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.of(dialogCtx).pop(false),
                                  child: const Text('Batal'),
                                ),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: tokens.expense,
                                    foregroundColor: tokens.card,
                                  ),
                                  onPressed: () =>
                                      Navigator.of(dialogCtx).pop(true),
                                  child: const Text('Hapus'),
                                ),
                              ],
                            ),
                          );

                          if (confirmed != true) return;
                          try {
                            await ref
                                .read(appDatabaseProvider)
                                .transactionDao
                                .deleteTransaction(tx.id);
                            if (context.mounted) {
                              showArthaToast(
                                context,
                                'Transaksi berhasil dihapus.',
                              );
                            }
                            if (sheetCtx.mounted) {
                              Navigator.of(sheetCtx).pop();
                            }
                          } catch (e) {
                            if (sheetCtx.mounted) {
                              Navigator.of(sheetCtx).pop();
                            }
                            if (context.mounted) {
                              final isDisbursement =
                                  tx.debtEntryKind == 'disbursement';
                              showArthaToast(
                                context,
                                isDisbursement
                                    ? 'Pencairan awal tidak dapat dihapus langsung. Hapus atau arsipkan catatan utang di tab Dompet > Utang.'
                                    : 'Gagal menghapus transaksi: ${formatUserError(e)}',
                                type: ArthaToastType.error,
                              );
                            }
                          }
                        },
                        icon: const Icon(Icons.delete_rounded, size: 18),
                        label: const Text('Hapus'),
                      ),
                    ),
                ],
              ),
            ],
          ),
          ),
        ),
      );
    },
  );
}

class _DetailInfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailInfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 96,
          child: Text(label, style: textTheme.labelMedium),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
