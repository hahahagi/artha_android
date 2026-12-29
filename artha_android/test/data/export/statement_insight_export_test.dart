import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:artha_android/data/export/csv_statement_exporter.dart';
import 'package:artha_android/data/export/pdf_statement_exporter.dart';
import 'package:artha_android/data/export/statement_export_models.dart';
import 'package:artha_android/data/export/xlsx_statement_exporter.dart';
import 'package:artha_android/domain/models/financial_insight_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  PeriodInsightReport sampleInsight() {
    return PeriodInsightReport(
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 31),
      status: InsightHealthStatus.frugal,
      totalIncome: 5000000,
      totalExpense: 3500000,
      netCashflow: 1500000,
      savingsRatePercent: 30.0,
      previousPeriodExpense: 3000000,
      expenseDeltaAmount: 500000,
      expenseDeltaPercent: 16.67,
      topCategoryIncrease: const CategoryDeltaHighlight(
        categoryName: 'Makan',
        currentAmount: 1500000,
        previousAmount: 1000000,
        deltaAmount: 500000,
        deltaPercent: 50.0,
      ),
      topCategories: const [
        CategoryConcentration(
          categoryId: 1,
          categoryName: 'Makan',
          amount: 1500000,
          sharePercent: 42.86,
        ),
        CategoryConcentration(
          categoryId: 2,
          categoryName: 'Transport',
          amount: 1000000,
          sharePercent: 28.57,
        ),
      ],
      dailyAverageExpense: 112903,
      previousDailyAverageExpense: 100000,
      largestExpense: LargestExpenseItem(
        transactionId: 10,
        categoryName: 'Makan',
        note: 'Belanja bulanan',
        amount: 600000,
        occurredAt: DateTime(2026, 12, 10, 12, 0),
      ),
      overBudgetCount: 0,
      warningBudgetCount: 0,
      safeBudgetCount: 2,
      activePayableRemaining: 0,
      activeReceivableRemaining: 0,
      transactionCount: 2,
      dataFingerprint: 'fp-sample',
    );
  }

  StatementReportData sampleReport({
    StatementFilter? filter,
    PeriodInsightReport? insight,
    StatementAiSummary? aiSummary,
  }) {
    final effectiveFilter =
        filter ??
        StatementFilter(
          startDate: DateTime(2026, 12, 1),
          endDate: DateTime(2026, 12, 31),
        );
    return StatementReportData(
      filter: effectiveFilter,
      walletNames: const ['Tunai', 'BCA'],
      totalIncome: 5000000,
      totalExpense: 3500000,
      netCashflow: 1500000,
      rows: [
        StatementRow(
          dateTime: DateTime(2026, 12, 5, 9, 0),
          type: 'income',
          walletName: 'BCA',
          categoryName: 'Gaji',
          note: 'Gaji Desember',
          amount: 5000000,
        ),
        StatementRow(
          dateTime: DateTime(2026, 12, 10, 12, 30),
          type: 'expense',
          walletName: 'Tunai',
          categoryName: 'Makan',
          note: 'Belanja bulanan',
          amount: 3500000,
        ),
      ],
      insight: insight,
      aiSummary: aiSummary,
    );
  }

  test(
    '1. fullCalendarMonthKey mengembalikan YYYY-MM hanya untuk 1 bulan penuh semua dompet',
    () {
      expect(
        StatementFilter(
          startDate: DateTime(2026, 12, 1),
          endDate: DateTime(2026, 12, 31),
        ).fullCalendarMonthKey,
        '2026-12',
      );
      expect(
        StatementFilter(
          startDate: DateTime(2026, 12, 1),
          endDate: DateTime(2026, 12, 31),
          walletIds: const {1},
        ).fullCalendarMonthKey,
        isNull,
      );
      expect(
        StatementFilter(
          startDate: DateTime(2026, 12, 2),
          endDate: DateTime(2026, 12, 31),
        ).fullCalendarMonthKey,
        isNull,
      );
      expect(
        StatementFilter(
          startDate: DateTime(2026, 11, 1),
          endDate: DateTime(2026, 12, 31),
        ).fullCalendarMonthKey,
        isNull,
      );
    },
  );

  test(
    '2. XlsxStatementExporter menyertakan Ringkasan Insight, Catatan Analisis AI stale, dan menjaga sel numerik valid',
    () {
      final report = sampleReport(
        insight: sampleInsight(),
        aiSummary: StatementAiSummary(
          summaryText: 'Arus kas bulan Desember sehat dengan surplus 30%.',
          providerLabel: 'Gemini Flash',
          generatedAt: DateTime(2026, 12, 25, 10, 0),
          isStale: true,
        ),
      );

      final bytes = const XlsxStatementExporter().generate(report);
      final archive = ZipDecoder().decodeBytes(bytes);
      final sheetFile = archive.findFile('xl/worksheets/sheet1.xml');
      expect(sheetFile, isNotNull);
      final xml = utf8.decode(sheetFile!.content as List<int>);

      expect(xml, contains('Ringkasan Insight'));
      expect(xml, contains('Hemat'));
      expect(xml, contains('30.0%'));
      expect(xml, contains('Makan'));
      expect(xml, contains('Rata-rata Harian'));
      expect(xml, contains('Catatan Analisis AI'));
      expect(xml, contains('Arus kas bulan Desember sehat'));
      expect(xml, contains('Ringkasan ini dibuat sebelum ada transaksi terbaru'));
      // Numeric values remain numeric (<v>...</v>)
      expect(xml, contains('<v>5000000</v>'));
      expect(xml, contains('<v>3500000</v>'));
      expect(xml, contains('<v>1500000</v>'));
      expect(xml, contains('<v>112903</v>'));
    },
  );

  test(
    '3. PdfStatementExporter menghasilkan PDF valid dengan insight offline dan narasi AI panjang 800+ karakter',
    () async {
      final font = pw.Font.helvetica();
      final boldFont = pw.Font.helveticaBold();

      final offlineOnlyBytes = await const PdfStatementExporter().generate(
        sampleReport(insight: sampleInsight()),
        regularFont: font,
        boldFont: boldFont,
      );
      expect(
        utf8.decode(offlineOnlyBytes.sublist(0, 5), allowMalformed: true),
        '%PDF-',
      );

      final longSummary = List.filled(
        18,
        'Evaluasi arus kas Desember menunjukkan pengeluaran terkelola baik pada kategori utama.',
      ).join(' ');
      expect(longSummary.length, greaterThan(800));

      final withAiBytes = await const PdfStatementExporter().generate(
        sampleReport(
          insight: sampleInsight(),
          aiSummary: StatementAiSummary(
            summaryText: longSummary,
            providerLabel: 'OpenAI-Compatible',
            generatedAt: DateTime(2026, 12, 26, 15, 0),
            isStale: true,
          ),
        ),
        regularFont: font,
        boldFont: boldFont,
      );
      expect(
        utf8.decode(withAiBytes.sublist(0, 5), allowMalformed: true),
        '%PDF-',
      );
      expect(withAiBytes.length, greaterThan(offlineOnlyBytes.length));
    },
  );

  test(
    '4. CsvStatementExporter tetap menghasilkan header dan baris mutasi murni tanpa blok insight/AI',
    () {
      final report = sampleReport(
        insight: sampleInsight(),
        aiSummary: StatementAiSummary(
          summaryText: 'Narasi AI tidak boleh muncul di CSV.',
          providerLabel: 'Gemini',
          generatedAt: DateTime(2026, 12, 26),
          isStale: true,
        ),
      );

      final csv = const CsvStatementExporter().generate(report);
      expect(csv, startsWith('${CsvStatementExporter.bom}${CsvStatementExporter.header}\r\n'));
      expect(csv, isNot(contains('Ringkasan Insight')));
      expect(csv, isNot(contains('Catatan Analisis AI')));
      expect(csv, isNot(contains('Narasi AI')));
      expect(csv, isNot(contains('sebelum ada transaksi terbaru')));
      expect(csv.trim().split('\r\n'), hasLength(3));
    },
  );
}
