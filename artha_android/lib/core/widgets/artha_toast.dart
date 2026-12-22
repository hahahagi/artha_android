import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

enum ArthaToastType { success, error, info }

OverlayEntry? _activeToastEntry;

/// Displays a floating top toast inside the root [Overlay], ensuring it always
/// renders above modal bottom sheets and never overlaps bottom navigation or FAB.
void showArthaToast(
  BuildContext context,
  String message, {
  ArthaToastType type = ArthaToastType.success,
  Duration duration = const Duration(milliseconds: 2800),
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;

  if (type == ArthaToastType.success) {
    HapticFeedback.lightImpact();
  }

  _dismissActiveToast();

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _ArthaTopToastOverlay(
      message: message,
      type: type,
      duration: duration,
      onDismissed: () {
        if (identical(_activeToastEntry, entry)) {
          _activeToastEntry = null;
        }
        if (entry.mounted) {
          entry.remove();
        }
      },
    ),
  );

  _activeToastEntry = entry;
  overlay.insert(entry);
}

void _dismissActiveToast() {
  final current = _activeToastEntry;
  _activeToastEntry = null;
  if (current != null && current.mounted) {
    current.remove();
  }
}

class _ArthaTopToastOverlay extends StatefulWidget {
  final String message;
  final ArthaToastType type;
  final Duration duration;
  final VoidCallback onDismissed;

  const _ArthaTopToastOverlay({
    required this.message,
    required this.type,
    required this.duration,
    required this.onDismissed,
  });

  @override
  State<_ArthaTopToastOverlay> createState() => _ArthaTopToastOverlayState();
}

class _ArthaTopToastOverlayState extends State<_ArthaTopToastOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _fadeAnimation;
  Timer? _autoDismissTimer;
  bool _isDismissing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      reverseDuration: const Duration(milliseconds: 180),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );

    _controller.forward();
    _autoDismissTimer = Timer(widget.duration, _dismiss);
  }

  Future<void> _dismiss() async {
    if (_isDismissing || !mounted) return;
    _isDismissing = true;
    _autoDismissTimer?.cancel();
    await _controller.reverse();
    if (mounted) {
      widget.onDismissed();
    }
  }

  void _dismissImmediately() {
    if (_isDismissing) return;
    _isDismissing = true;
    _autoDismissTimer?.cancel();
    widget.onDismissed();
  }

  @override
  void dispose() {
    _autoDismissTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    final Color accentColor;
    final Color iconBgColor;
    final IconData iconData;
    switch (widget.type) {
      case ArthaToastType.success:
        accentColor = tokens.income;
        iconBgColor = tokens.incomeContainer;
        iconData = Icons.check_circle_rounded;
        break;
      case ArthaToastType.error:
        accentColor = tokens.expense;
        iconBgColor = tokens.expenseContainer;
        iconData = Icons.warning_amber_rounded;
        break;
      case ArthaToastType.info:
        accentColor = tokens.transfer;
        iconBgColor = tokens.transferContainer;
        iconData = Icons.info_rounded;
        break;
    }

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: SlideTransition(
            position: _slideAnimation,
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: Dismissible(
                key: ValueKey('artha_toast_${identityHashCode(widget)}'),
                direction: DismissDirection.up,
                onDismissed: (_) => _dismissImmediately(),
                child: Material(
                  color: tokens.card,
                  elevation: 4,
                  shadowColor: tokens.textPrimary.withValues(alpha: 0.14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: accentColor.withValues(alpha: 0.55),
                      width: 1.5,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: _dismiss,
                    child: Semantics(
                      liveRegion: true,
                      label: widget.message,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: iconBgColor,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                iconData,
                                size: 17,
                                color: accentColor,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                widget.message,
                                maxLines: 2,
                                softWrap: true,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodyMedium?.copyWith(
                                  height: 1.2,
                                  color: tokens.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
