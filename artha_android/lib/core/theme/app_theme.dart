import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Enforces aligned tabular figures on all Rupiah amounts and percentages (`DESIGN.md` §3).
const List<FontFeature> amountFontFeatures = [FontFeature.tabularFigures()];

class ThemeModeNotifier extends Notifier<ThemeMode> {
  ThemeModeNotifier([this._initialMode = ThemeMode.system]);

  static const _key = 'theme_mode';
  static const _channel = MethodChannel('id.hagi.artha/theme');
  final ThemeMode _initialMode;

  static Future<ThemeMode> loadMode() async {
    try {
      final values = await SharedPreferencesAsync().getAll(allowList: {_key});
      final mode = ThemeMode.values.firstWhere(
        (mode) => mode.name == values[_key],
        orElse: () => ThemeMode.system,
      );
      unawaited(_syncNativeNightMode(mode));
      return mode;
    } on PlatformException catch (error) {
      debugPrint('Gagal membaca tema: $error');
      return ThemeMode.system;
    }
  }

  static Future<void> _syncNativeNightMode(ThemeMode mode) async {
    try {
      await _channel.invokeMethod<void>('setApplicationNightMode', {
        'mode': mode.name,
      });
    } on MissingPluginException {
      // Abaikan pada unit/widget test tanpa host Android.
    } on PlatformException catch (error) {
      debugPrint('Gagal menyelaraskan tema native: $error');
    }
  }

  @override
  ThemeMode build() => _initialMode;

