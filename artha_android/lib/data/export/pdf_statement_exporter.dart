import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/currency_formatter.dart';
import '../../domain/models/financial_insight_models.dart';
import 'statement_export_models.dart';

/// Generates an Option A compact, minimalist m-banking style A4 PDF statement.
///
/// Uses bundled offline `Plus Jakarta Sans` TTF assets when available via
/// [rootBundle], falling back cleanly to built-in Helvetica fonts.
class PdfStatementExporter {
  static const String _regularFontAsset =
      'assets/fonts/PlusJakartaSans-Regular.ttf';
  static const String _boldFontAsset = 'assets/fonts/PlusJakartaSans-Bold.ttf';

  static final PdfColor _inkColor = PdfColor.fromHex('#1A1D1B');
  static final PdfColor _mutedColor = PdfColor.fromHex('#545B54');
  static final PdfColor _borderColor = PdfColor.fromHex('#D8DEC3');
  static final PdfColor _headerRuleColor = PdfColor.fromHex('#1A1D1B');
  static final PdfColor _incomeColor = PdfColor.fromHex('#1F6E58');
  static final PdfColor _expenseColor = PdfColor.fromHex('#C22E4D');
  static final PdfColor _subtleBg = PdfColor.fromHex('#F6F7F0');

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

  const PdfStatementExporter();

