import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/automation/pending_inbox_screen.dart';
import 'providers/automation_providers.dart';
import 'providers/database_providers.dart';

class ArthaApp extends ConsumerStatefulWidget {
  const ArthaApp({super.key});

  @override
  ConsumerState<ArthaApp> createState() => _ArthaAppState();
}

class _ArthaAppState extends ConsumerState<ArthaApp>
    with WidgetsBindingObserver {
  bool _isMaterializing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runRecurringScheduler();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _runRecurringScheduler();
    }
  }

  Future<void> _runRecurringScheduler() async {
    if (_isMaterializing || !mounted) return;
    _isMaterializing = true;
    try {
      await ref
          .read(recurringSchedulerServiceProvider)
          .materializeDueRules(DateTime.now());
    } catch (_) {
      // Abaikan error lifecycle saat DB ditutup pada teardown test.
    }
    if (!mounted) {
      _isMaterializing = false;
      return;
    }
    try {
      final bridge = ref.read(notificationBridgeServiceProvider);
      final config = await bridge.loadConfig();
      if (config.enabledPackages.isNotEmpty) {
        await bridge.setEnabledPackages(
          config.enabledPackages.toList()..sort(),
        );
      }
      await ref
          .read(notificationSyncServiceProvider)
          .syncBufferedNotifications();
      await ref.read(notificationPermissionProvider.notifier).refresh();
      await ref.read(postNotificationPermissionProvider.notifier).refresh();
      await syncRecurringAlarmsFromDatabase(
        ref.read(appDatabaseProvider),
        bridge,
      );
      final shouldOpenInbox = await bridge.consumeOpenPendingInboxFlag();
      if (shouldOpenInbox && mounted) {
        final navigator = ref
            .read(appRouterProvider)
            .routerDelegate
            .navigatorKey
            .currentState;
        navigator?.push(
          MaterialPageRoute<void>(
            builder: (_) => const PendingInboxScreen(),
          ),
        );
      }
    } catch (_) {
      // Aman di platform non-Android, izin belum diberikan, atau teardown test.
    } finally {
      _isMaterializing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: 'Artha',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        return _ArthaBrandSplashOverlay(
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}

/// Shows Artha's full logo lockup ("artha PERSONAL CASHFLOW") briefly at startup
/// so Android 12+ devices (whose OS splash crops to an icon circle) still present
/// the complete brand splash consistently.
class _ArthaBrandSplashOverlay extends StatefulWidget {
  final Widget child;

  const _ArthaBrandSplashOverlay({required this.child});

  @override
  State<_ArthaBrandSplashOverlay> createState() =>
      _ArthaBrandSplashOverlayState();
}

class _ArthaBrandSplashOverlayState extends State<_ArthaBrandSplashOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    );
    _opacity = Tween<double>(begin: 1, end: 0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.55, 1.0, curve: Curves.easeOutCubic),
      ),
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _dismissed = true);
      }
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed) return widget.child;

    final tokens = context.arthaColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final logoAsset = isDark
        ? 'assets/icon/splash_mark_dark.png'
        : 'assets/icon/splash_mark.png';

    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _opacity,
            builder: (context, splashContent) {
              return IgnorePointer(
                ignoring: _opacity.value < 1,
                child: Opacity(opacity: _opacity.value, child: splashContent),
              );
            },
            child: Material(
              color: tokens.canvas,
              child: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image.asset(
                            logoAsset,
                            width: 96,
                            height: 96,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.medium,
                            semanticLabel: 'Logo Artha',
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'artha',
                            style: TextStyle(
                              fontFamily: AppTheme.fontFamily,
                              fontSize: 40,
                              height: 1.05,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -1.4,
                              color: tokens.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'PERSONAL CASHFLOW',
                            style: TextStyle(
                              fontFamily: AppTheme.fontFamily,
                              fontSize: 12,
                              height: 1.2,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 3.4,
                              color: tokens.textSecondary,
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
      ],
    );
  }
}
