import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:artha_android/data/export/statement_export_models.dart';
import 'package:artha_android/data/export/xlsx_statement_exporter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const exporter = XlsxStatementExporter();

  StatementReportData sampleReport({
    List<StatementRow>? rows,
    int totalIncome = 500000,
    int totalExpense = 45000,
  }) {
    final filter = StatementFilter(
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 31),
    );
    return StatementReportData(
      filter: filter,
      walletNames: const ['Bank Jago', 'GoPay'],
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      netCashflow: totalIncome - totalExpense,
      rows: rows ??
          [
            StatementRow(
              dateTime: DateTime(2026, 12, 10, 9, 30),
              type: 'income',
              walletName: 'Bank Jago',
              categoryName: 'Transfer Masuk',
              note: 'Dari Budi',
              amount: 500000,
            ),
            StatementRow(
              dateTime: DateTime(2026, 12, 11, 14, 15),
              type: 'expense',
              walletName: 'GoPay',
              categoryName: 'Makan',
              note: 'Kopi & Roti <enak> "pagi" \'mantap\'',
              amount: 45000,
            ),
          ],
    );
  }

  Map<String, String> unzipToTextMap(List<int> bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    return {
      for (final file in archive.files)
        file.name: utf8.decode(file.content as List<int>),
    };
  }

  test('produces valid ZIP OOXML archive with styles and worksheet', () {
    final bytes = exporter.generate(sampleReport());

    // ZIP local file header magic bytes: PK\x03\x04
    expect(bytes.length, greaterThan(100));
    expect(bytes[0], 0x50);
    expect(bytes[1], 0x4B);
    expect(bytes[2], 0x03);
    expect(bytes[3], 0x04);

    final files = unzipToTextMap(bytes);
    expect(
      files.keys,
      containsAll([
        '[Content_Types].xml',
        '_rels/.rels',
        'xl/workbook.xml',
        'xl/_rels/workbook.xml.rels',
        'xl/styles.xml',
        'xl/worksheets/sheet1.xml',
      ]),
    );
  });

  test('includes report header, 3-column summary, column widths, and formatted numeric values', () {
    final files = unzipToTextMap(exporter.generate(sampleReport()));
    final styles = files['xl/styles.xml']!;
    final sheet = files['xl/worksheets/sheet1.xml']!;

    expect(styles, contains('formatCode="#,##0"'));
    expect(styles, contains('FF34796B'));

    expect(sheet, contains('Laporan Mutasi Artha'));
    expect(sheet, contains('Periode: 01 Des 2026 - 31 Des 2026'));
    expect(sheet, contains('Dompet: Bank Jago, GoPay'));
    expect(sheet, contains('Pemasukan'));
    expect(sheet, contains('Pengeluaran'));
    expect(sheet, contains('Selisih Bersih'));
    expect(sheet, contains('<v>500000</v>'));
    expect(sheet, contains('<v>45000</v>'));
    expect(sheet, contains('<v>455000</v>'));
    expect(sheet, contains('<cols>'));
    expect(sheet, contains('customWidth="1"'));
  });

  test('escapes XML special characters and strips illegal control chars', () {
    final report = sampleReport(
      rows: [
        StatementRow(
          dateTime: DateTime(2026, 12, 12, 8, 5),
          type: 'expense',
          walletName: 'GoPay',
          categoryName: 'Jajan',
          note: 'Kopi & Roti <enak> "pagi"\x07\x0B',
          amount: 25000,
        ),
      ],
      totalIncome: 0,
      totalExpense: 25000,
    );

    final files = unzipToTextMap(exporter.generate(report));
    final sheet = files['xl/worksheets/sheet1.xml']!;

    expect(sheet, contains('Kopi &amp; Roti &lt;enak&gt; &quot;pagi&quot;'));
    expect(sheet, isNot(contains('\x07')));
    expect(sheet, isNot(contains('\x0B')));
  });

  test('empty period generates valid xlsx with empty-state message', () {
    final report = sampleReport(rows: const [], totalIncome: 0, totalExpense: 0);
    final files = unzipToTextMap(exporter.generate(report));
    final sheet = files['xl/worksheets/sheet1.xml']!;

    expect(sheet, contains('Tidak ada transaksi pada periode ini.'));
    expect(sheet, contains('<v>0</v>'));
  });

  test('formatStatementFileName supports xlsx extension', () {
    final filter = StatementFilter(
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 31),
    );
    expect(
      formatStatementFileName(filter, 'xlsx'),
      'artha-mutasi-20261201-20261231.xlsx',
    );
  });
}
