import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/artha_error.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/artha_toast.dart';
import '../../data/database/app_database.dart';
import '../../providers/automation_providers.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/database_providers.dart';
import 'post_notification_banner.dart';
import 'recurring_rule_form_sheet.dart';

class RecurringRulesScreen extends ConsumerWidget {
  final DateTime? referenceDate;

  const RecurringRulesScreen({super.key, this.referenceDate});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final rulesAsync = ref.watch(recurringRulesProvider);
    final wallets = ref.watch(activeWalletsProvider).value ?? const [];
    final walletNames = {for (final w in wallets) w.wallet.id: w.wallet.name};

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        title: const Text('Transaksi Rutin'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              key: const Key('recurring_add_button'),
              style: FilledButton.styleFrom(
                backgroundColor: tokens.actionPrimary,
                foregroundColor: tokens.actionOnPrimary,
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              onPressed: () => showRecurringRuleFormSheet(
                context,
                referenceDate: referenceDate,
              ),
              child: const Text('+ Jadwal'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: PostNotificationPermissionBanner(),
            ),
            Expanded(
              child: rulesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                formatUserError(err),
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(color: tokens.expense),
              ),
            ),
          ),
          data: (rules) {
            if (rules.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: tokens.card,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: tokens.borderSubtle),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.event_repeat_rounded,
                          size: 32,
                          color: tokens.textSecondary,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Belum ada jadwal transaksi rutin',
                          textAlign: TextAlign.center,
                          style: textTheme.titleSmall,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Tambahkan pemasukan atau tagihan bulanan agar tidak terlewat.',
                          textAlign: TextAlign.center,
                          style: textTheme.labelMedium,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              itemCount: rules.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final rule = rules[index];
                return _RecurringRuleCard(
                  rule: rule,
                  walletName: walletNames[rule.walletId],
                  onTap: () => showRecurringRuleFormSheet(
                    context,
                    existing: rule,
                  ),
                  onToggle: (active) async {
                    final db = ref.read(appDatabaseProvider);
                    final bridge = ref.read(notificationBridgeServiceProvider);
                    try {
                      await db.recurringDao.setRuleActive(rule.id, active);
                      unawaited(syncRecurringAlarmsSafely(db, bridge));
                    } catch (e) {
                      if (!context.mounted) return;
                      showArthaToast(
                        context,
                        formatUserError(e),
                        type: ArthaToastType.error,
                      );
                    }
                  },
                );
              },
            );
          },
        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecurringRuleCard extends StatelessWidget {
  final RecurringRule rule;
  final String? walletName;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;

  const _RecurringRuleCard({
    required this.rule,
    required this.walletName,
    required this.onTap,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final isIncome = rule.type == 'income';
    final amountColor = isIncome ? tokens.income : tokens.expense;
    final amountText = isIncome
        ? formatRupiah(rule.amount, forcePlusSign: true)
        : formatRupiah(-rule.amount);
    final dayText = rule.dayOfMonth.toString().padLeft(2, '0');
    final modeLabel = rule.autoPost ? 'Otomatis' : 'Verifikasi';

    return Material(
      color: tokens.card,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: tokens.borderSubtle),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      rule.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: rule.isActive
                            ? tokens.textPrimary
                            : tokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          walletName != null
                              ? 'Setiap tgl $dayText • $walletName'
                              : 'Setiap tgl $dayText',
                          style: textTheme.labelMedium?.copyWith(
                            fontFeatures: amountFontFeatures,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.subtle,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            modeLabel,
                            style: textTheme.labelSmall?.copyWith(
                              color: tokens.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      amountText,
                      softWrap: false,
                      style: textTheme.titleSmall?.copyWith(
                        color: rule.isActive
                            ? amountColor
                            : tokens.textSecondary,
                        fontFeatures: amountFontFeatures,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Switch(
                value: rule.isActive,
                onChanged: onToggle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
