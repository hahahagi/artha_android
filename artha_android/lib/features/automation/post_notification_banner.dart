import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/automation_providers.dart';

/// Compact single-row Android 13+ local notification permission banner.
class PostNotificationPermissionBanner extends ConsumerWidget {
  const PostNotificationPermissionBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final permissionAsync = ref.watch(postNotificationPermissionProvider);
    final isGranted = permissionAsync.value ?? true;
    if (isGranted) return const SizedBox.shrink();

    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      key: const Key('post_notif_permission_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: tokens.warningContainer,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tokens.warning.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.notifications_none_rounded,
            size: 20,
            color: tokens.warning,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Aktifkan notifikasi Artha',
              style: textTheme.labelMedium?.copyWith(
                color: tokens.warning,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            key: const Key('post_notif_allow_button'),
            style: FilledButton.styleFrom(
              backgroundColor: tokens.actionPrimary,
              foregroundColor: tokens.actionOnPrimary,
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            onPressed: () {
              ref
                  .read(postNotificationPermissionProvider.notifier)
                  .requestPermission();
            },
            child: const Text('Izinkan'),
          ),
        ],
      ),
    );
  }
}
