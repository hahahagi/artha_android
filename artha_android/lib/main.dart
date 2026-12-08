import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(await loadApp());
}

Future<Widget> loadApp() async {
  await initializeDateFormatting('id_ID');
  final mode = await ThemeModeNotifier.loadMode();
  return ProviderScope(
    overrides: [themeModeProvider.overrideWith(() => ThemeModeNotifier(mode))],
    child: const ArthaApp(),
  );
}
