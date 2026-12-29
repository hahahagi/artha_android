import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/artha_error.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/artha_toast.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../data/database/app_database.dart';
import '../../data/notifications/notification_models.dart';
import '../../providers/automation_providers.dart';
import '../../providers/database_providers.dart';
import 'pending_verify_sheet.dart';

class PendingInboxScreen extends ConsumerStatefulWidget {
  const PendingInboxScreen({super.key});

  @override
  ConsumerState<PendingInboxScreen> createState() => _PendingInboxScreenState();
}

class _PendingInboxScreenState extends ConsumerState<PendingInboxScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(notificationBridgeServiceProvider)
          .clearPendingCaptureNotifications();
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final itemsAsync = ref.watch(pendingInboxProvider);

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(title: const Text('Antrean Verifikasi')),
      body: SafeArea(
        top: false,
        child: itemsAsync.when(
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
          data: (items) {
            if (items.isEmpty) {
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
                          Icons.check_circle_outline_rounded,
                          size: 32,
                          color: tokens.income,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Semua transaksi sudah diverifikasi',
                          textAlign: TextAlign.center,
                          style: textTheme.titleSmall,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = items[index];
                return _PendingItemCard(
                  item: item,
                  onReview: () => showPendingVerifySheet(context, item: item),
                  onDismiss: () async {
                    try {
                      await ref
                          .read(appDatabaseProvider)
                          .pendingInboxDao
                          .dismissPendingItem(item.id);
                      if (!context.mounted) return;
                      showArthaToast(context, 'Item diabaikan.');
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
    );
  }
}

class _PendingItemCard extends StatelessWidget {
  final PendingTransaction item;
  final VoidCallback onReview;
  final VoidCallback onDismiss;

  const _PendingItemCard({
    required this.item,
    required this.onReview,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final sourceLabel = item.source == 'recurring'
        ? 'Rutin'
        : resolveFinancialAppName(item.sourceAppPackage);
    final occurredAt = DateTime.fromMillisecondsSinceEpoch(item.occurredAt);
    final Color amountColor;
    final String amountText;
    if (item.type == 'income') {
      amountColor = tokens.income;
      amountText = formatRupiah(item.amount, forcePlusSign: true);
    } else if (item.type == 'transfer') {
      amountColor = tokens.transfer;
      amountText = formatRupiah(item.amount);
    } else {
      amountColor = tokens.expense;
      amountText = formatRupiah(-item.amount);
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: tokens.subtle,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  sourceLabel,
                  style: textTheme.labelSmall?.copyWith(
                    color: tokens.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                formatIndonesianBackupTimestamp(occurredAt),
                style: textTheme.labelSmall?.copyWith(
                  color: tokens.textSecondary,
                  fontFeatures: amountFontFeatures,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            item.note.isNotEmpty
                ? item.note
                : (item.rawText ?? 'Transaksi perlu ditinjau'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            amountText,
            softWrap: false,
            style: textTheme.titleSmall?.copyWith(
              color: amountColor,
              fontFeatures: amountFontFeatures,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton(
                key: Key('pending_review_${item.id}'),
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.actionPrimary,
                  foregroundColor: tokens.actionOnPrimary,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                onPressed: onReview,
                child: const Text('Tinjau'),
              ),
              TextButton(
                key: Key('pending_dismiss_${item.id}'),
                style: TextButton.styleFrom(
                  foregroundColor: tokens.textSecondary,
                  minimumSize: const Size(0, 36),
                ),
                onPressed: onDismiss,
                child: const Text('Abaikan'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
