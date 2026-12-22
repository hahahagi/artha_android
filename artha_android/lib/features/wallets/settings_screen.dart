import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'settings_section.dart';

/// Standalone Settings screen opened from the gear icon in `Dompet & Utang`.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        title: const Text('Pengaturan'),
      ),
      body: const SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 32),
          child: SettingsSection(),
        ),
      ),
    );
  }
}
