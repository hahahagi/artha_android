import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class WalletsSettingsScreen extends ConsumerWidget {
  const WalletsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const SafeArea(
      child: Center(child: Text('Dompet & Pengaturan')),
    );
  }
}