  Future<void> setMode(ThemeMode mode) async {
    await SharedPreferencesAsync().setString(_key, mode.name);
    unawaited(_syncNativeNightMode(mode));
    state = mode;
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

@immutable
class ArthaColors extends ThemeExtension<ArthaColors> {
  final Color canvas;
  final Color card;
  final Color subtle;
  final Color input;
  final Color borderSubtle;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color actionPrimary;
  final Color actionOnPrimary;
  final Color tealSurface;
  final Color tealSubtle;
  final Color onTeal;
  final Color coral;
  final Color mustard;
  final Color onAccent;
  final Color income;
  final Color incomeContainer;
  final Color expense;
  final Color expenseContainer;
  final Color warning;
  final Color warningContainer;
  final Color transfer;
  final Color transferContainer;

  const ArthaColors({
    required this.canvas,
    required this.card,
    required this.subtle,
    required this.input,
    required this.borderSubtle,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.actionPrimary,
    required this.actionOnPrimary,
    required this.tealSurface,
    required this.tealSubtle,
    required this.onTeal,
    required this.coral,
    required this.mustard,
    required this.onAccent,
    required this.income,
    required this.incomeContainer,
    required this.expense,
    required this.expenseContainer,
    required this.warning,
    required this.warningContainer,
    required this.transfer,
    required this.transferContainer,
  });

  static const light = ArthaColors(
    canvas: Color(0xFFFAFCE8),
    card: Color(0xFFFFFFFF),
    subtle: Color(0xFFEEF2D9),
    input: Color(0xFFE7ECDC),
    borderSubtle: Color(0xFFD8DEC3),
    borderStrong: Color(0xFF6C7360),
    textPrimary: Color(0xFF1A1D1B),
    textSecondary: Color(0xFF545B54),
    actionPrimary: Color(0xFF1A1D1B),
    actionOnPrimary: Color(0xFFFAFCE8),
    tealSurface: Color(0xFF34796B),
    tealSubtle: Color(0xFF296357),
    onTeal: Color(0xFFFAFCE8),
    coral: Color(0xFFEC6280),
    mustard: Color(0xFFF0AE31),
    onAccent: Color(0xFF1A1D1B),
    income: Color(0xFF1F6E58),
    incomeContainer: Color(0xFFDFF2EA),
    expense: Color(0xFFC22E4D),
    expenseContainer: Color(0xFFFCE6EB),
    warning: Color(0xFF925B00),
    warningContainer: Color(0xFFFDF2D6),
    transfer: Color(0xFF2B617A),
    transferContainer: Color(0xFFE2F0F5),
  );

  static const dark = ArthaColors(
    canvas: Color(0xFF141917),
    card: Color(0xFF1D2421),
    subtle: Color(0xFF262F2B),
    input: Color(0xFF2C3632),
    borderSubtle: Color(0xFF36433D),
    borderStrong: Color(0xFF7E9188),
    textPrimary: Color(0xFFF3F6E6),
    textSecondary: Color(0xFFA4B0A8),
    actionPrimary: Color(0xFFF3F6E6),
    actionOnPrimary: Color(0xFF141917),
    tealSurface: Color(0xFF193832),
    tealSubtle: Color(0xFF224A42),
    onTeal: Color(0xFFF3F6E6),
    coral: Color(0xFFE06B85),
    mustard: Color(0xFFE5AC41),
    onAccent: Color(0xFF141917),
    income: Color(0xFF63D2A6),
    incomeContainer: Color(0xFF1A382E),
    expense: Color(0xFFF5849B),
    expenseContainer: Color(0xFF3E1F27),
    warning: Color(0xFFF2BE59),
    warningContainer: Color(0xFF3A2D15),
    transfer: Color(0xFF78C2E0),
    transferContainer: Color(0xFF19323D),
  );

  @override
  ArthaColors copyWith({
    Color? canvas,
    Color? card,
    Color? subtle,
    Color? input,
    Color? borderSubtle,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? actionPrimary,
    Color? actionOnPrimary,
    Color? tealSurface,
    Color? tealSubtle,
    Color? onTeal,
    Color? coral,
    Color? mustard,
    Color? onAccent,
    Color? income,
    Color? incomeContainer,
    Color? expense,
    Color? expenseContainer,
    Color? warning,
    Color? warningContainer,
    Color? transfer,
    Color? transferContainer,
  }) {
    return ArthaColors(
      canvas: canvas ?? this.canvas,
      card: card ?? this.card,
      subtle: subtle ?? this.subtle,
      input: input ?? this.input,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      actionPrimary: actionPrimary ?? this.actionPrimary,
      actionOnPrimary: actionOnPrimary ?? this.actionOnPrimary,
      tealSurface: tealSurface ?? this.tealSurface,
      tealSubtle: tealSubtle ?? this.tealSubtle,
      onTeal: onTeal ?? this.onTeal,
      coral: coral ?? this.coral,
      mustard: mustard ?? this.mustard,
      onAccent: onAccent ?? this.onAccent,
      income: income ?? this.income,
      incomeContainer: incomeContainer ?? this.incomeContainer,
      expense: expense ?? this.expense,
      expenseContainer: expenseContainer ?? this.expenseContainer,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      transfer: transfer ?? this.transfer,
      transferContainer: transferContainer ?? this.transferContainer,
    );
  }

  @override
  ArthaColors lerp(covariant ThemeExtension<ArthaColors>? other, double t) {
    if (other is! ArthaColors) return this;
    return ArthaColors(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      card: Color.lerp(card, other.card, t)!,
      subtle: Color.lerp(subtle, other.subtle, t)!,
      input: Color.lerp(input, other.input, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      actionPrimary: Color.lerp(actionPrimary, other.actionPrimary, t)!,
      actionOnPrimary: Color.lerp(actionOnPrimary, other.actionOnPrimary, t)!,
      tealSurface: Color.lerp(tealSurface, other.tealSurface, t)!,
      tealSubtle: Color.lerp(tealSubtle, other.tealSubtle, t)!,
      onTeal: Color.lerp(onTeal, other.onTeal, t)!,
      coral: Color.lerp(coral, other.coral, t)!,
      mustard: Color.lerp(mustard, other.mustard, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      income: Color.lerp(income, other.income, t)!,
      incomeContainer: Color.lerp(incomeContainer, other.incomeContainer, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      expenseContainer: Color.lerp(expenseContainer, other.expenseContainer, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningContainer: Color.lerp(warningContainer, other.warningContainer, t)!,
      transfer: Color.lerp(transfer, other.transfer, t)!,
      transferContainer: Color.lerp(transferContainer, other.transferContainer, t)!,
    );
  }
}

extension ArthaThemeContext on BuildContext {
  ArthaColors get arthaColors =>
      Theme.of(this).extension<ArthaColors>() ?? ArthaColors.light;
}

class AppTheme {
  static const String fontFamily = 'Plus Jakarta Sans';

  static ThemeData light() => _buildTheme(
    brightness: Brightness.light,
    tokens: ArthaColors.light,
  );

  static ThemeData dark() => _buildTheme(
    brightness: Brightness.dark,
    tokens: ArthaColors.dark,
  );

  static ThemeData _buildTheme({
    required Brightness brightness,
    required ArthaColors tokens,
  }) {
    final isLight = brightness == Brightness.light;
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: tokens.actionPrimary,
      onPrimary: tokens.actionOnPrimary,
      secondary: tokens.tealSurface,
      onSecondary: tokens.onTeal,
      error: tokens.expense,
      onError: tokens.onAccent,
      surface: tokens.canvas,
      onSurface: tokens.textPrimary,
      onSurfaceVariant: tokens.textSecondary,
      outline: tokens.borderStrong,
      outlineVariant: tokens.borderSubtle,
      surfaceContainerLowest: isLight ? tokens.card : tokens.canvas,
      surfaceContainerLow: isLight ? tokens.subtle : tokens.card,
      surfaceContainer: isLight ? tokens.input : tokens.subtle,
      surfaceContainerHigh: tokens.input,
    );

    final textTheme = TextTheme(
      displaySmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 36,
        height: 42 / 36,
        fontWeight: FontWeight.w700,
        letterSpacing: -1.0,
        color: tokens.textPrimary,
        fontFeatures: amountFontFeatures,
      ),
      headlineLarge: TextStyle(
        fontFamily: fontFamily,
        fontSize: 26,
        height: 32 / 26,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: tokens.textPrimary,
      ),
      headlineMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 22,
        height: 28 / 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: tokens.textPrimary,
      ),
      headlineSmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 24,
        height: 30 / 24,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: tokens.textPrimary,
      ),
      titleMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 16,
        height: 22 / 16,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.0,
        color: tokens.textPrimary,
      ),
      titleSmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 15,
        height: 20 / 15,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.0,
        color: tokens.textPrimary,
        fontFeatures: amountFontFeatures,
      ),
      bodyMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 14,
        height: 20 / 14,
        fontWeight: FontWeight.w400,
        letterSpacing: 0.1,
        color: tokens.textPrimary,
      ),
      labelMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.2,
        color: tokens.textSecondary,
      ),
      labelSmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 11,
        height: 15 / 11,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.2,
        color: tokens.textSecondary,
        fontFeatures: amountFontFeatures,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: fontFamily,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.canvas,
      textTheme: textTheme,
      extensions: [tokens],
      appBarTheme: AppBarTheme(
        toolbarHeight: 64,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.textPrimary,
      ),
      cardTheme: CardThemeData(
        color: tokens.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: tokens.borderSubtle, width: 1),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: tokens.borderSubtle,
        thickness: 1,
        space: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 80,
        elevation: 0,
        backgroundColor: tokens.input,
        indicatorColor: tokens.actionPrimary,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return textTheme.labelMedium!.copyWith(
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            color: isSelected ? tokens.textPrimary : tokens.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: isSelected ? tokens.actionOnPrimary : tokens.textSecondary,
          );
        }),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: tokens.actionPrimary,
        foregroundColor: tokens.actionOnPrimary,
        elevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
    );
  }
}
