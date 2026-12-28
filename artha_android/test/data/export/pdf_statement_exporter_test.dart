import 'dart:convert';

import 'package:artha_android/data/export/pdf_statement_exporter.dart';
import 'package:artha_android/data/export/statement_export_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  const exporter = PdfStatementExporter();

  test('5 mixed transactions produce valid PDF bytes starting with %PDF-', () async {
    final report = StatementReportData(
      filter: StatementFilter(
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 15),
      ),
      walletNames: const ['BCA', 'GoPay'],
      totalIncome: 5000000,
      totalExpense: 275000,
      netCashflow: 4725000,
      rows: [
        StatementRow(
          dateTime: DateTime(2026, 12, 1, 9, 0),
          type: 'income',
          walletName: 'BCA',
          categoryName: 'Gaji',
          note: 'Gaji bulanan',
          amount: 5000000,
        ),
        StatementRow(
          dateTime: DateTime(2026, 12, 2, 12, 30),
          type: 'expense',
          walletName: 'GoPay',
          categoryName: 'Makan',
          note: 'Makan siang',
          amount: 45000,
        ),
        StatementRow(
          dateTime: DateTime(2026, 12, 3, 14, 10),
          type: 'transfer',
          walletName: 'BCA',
          destinationWalletName: 'GoPay',
          categoryName: 'Transfer',
          note: 'Top up saldo',
          amount: 500000,
        ),
        StatementRow(
          dateTime: DateTime(2026, 12, 5, 19, 45),
          type: 'expense',
          walletName: 'BCA',
          categoryName: 'Tagihan',
          note: 'Internet rumah',
          amount: 200000,
        ),
        StatementRow(
          dateTime: DateTime(2026, 12, 6, 8, 15),
          type: 'expense',
          walletName: 'GoPay',
          categoryName: 'Transportasi',
          note: 'Ojek ke kantor',
          amount: 30000,
        ),
      ],
    );

    final bytes = await exporter.generate(
      report,
      regularFont: pw.Font.helvetica(),
      boldFont: pw.Font.helveticaBold(),
    );

    expect(bytes.length, greaterThan(500));
    expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
  });

  test('120 rows generate multi-page PDF without error', () async {
    final rows = List.generate(120, (index) {
      final isIncome = index % 5 == 0;
      return StatementRow(
        dateTime: DateTime(2026, 12, 1, 8, 0).add(Duration(hours: index * 4)),
        type: isIncome ? 'income' : 'expense',
        walletName: 'BCA',
        categoryName: isIncome ? 'Pendapatan' : 'Kebutuhan Harian',
        note: 'Transaksi ke-${index + 1}',
        amount: isIncome ? 100000 : 15000,
      );
    });

    final totalIncome = rows
        .where((r) => r.type == 'income')
        .fold(0, (sum, r) => sum + r.amount);
    final totalExpense = rows
        .where((r) => r.type == 'expense')
        .fold(0, (sum, r) => sum + r.amount);

    final report = StatementReportData(
      filter: StatementFilter(
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 31),
      ),
      walletNames: const ['BCA'],
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      netCashflow: totalIncome - totalExpense,
      rows: rows,
    );

    final bytes = await exporter.generate(
      report,
      regularFont: pw.Font.helvetica(),
      boldFont: pw.Font.helveticaBold(),
    );

    expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    final raw = latin1.decode(bytes);
    final pageMatches = RegExp(r'/Type\s*/Page\b').allMatches(raw).length;
    expect(pageMatches, greaterThan(1));
  });

  test('empty dataset produces valid PDF without error', () async {
    final report = StatementReportData(
      filter: StatementFilter(
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 31),
      ),
      walletNames: const [],
      totalIncome: 0,
      totalExpense: 0,
      netCashflow: 0,
      rows: const [],
    );

    final bytes = await exporter.generate(
      report,
      regularFont: pw.Font.helvetica(),
      boldFont: pw.Font.helveticaBold(),
    );

    expect(bytes.length, greaterThan(300));
    expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
  });
}
