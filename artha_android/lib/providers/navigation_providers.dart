import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/legacy.dart';

/// Incremented each time a user re-taps the currently active bottom nav tab.
final tabReselectTickProvider = StateProvider.family<int, int>(
  (ref, tabIndex) => 0,
);

/// Safely animates [controller] back to offset `0` if it is attached and scrolled.
void triggerScrollToTopSafely(ScrollController controller) {
  if (!controller.hasClients) return;
  if (controller.positions.length != 1) return;
  if (controller.offset <= 0) return;

  controller.animateTo(
    0,
    duration: const Duration(milliseconds: 280),
    curve: Curves.easeOutCubic,
  );
}
