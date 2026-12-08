import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

final NumberFormat _rupiahDecimalFormat = NumberFormat.decimalPattern('id_ID');

/// Formats an integer Rupiah [amount] using Indonesian dot thousand separators.
///
/// Negative numbers place the minus sign before the currency prefix (`-Rp 50.000`).
String formatRupiah(
  int amount, {
  bool withSymbol = true,
  bool forcePlusSign = false,
  bool nonBreaking = false,
}) {
  final isNegative = amount < 0;
  final absAmount = amount.abs();
  final formattedNumber = _rupiahDecimalFormat.format(absAmount);
  final sign = isNegative
      ? '-'
      : (forcePlusSign && amount > 0 ? '+' : '');
  if (!withSymbol) {
    return '$sign$formattedNumber';
  }
  final space = nonBreaking ? '\u00A0' : ' ';
  return '${sign}Rp$space$formattedNumber';
}

/// Formats an integer Rupiah [amount] into compact notation for chart tooltips.
String formatCompactRupiah(int amount) {
  final isNegative = amount < 0;
  final absAmount = amount.abs();
  final sign = isNegative ? '-' : '';
  if (absAmount >= 1000000) {
    final millions = absAmount / 1000000;
    final label = millions % 1 == 0
        ? millions.toStringAsFixed(0)
        : millions.toStringAsFixed(1).replaceAll('.', ',');
    return '${sign}Rp $label jt';
  }
  if (absAmount >= 1000) {
    final thousands = absAmount / 1000;
    final label = thousands % 1 == 0
        ? thousands.toStringAsFixed(0)
        : thousands.toStringAsFixed(1).replaceAll('.', ',');
    return '${sign}Rp $label rb';
  }
  return formatRupiah(amount);
}

/// Parses a formatted Rupiah text input (e.g. `"Rp 75.500"`) into whole Rupiah integer.
int parseRupiahInput(String raw) {
  final digitsOnly = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digitsOnly.isEmpty) {
    return 0;
  }
  return int.tryParse(digitsOnly) ?? 0;
}

/// Formats integer Rupiah input dynamically with Indonesian dot thousand separators.
///
/// When [allowNegative] is true, a leading `-` sign is preserved for negative balances.
class RupiahInputFormatter extends TextInputFormatter {
  final bool allowNegative;

  const RupiahInputFormatter({this.allowNegative = false});

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final trimmed = newValue.text.trim();
    final isNegative = allowNegative && trimmed.startsWith('-');
    final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');

    if (digits.isEmpty) {
      if (isNegative) {
        return const TextEditingValue(
          text: '-',
          selection: TextSelection.collapsed(offset: 1),
        );
      }
      return const TextEditingValue();
    }

    final amount = int.tryParse(digits);
    if (amount == null) {
      return oldValue;
    }

    final formattedNumber = formatRupiah(amount, withSymbol: false);
    final resultText = isNegative ? '-$formattedNumber' : formattedNumber;
    return TextEditingValue(
      text: resultText,
      selection: TextSelection.collapsed(offset: resultText.length),
    );
  }
}
