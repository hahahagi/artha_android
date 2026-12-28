import 'statement_export_models.dart';

/// Pure Dart RFC 4180 CSV exporter for [StatementReportData].
class CsvStatementExporter {
  static const String bom = '\uFEFF';
  static const String header = 'Tanggal,Jam,Tipe,Dompet,Kategori,Catatan,Nominal';
  static const String _crlf = '\r\n';

  const CsvStatementExporter();

  String generate(StatementReportData report) {
    final buffer = StringBuffer(bom)..write(header);

    for (final row in report.rows) {
      buffer.write(_crlf);
      final fields = <String>[
        _formatDate(row.dateTime),
        _formatTime(row.dateTime),
        row.typeLabel,
        row.displayWallet,
        row.categoryName,
        row.note,
        row.amount.toString(),
      ];
      buffer.write(fields.map(_escapeCsvField).join(','));
    }

    return buffer.toString();
  }

  String _formatDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$h:$min';
  }

  String _escapeCsvField(String value) {
    final needsQuotes =
        value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r');
    if (!needsQuotes) return value;
    final escaped = value.replaceAll('"', '""');
    return '"$escaped"';
  }
}