  Future<Uint8List> generate(
    StatementReportData report, {
    pw.Font? regularFont,
    pw.Font? boldFont,
  }) async {
    final resolvedRegular = regularFont ?? await _tryLoadFont(_regularFontAsset) ?? pw.Font.helvetica();
    final resolvedBold = boldFont ?? await _tryLoadFont(_boldFontAsset) ?? pw.Font.helveticaBold();

    final document = pw.Document(
      theme: pw.ThemeData.withFont(
        base: resolvedRegular,
        bold: resolvedBold,
      ),
    );

    final periodLabel =
        '${_formatDate(report.filter.startInclusive)} - ${_formatDate(report.filter.endInclusive)}';
    final walletsLabel = report.walletNames.isEmpty
        ? 'Semua Dompet Aktif'
        : report.walletNames.join(', ');

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 32, 32, 36),
        footer: (context) => _buildFooter(context),
        build: (context) => [
          _buildHeader(periodLabel, walletsLabel),
          pw.SizedBox(height: 18),
          _buildSummaryRow(report),
          if (report.insight != null) ...[
            pw.SizedBox(height: 14),
            _buildInsightBlock(report.insight!),
          ],
          if (report.aiSummary != null) ...[
            pw.SizedBox(height: 14),
            ..._buildAiSummaryBlocks(report.aiSummary!),
          ],
          pw.SizedBox(height: 20),
          if (report.rows.isEmpty)
            _buildEmptyState()
          else
            _buildTransactionsTable(report.rows),
        ],
      ),
    );

    return document.save();
  }

  Future<pw.Font?> _tryLoadFont(String assetPath) async {
    try {
      final data = await rootBundle.load(assetPath);
      return pw.Font.ttf(data);
    } catch (_) {
      return null;
    }
  }

  pw.Widget _buildHeader(String periodLabel, String walletsLabel) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'Laporan Mutasi Artha',
          style: pw.TextStyle(
            fontSize: 18,
            fontWeight: pw.FontWeight.bold,
            color: _inkColor,
          ),
        ),
        pw.SizedBox(height: 6),
        pw.Text(
          'Periode: $periodLabel',
          style: pw.TextStyle(fontSize: 9.5, color: _mutedColor),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          'Dompet: $walletsLabel',
          style: pw.TextStyle(fontSize: 9.5, color: _mutedColor),
        ),
        pw.SizedBox(height: 12),
        pw.Container(height: 1, color: _headerRuleColor),
      ],
    );
  }

  pw.Widget _buildSummaryRow(StatementReportData report) {
    final netColor = report.netCashflow > 0
        ? _incomeColor
        : report.netCashflow < 0
        ? _expenseColor
        : _inkColor;
    final netText = report.netCashflow > 0
        ? formatRupiah(report.netCashflow, forcePlusSign: true)
        : formatRupiah(report.netCashflow);

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 10),
      decoration: pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(color: _borderColor, width: 0.75),
        ),
      ),
      child: pw.Row(
        children: [
          pw.Expanded(
            child: _buildSummaryColumn(
              label: 'Pemasukan',
              value: formatRupiah(report.totalIncome, forcePlusSign: true),
              valueColor: _incomeColor,
            ),
          ),
          pw.Expanded(
            child: _buildSummaryColumn(
              label: 'Pengeluaran',
              value: report.totalExpense > 0
                  ? formatRupiah(-report.totalExpense)
                  : formatRupiah(0),
              valueColor: _expenseColor,
            ),
          ),
          pw.Expanded(
            child: _buildSummaryColumn(
              label: 'Selisih Bersih',
              value: netText,
              valueColor: netColor,
              alignEnd: true,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildSummaryColumn({
    required String label,
    required String value,
    required PdfColor valueColor,
    bool alignEnd = false,
  }) {
    final align = alignEnd
        ? pw.CrossAxisAlignment.end
        : pw.CrossAxisAlignment.start;
    return pw.Column(
      crossAxisAlignment: align,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(fontSize: 8.5, color: _mutedColor),
        ),
        pw.SizedBox(height: 3),
        pw.Text(
          value,
          style: pw.TextStyle(
            fontSize: 11.5,
            fontWeight: pw.FontWeight.bold,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  pw.Widget _buildInsightBlock(PeriodInsightReport insight) {
    final savingsText = insight.savingsRatePercent == null
        ? '-'
        : '${insight.savingsRatePercent!.toStringAsFixed(1)}%';
    final topText = insight.topCategories.isEmpty
        ? '-'
        : insight.topCategories
              .map(
                (c) =>
                    '${c.categoryName} (${c.sharePercent.toStringAsFixed(1)}%)',
              )
              .join(', ');

    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        border: pw.Border.all(color: _borderColor, width: 1),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'Ringkasan Insight',
            style: pw.TextStyle(
              fontSize: 9.5,
              fontWeight: pw.FontWeight.bold,
              color: _inkColor,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Row(
            children: [
              pw.Expanded(
                child: _buildInsightMetric('Status', insight.status.label),
              ),
              pw.Expanded(
                child: _buildInsightMetric('Rasio Tabungan', savingsText),
              ),
              pw.Expanded(
                child: _buildInsightMetric(
                  'Rata-rata Harian',
                  formatRupiah(insight.dailyAverageExpense),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            'Top Kategori: $topText',
            style: pw.TextStyle(fontSize: 8.5, color: _mutedColor),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildInsightMetric(String label, String value) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(fontSize: 7.5, color: _mutedColor),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          value,
          style: pw.TextStyle(
            fontSize: 9,
            fontWeight: pw.FontWeight.bold,
            color: _inkColor,
          ),
        ),
      ],
    );
  }

  List<pw.Widget> _buildAiSummaryBlocks(StatementAiSummary aiSummary) {
    final rawParagraphs = aiSummary.summaryText
        .split(RegExp(r'\r?\n+'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    final paragraphs = rawParagraphs.isEmpty
        ? <String>[aiSummary.summaryText.trim()]
        : rawParagraphs;

    final chunks = <String>[];
    for (final p in paragraphs) {
      if (p.length <= 500) {
        chunks.add(p);
      } else {
        var remaining = p;
        while (remaining.length > 500) {
          var splitAt = remaining.lastIndexOf(' ', 500);
          if (splitAt < 200) splitAt = 500;
          chunks.add(remaining.substring(0, splitAt).trim());
          remaining = remaining.substring(splitAt).trim();
        }
        if (remaining.isNotEmpty) {
          chunks.add(remaining);
        }
      }
    }

    final meta =
        '${aiSummary.providerLabel} - ${_formatDate(aiSummary.generatedAt)}';
    final sideBorder = pw.BorderSide(color: _borderColor, width: 1);

    final widgets = <pw.Widget>[
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.fromLTRB(10, 10, 10, 4),
        decoration: pw.BoxDecoration(
          color: PdfColors.white,
          border: pw.Border(
            top: sideBorder,
            left: sideBorder,
            right: sideBorder,
          ),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'Catatan Analisis AI',
              style: pw.TextStyle(
                fontSize: 9.5,
                fontWeight: pw.FontWeight.bold,
                color: _inkColor,
              ),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              meta,
              style: pw.TextStyle(fontSize: 7.5, color: _mutedColor),
            ),
          ],
        ),
      ),
    ];

    for (var i = 0; i < chunks.length; i++) {
      final isLastChunk = i == chunks.length - 1 && !aiSummary.isStale;
      widgets.add(
        pw.Container(
          width: double.infinity,
          padding: pw.EdgeInsets.fromLTRB(10, 3, 10, isLastChunk ? 10 : 3),
          decoration: pw.BoxDecoration(
            color: PdfColors.white,
            border: pw.Border(
              left: sideBorder,
              right: sideBorder,
              bottom: isLastChunk ? sideBorder : pw.BorderSide.none,
            ),
          ),
          child: pw.Text(
            chunks[i],
            style: pw.TextStyle(fontSize: 8.5, color: _inkColor, lineSpacing: 2),
          ),
        ),
      );
    }

    if (aiSummary.isStale) {
      widgets.add(
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.fromLTRB(10, 4, 10, 10),
          decoration: pw.BoxDecoration(
            color: PdfColors.white,
            border: pw.Border(
              left: sideBorder,
              right: sideBorder,
              bottom: sideBorder,
            ),
          ),
          child: pw.Text(
            'Catatan: Ringkasan ini dibuat sebelum ada transaksi terbaru.',
            style: pw.TextStyle(fontSize: 7.5, color: _mutedColor),
          ),
        ),
      );
    }

    return widgets;
  }

  pw.Widget _buildEmptyState() {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _borderColor, width: 0.75),
      ),
      alignment: pw.Alignment.center,
      child: pw.Text(
        'Tidak ada transaksi pada periode ini.',
        style: pw.TextStyle(fontSize: 10, color: _mutedColor),
      ),
    );
  }

  pw.Widget _buildTransactionsTable(List<StatementRow> rows) {
    final data = rows.map((row) {
      final dateStr = '${_formatCompactDate(row.dateTime)} ${_formatTime(row.dateTime)}';
      final amountStr = _formatRowAmount(row);
      return <String>[
        dateStr,
        row.typeLabel,
        row.displayWallet,
        row.categoryName,
        row.note.isEmpty ? '-' : row.note,
        amountStr,
      ];
    }).toList();

    return pw.TableHelper.fromTextArray(
      headers: const ['Tanggal', 'Tipe', 'Dompet', 'Kategori', 'Catatan', 'Nominal'],
      data: data,
      headerStyle: pw.TextStyle(
        fontSize: 8.5,
        fontWeight: pw.FontWeight.bold,
        color: _inkColor,
      ),
      headerDecoration: pw.BoxDecoration(color: _subtleBg),
      cellStyle: pw.TextStyle(fontSize: 8, color: _inkColor),
      headerPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      border: pw.TableBorder(
        top: pw.BorderSide(color: _borderColor, width: 0.75),
        bottom: pw.BorderSide(color: _borderColor, width: 0.75),
        horizontalInside: pw.BorderSide(color: _borderColor, width: 0.5),
      ),
      columnWidths: const {
        0: pw.FlexColumnWidth(1.55),
        1: pw.FlexColumnWidth(1.0),
        2: pw.FlexColumnWidth(1.55),
        3: pw.FlexColumnWidth(1.3),
        4: pw.FlexColumnWidth(1.9),
        5: pw.FlexColumnWidth(1.45),
      },
      headerAlignments: const {
        0: pw.Alignment.centerLeft,
        1: pw.Alignment.centerLeft,
        2: pw.Alignment.centerLeft,
        3: pw.Alignment.centerLeft,
        4: pw.Alignment.centerLeft,
        5: pw.Alignment.centerRight,
      },
      cellAlignments: const {
        0: pw.Alignment.centerLeft,
        1: pw.Alignment.centerLeft,
        2: pw.Alignment.centerLeft,
        3: pw.Alignment.centerLeft,
        4: pw.Alignment.centerLeft,
        5: pw.Alignment.centerRight,
      },
    );
  }

  pw.Widget _buildFooter(pw.Context context) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(top: 8),
      decoration: pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: _borderColor, width: 0.5),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Artha - Laporan Mutasi Offline',
            style: pw.TextStyle(fontSize: 8, color: _mutedColor),
          ),
          pw.Text(
            'Halaman ${context.pageNumber} / ${context.pagesCount}',
            style: pw.TextStyle(fontSize: 8, color: _mutedColor),
          ),
        ],
      ),
    );
  }

  String _formatRowAmount(StatementRow row) {
    if (row.type == 'income') {
      return formatRupiah(row.amount, forcePlusSign: true);
    }
    if (row.type == 'expense') {
      return formatRupiah(-row.amount);
    }
    return formatRupiah(row.amount);
  }

  String _formatDate(DateTime dt) {
    final day = dt.day.toString().padLeft(2, '0');
    return '$day ${_months[dt.month - 1]} ${dt.year}';
  }

  String _formatCompactDate(DateTime dt) {
    final day = dt.day.toString().padLeft(2, '0');
    final month = dt.month.toString().padLeft(2, '0');
    return '$day/$month/${dt.year}';
  }

  String _formatTime(DateTime dt) {
    final hour = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$hour:$min';
  }
}
