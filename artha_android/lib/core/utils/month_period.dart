import 'package:flutter/foundation.dart';

/// Represents a calendar month period in local time (`YYYY-MM`).
@immutable
class MonthPeriod implements Comparable<MonthPeriod> {
  final int year;
  final int month;

  const MonthPeriod(this.year, this.month)
    : assert(month >= 1 && month <= 12, 'month must be between 1 and 12');

  factory MonthPeriod.fromDateTime(DateTime date) =>
      MonthPeriod(date.year, date.month);

  factory MonthPeriod.current() => MonthPeriod.fromDateTime(DateTime.now());

  factory MonthPeriod.fromKey(String key) {
    final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(key.trim());
    if (match == null) {
      throw FormatException('Invalid MonthPeriod key: $key');
    }
    final parsedYear = int.parse(match.group(1)!);
    final parsedMonth = int.parse(match.group(2)!);
    if (parsedMonth < 1 || parsedMonth > 12) {
      throw FormatException('Month out of range in key: $key');
    }
    return MonthPeriod(parsedYear, parsedMonth);
  }

  /// Canonical storage key (`YYYY-MM`).
  String toKey() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';

  /// Local midnight at the first day of this month (inclusive bound).
  DateTime startInclusive() => DateTime(year, month, 1);

  /// Local midnight at the first day of the following month (exclusive bound).
  DateTime endExclusive() =>
      month == 12 ? DateTime(year + 1, 1, 1) : DateTime(year, month + 1, 1);

  MonthPeriod previous() =>
      month == 1 ? MonthPeriod(year - 1, 12) : MonthPeriod(year, month - 1);

  MonthPeriod next() =>
      month == 12 ? MonthPeriod(year + 1, 1) : MonthPeriod(year, month + 1);

  static const List<String> _shortIndonesianMonths = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  static const List<String> _longIndonesianMonths = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  String get shortLabel => _shortIndonesianMonths[month - 1];

  String get longLabel => _longIndonesianMonths[month - 1];

  String get shortYearLabel => '$shortLabel $year';

  String get longYearLabel => '$longLabel $year';

  @override
  int compareTo(MonthPeriod other) {
    final yearCmp = year.compareTo(other.year);
    return yearCmp != 0 ? yearCmp : month.compareTo(other.month);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MonthPeriod && year == other.year && month == other.month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => toKey();
}
