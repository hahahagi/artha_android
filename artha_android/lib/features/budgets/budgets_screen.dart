import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';

class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.arthaColors;
    return Scaffold(
      backgroundColor: tokens.tealSurface,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Budget Bulanan',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(color: tokens.onTeal),
          ),
        ),
      ),
    );
  }
}
