import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'statement_export_models.dart';

/// Pure Dart styled OOXML (.xlsx) exporter for [StatementReportData].
///
/// Builds a minimal, valid ZIP archive containing inline strings and styled
/// numeric cells so the file opens cleanly in Excel, WPS Office, Google
/// Sheets, and LibreOffice without any external spreadsheet package.
class XlsxStatementExporter {
  static const List<String> _months = [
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

  static const List<String> _tableHeaders = [
    'Tanggal',
    'Jam',
    'Tipe',
    'Dompet',
    'Kategori',
    'Catatan',
    'Nominal',
  ];

  static final RegExp _illegalXmlControlChars = RegExp(
    r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]',
  );

  const XlsxStatementExporter();

  Uint8List generate(StatementReportData report) {
    final archive = Archive();

    _addUtf8File(archive, '[Content_Types].xml', _buildContentTypesXml());
    _addUtf8File(archive, '_rels/.rels', _buildRootRelsXml());
    _addUtf8File(archive, 'xl/workbook.xml', _buildWorkbookXml());
    _addUtf8File(
      archive,
      'xl/_rels/workbook.xml.rels',
      _buildWorkbookRelsXml(),
    );
    _addUtf8File(archive, 'xl/styles.xml', _buildStylesXml());
    _addUtf8File(archive, 'xl/worksheets/sheet1.xml', _buildSheetXml(report));

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  void _addUtf8File(Archive archive, String path, String content) {
    final bytes = Uint8List.fromList(utf8.encode(content));
    archive.addFile(ArchiveFile.bytes(path, bytes));
  }

  String _buildContentTypesXml() {
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '</Types>';
  }

  String _buildRootRelsXml() {
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>';
  }

  String _buildWorkbookXml() {
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets>'
        '<sheet name="Laporan Mutasi" sheetId="1" r:id="rId1"/>'
        '</sheets>'
        '</workbook>';
  }

  String _buildWorkbookRelsXml() {
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>';
  }

  String _buildStylesXml() {
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<numFmts count="1">'
        '<numFmt numFmtId="164" formatCode="#,##0"/>'
        '</numFmts>'
        '<fonts count="8">'
        // 0: default body
        '<font><sz val="10"/><color rgb="FF1A1D1B"/><name val="Calibri"/></font>'
        // 1: report title bold 14pt
        '<font><b/><sz val="14"/><color rgb="FF1A1D1B"/><name val="Calibri"/></font>'
        // 2: muted metadata / empty state
        '<font><sz val="10"/><color rgb="FF545B54"/><name val="Calibri"/></font>'
        // 3: summary header bold
        '<font><b/><sz val="10"/><color rgb="FF1A1D1B"/><name val="Calibri"/></font>'
        // 4: table header white bold
        '<font><b/><sz val="10"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>'
        // 5: income summary value
        '<font><b/><sz val="11"/><color rgb="FF1F6E58"/><name val="Calibri"/></font>'
        // 6: expense summary value
        '<font><b/><sz val="11"/><color rgb="FFC22E4D"/><name val="Calibri"/></font>'
        // 7: net neutral summary value
        '<font><b/><sz val="11"/><color rgb="FF1A1D1B"/><name val="Calibri"/></font>'
        '</fonts>'
        '<fills count="4">'
        // 0 & 1 required by OOXML spec
        '<fill><patternFill patternType="none"/></fill>'
        '<fill><patternFill patternType="gray125"/></fill>'
        // 2: teal table header (#34796B)
        '<fill><patternFill patternType="solid"><fgColor rgb="FF34796B"/><bgColor indexed="64"/></patternFill></fill>'
        // 3: soft summary header (#F6F7F0)
        '<fill><patternFill patternType="solid"><fgColor rgb="FFF6F7F0"/><bgColor indexed="64"/></patternFill></fill>'
        '</fills>'
        '<borders count="2">'
        '<border><left/><right/><top/><bottom/><diagonal/></border>'
        '<border>'
        '<left style="thin"><color rgb="FFD8DEC3"/></left>'
        '<right style="thin"><color rgb="FFD8DEC3"/></right>'
        '<top style="thin"><color rgb="FFD8DEC3"/></top>'
        '<bottom style="thin"><color rgb="FFD8DEC3"/></bottom>'
        '<diagonal/>'
        '</border>'
        '</borders>'
        '<cellStyleXfs count="1">'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>'
        '</cellStyleXfs>'
        '<cellXfs count="12">'
        // 0: default
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
        // 1: title
        '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1" applyAlignment="1"><alignment horizontal="left" vertical="center"/></xf>'
        // 2: meta
        '<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1" applyAlignment="1"><alignment horizontal="left" vertical="center"/></xf>'
        // 3: summary header
        '<xf numFmtId="0" fontId="3" fillId="3" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center"/></xf>'
        // 4: summary income numeric
        '<xf numFmtId="164" fontId="5" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>'
        // 5: summary expense numeric
        '<xf numFmtId="164" fontId="6" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>'
        // 6: summary net neutral numeric
        '<xf numFmtId="164" fontId="7" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>'
        // 7: table header left
        '<xf numFmtId="0" fontId="4" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center"/></xf>'
        // 8: table header right
        '<xf numFmtId="0" fontId="4" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>'
        // 9: data cell text left
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center" wrapText="1"/></xf>'
        // 10: data cell numeric right
        '<xf numFmtId="164" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>'
        // 11: empty state message
        '<xf numFmtId="0" fontId="2" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>'
        '</cellXfs>'
        '</styleSheet>';
  }

  String _buildSheetXml(StatementReportData report) {
    final periodLabel =
        '${_formatDisplayDate(report.filter.startInclusive)} - ${_formatDisplayDate(report.filter.endInclusive)}';
    final walletsLabel = report.walletNames.isEmpty
        ? 'Semua Dompet Aktif'
        : report.walletNames.join(', ');

    final colWidths = _computeColumnWidths(report);
    final rowsBuf = StringBuffer();
    final merges = <String>['A1:G1', 'A2:G2', 'A3:G3'];

    // Row 1: Title
    rowsBuf.write('<row r="1" ht="26" customHeight="1">');
    rowsBuf.write(_inlineStrCell('A1', 'Laporan Mutasi Artha', styleIndex: 1));
    rowsBuf.write('</row>');

    // Row 2: Period
    rowsBuf.write('<row r="2" ht="18" customHeight="1">');
    rowsBuf.write(_inlineStrCell('A2', 'Periode: $periodLabel', styleIndex: 2));
    rowsBuf.write('</row>');

    // Row 3: Wallets
    rowsBuf.write('<row r="3" ht="18" customHeight="1">');
    rowsBuf.write(_inlineStrCell('A3', 'Dompet: $walletsLabel', styleIndex: 2));
    rowsBuf.write('</row>');

    // Row 5-6: Summary (3 columns)
    rowsBuf.write('<row r="5" ht="22" customHeight="1">');
    rowsBuf.write(_inlineStrCell('A5', 'Pemasukan', styleIndex: 3));
    rowsBuf.write(_inlineStrCell('B5', 'Pengeluaran', styleIndex: 3));
    rowsBuf.write(_inlineStrCell('C5', 'Selisih Bersih', styleIndex: 3));
    rowsBuf.write('</row>');

    final netStyle = report.netCashflow > 0
        ? 4
        : report.netCashflow < 0
        ? 5
        : 6;
    rowsBuf.write('<row r="6" ht="24" customHeight="1">');
    rowsBuf.write(_numericCell('A6', report.totalIncome, styleIndex: 4));
    rowsBuf.write(_numericCell('B6', report.totalExpense, styleIndex: 5));
    rowsBuf.write(_numericCell('C6', report.netCashflow, styleIndex: netStyle));
    rowsBuf.write('</row>');

    var nextRow = 8;

    final insight = report.insight;
    if (insight != null) {
      final headerRow = nextRow++;
      rowsBuf.write('<row r="$headerRow" ht="22" customHeight="1">');
      rowsBuf.write(
        _inlineStrCell('A$headerRow', 'Ringkasan Insight', styleIndex: 3),
      );
      for (var i = 1; i < _tableHeaders.length; i++) {
        rowsBuf.write('<c r="${_colLetter(i)}$headerRow" s="3"/>');
      }
      rowsBuf.write('</row>');
      merges.add('A$headerRow:G$headerRow');

      final metricLabelRow = nextRow++;
      rowsBuf.write('<row r="$metricLabelRow" ht="20" customHeight="1">');
      rowsBuf.write(
        _inlineStrCell('A$metricLabelRow', 'Status', styleIndex: 3),
      );
      rowsBuf.write(
        _inlineStrCell('B$metricLabelRow', 'Rasio Tabungan', styleIndex: 3),
      );
      rowsBuf.write(
        _inlineStrCell('C$metricLabelRow', 'Rata-rata Harian', styleIndex: 3),
      );
      rowsBuf.write(
        _inlineStrCell('D$metricLabelRow', 'Jumlah Transaksi', styleIndex: 3),
      );
      rowsBuf.write('</row>');

      final metricValRow = nextRow++;
      final savingsText = insight.savingsRatePercent == null
          ? '-'
          : '${insight.savingsRatePercent!.toStringAsFixed(1)}%';
      rowsBuf.write('<row r="$metricValRow" ht="22" customHeight="1">');
      rowsBuf.write(
        _inlineStrCell('A$metricValRow', insight.status.label, styleIndex: 9),
      );
      rowsBuf.write(
        _inlineStrCell('B$metricValRow', savingsText, styleIndex: 9),
      );
      rowsBuf.write(
        _numericCell(
          'C$metricValRow',
          insight.dailyAverageExpense,
          styleIndex: 10,
        ),
      );
      rowsBuf.write(
        _numericCell('D$metricValRow', insight.transactionCount, styleIndex: 10),
      );
      rowsBuf.write('</row>');

      if (insight.topCategories.isNotEmpty) {
        final topHeaderRow = nextRow++;
        rowsBuf.write('<row r="$topHeaderRow" ht="20" customHeight="1">');
        rowsBuf.write(
          _inlineStrCell('A$topHeaderRow', 'Top Kategori', styleIndex: 3),
        );
        rowsBuf.write(
          _inlineStrCell('B$topHeaderRow', 'Nominal', styleIndex: 3),
        );
        rowsBuf.write(
          _inlineStrCell('C$topHeaderRow', 'Porsi (%)', styleIndex: 3),
        );
        rowsBuf.write('</row>');

        for (final cat in insight.topCategories) {
          final r = nextRow++;
          rowsBuf.write('<row r="$r" ht="20" customHeight="1">');
          rowsBuf.write(_inlineStrCell('A$r', cat.categoryName, styleIndex: 9));
          rowsBuf.write(_numericCell('B$r', cat.amount, styleIndex: 10));
          rowsBuf.write(
            _inlineStrCell(
              'C$r',
              '${cat.sharePercent.toStringAsFixed(1)}%',
              styleIndex: 9,
            ),
          );
          rowsBuf.write('</row>');
        }
      }

      nextRow++;
    }

    final aiSummary = report.aiSummary;
    if (aiSummary != null) {
      final headerRow = nextRow++;
      rowsBuf.write('<row r="$headerRow" ht="22" customHeight="1">');
      rowsBuf.write(
        _inlineStrCell('A$headerRow', 'Catatan Analisis AI', styleIndex: 3),
      );
      for (var i = 1; i < _tableHeaders.length; i++) {
        rowsBuf.write('<c r="${_colLetter(i)}$headerRow" s="3"/>');
      }
      rowsBuf.write('</row>');
      merges.add('A$headerRow:G$headerRow');

      final metaRow = nextRow++;
      final metaText =
          '${aiSummary.providerLabel} - ${_formatDisplayDate(aiSummary.generatedAt)}';
      rowsBuf.write('<row r="$metaRow" ht="18" customHeight="1">');
      rowsBuf.write(_inlineStrCell('A$metaRow', metaText, styleIndex: 2));
      for (var i = 1; i < _tableHeaders.length; i++) {
        rowsBuf.write('<c r="${_colLetter(i)}$metaRow" s="2"/>');
      }
      rowsBuf.write('</row>');
      merges.add('A$metaRow:G$metaRow');

      final bodyRow = nextRow++;
      final estimatedLines = math.max(1, (aiSummary.summaryText.length / 95).ceil());
      final bodyHeight = math.max(24, estimatedLines * 16 + 8);
      rowsBuf.write('<row r="$bodyRow" ht="$bodyHeight" customHeight="1">');
      rowsBuf.write(
        _inlineStrCell('A$bodyRow', aiSummary.summaryText, styleIndex: 9),
      );
      for (var i = 1; i < _tableHeaders.length; i++) {
        rowsBuf.write('<c r="${_colLetter(i)}$bodyRow" s="9"/>');
      }
      rowsBuf.write('</row>');
      merges.add('A$bodyRow:G$bodyRow');

      if (aiSummary.isStale) {
        final noteRow = nextRow++;
        rowsBuf.write('<row r="$noteRow" ht="18" customHeight="1">');
        rowsBuf.write(
          _inlineStrCell(
            'A$noteRow',
            'Ringkasan ini dibuat sebelum ada transaksi terbaru',
            styleIndex: 2,
          ),
        );
        for (var i = 1; i < _tableHeaders.length; i++) {
          rowsBuf.write('<c r="${_colLetter(i)}$noteRow" s="2"/>');
        }
        rowsBuf.write('</row>');
        merges.add('A$noteRow:G$noteRow');
      }

      nextRow++;
    }

    // Table Header
    final tableHeaderRow = nextRow++;
    rowsBuf.write('<row r="$tableHeaderRow" ht="24" customHeight="1">');
    for (var i = 0; i < _tableHeaders.length; i++) {
      final ref = '${_colLetter(i)}$tableHeaderRow';
      final style = i == _tableHeaders.length - 1 ? 8 : 7;
      rowsBuf.write(_inlineStrCell(ref, _tableHeaders[i], styleIndex: style));
    }
    rowsBuf.write('</row>');

    // Data rows or empty state
    if (report.rows.isEmpty) {
      final emptyRow = nextRow;
      rowsBuf.write('<row r="$emptyRow" ht="28" customHeight="1">');
      rowsBuf.write(
        _inlineStrCell(
          'A$emptyRow',
          'Tidak ada transaksi pada periode ini.',
          styleIndex: 11,
        ),
      );
      for (var i = 1; i < _tableHeaders.length; i++) {
        rowsBuf.write('<c r="${_colLetter(i)}$emptyRow" s="11"/>');
      }
      rowsBuf.write('</row>');
      merges.add('A$emptyRow:G$emptyRow');
    } else {
      for (var i = 0; i < report.rows.length; i++) {
        final rowNum = nextRow + i;
        final row = report.rows[i];
        rowsBuf.write('<row r="$rowNum">');
        rowsBuf.write(
          _inlineStrCell('A$rowNum', _formatIsoDate(row.dateTime), styleIndex: 9),
        );
        rowsBuf.write(
          _inlineStrCell('B$rowNum', _formatTime(row.dateTime), styleIndex: 9),
        );
        rowsBuf.write(_inlineStrCell('C$rowNum', row.typeLabel, styleIndex: 9));
        rowsBuf.write(_inlineStrCell('D$rowNum', row.displayWallet, styleIndex: 9));
        rowsBuf.write(_inlineStrCell('E$rowNum', row.categoryName, styleIndex: 9));
        rowsBuf.write(
          _inlineStrCell(
            'F$rowNum',
            row.note.isEmpty ? '-' : row.note,
            styleIndex: 9,
          ),
        );
        rowsBuf.write(_numericCell('G$rowNum', row.amount, styleIndex: 10));
        rowsBuf.write('</row>');
      }
    }

    final lastRow = report.rows.isEmpty ? nextRow : nextRow + report.rows.length - 1;

    final buf = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write(
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
      )
      ..write('<dimension ref="A1:G$lastRow"/>')
      ..write('<sheetViews><sheetView workbookViewId="0"/></sheetViews>')
      ..write('<sheetFormatPr defaultRowHeight="20"/>')
      ..write('<cols>');

    for (var i = 0; i < colWidths.length; i++) {
      final colIdx = i + 1;
      buf.write(
        '<col min="$colIdx" max="$colIdx" width="${colWidths[i].toStringAsFixed(1)}" customWidth="1"/>',
      );
    }
    buf.write('</cols><sheetData>');
    buf.write(rowsBuf.toString());
    buf.write('</sheetData>');

    buf.write('<mergeCells count="${merges.length}">');
    for (final m in merges) {
      buf.write('<mergeCell ref="$m"/>');
    }
    buf.write('</mergeCells>');
    buf.write('</worksheet>');
    return buf.toString();
  }

  List<double> _computeColumnWidths(StatementReportData report) {
    final maxLengths = List<int>.generate(
      _tableHeaders.length,
      (i) => _tableHeaders[i].length,
    );

    void bump(int colIndex, String value) {
      if (value.length > maxLengths[colIndex]) {
        maxLengths[colIndex] = value.length;
      }
    }

    // Account for summary block values in columns A-C
    bump(0, 'Pemasukan');
    bump(0, _formatApproxAmount(report.totalIncome));
    bump(1, 'Pengeluaran');
    bump(1, _formatApproxAmount(report.totalExpense));
    bump(2, 'Selisih Bersih');
    bump(2, _formatApproxAmount(report.netCashflow));

    for (final row in report.rows) {
      bump(0, _formatIsoDate(row.dateTime));
      bump(1, _formatTime(row.dateTime));
      bump(2, row.typeLabel);
      bump(3, row.displayWallet);
      bump(4, row.categoryName);
      bump(5, row.note.isEmpty ? '-' : row.note);
      bump(6, _formatApproxAmount(row.amount));
    }

    const minWidths = <double>[14, 9, 15, 18, 16, 20, 16];
    const maxWidths = <double>[18, 14, 20, 32, 26, 44, 22];

    return List<double>.generate(_tableHeaders.length, (i) {
      final padded = (maxLengths[i] + 4).toDouble();
      return math.min(maxWidths[i], math.max(minWidths[i], padded));
    });
  }

  String _inlineStrCell(String ref, String value, {required int styleIndex}) {
    final escaped = _escapeXml(value);
    return '<c r="$ref" s="$styleIndex" t="inlineStr">'
        '<is><t xml:space="preserve">$escaped</t></is></c>';
  }

  String _numericCell(String ref, int value, {required int styleIndex}) {
    return '<c r="$ref" s="$styleIndex"><v>$value</v></c>';
  }

  String _escapeXml(String input) {
    final cleaned = input.replaceAll(_illegalXmlControlChars, '');
    return cleaned
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  String _colLetter(int index) => String.fromCharCode(65 + index);

  String _formatApproxAmount(int value) {
    final signLen = value < 0 ? 1 : 0;
    final digits = value.abs().toString();
    final commas = (digits.length - 1) ~/ 3;
    return '0' * (signLen + digits.length + commas);
  }

  String _formatDisplayDate(DateTime dt) {
    final day = dt.day.toString().padLeft(2, '0');
    return '$day ${_months[dt.month - 1]} ${dt.year}';
  }

  String _formatIsoDate(DateTime dt) {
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
}
