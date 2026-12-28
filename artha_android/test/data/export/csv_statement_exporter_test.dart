import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/data/export/csv_statement_exporter.dart';
import 'package:artha_android/data/export/statement_export_models.dart';
import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  const exporter = CsvStatementExporter();

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.customSelect('SELECT 1').get();
  });

  tearDown(() async {
    await db.close();
  });

  Future<int> insertWallet(String name, {bool isArchived = false}) {
    return db.into(db.wallets).insert(
          WalletsCompanion.insert(
            name: name,
            type: 'bank',
            colorHex: '#1F6E58',
            iconName: 'account_balance',
            isArchived: Value(isArchived),
            createdAt: DateTime(2026, 1, 1).millisecondsSinceEpoch,
          ),
        );
  }

  Future<int> insertCategory(String name, String type) {
    return db.into(db.categories).insert(
          CategoriesCompanion.insert(
            name: name,
            type: type,
            colorHex: '#EC6280',
            iconName: 'category',
          ),
        );
  }

  test(
    'filters flexible date range and single wallet while excluding transfer from totals',
    () async {
      final bcaId = await insertWallet('BCA');
      final gopayId = await insertWallet('GoPay');
      final tunaiId = await insertWallet('Tunai');
      final salaryCat = await insertCategory('Gaji', 'income');
      final foodCat = await insertCategory('Makan', 'expense');

      // Out of range (before startDate)
      await db.transactionDao.recordSingleTransaction(
        type: 'income',
        amount: 900000,
        walletId: bcaId,
        categoryId: salaryCat,
        transactionDate: DateTime(2026, 11, 14, 23, 59, 59).millisecondsSinceEpoch,
        note: 'Sebelum rentang',
      );
      // In range, start boundary 00:00:00
      await db.transactionDao.recordSingleTransaction(
        type: 'income',
        amount: 5000000,
        walletId: bcaId,
        categoryId: salaryCat,
        transactionDate: DateTime(2026, 11, 15, 0, 0, 0).millisecondsSinceEpoch,
        note: 'Gaji proyek',
      );
      // In range, different wallet (should be excluded by wallet filter)
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 25000,
        walletId: tunaiId,
        categoryId: foodCat,
        transactionDate: DateTime(2026, 11, 20, 12, 0).millisecondsSinceEpoch,
        note: 'Kopi tunai',
      );
      // In range, transfer involving BCA (source) -> included in rows, excluded from totals
      await db.transactionDao.recordTransfer(
        amount: 300000,
        sourceWalletId: bcaId,
        destinationWalletId: gopayId,
        transactionDate: DateTime(2026, 11, 25, 14, 30).millisecondsSinceEpoch,
        note: 'Top up',
      );
      // In range, end boundary 23:59:59.999
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 150000,
        walletId: bcaId,
        categoryId: foodCat,
        transactionDate: DateTime(2026, 12, 10, 23, 59, 59, 999).millisecondsSinceEpoch,
        note: 'Makan malam',
      );
      // Out of range (after endDate)
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 40000,
        walletId: bcaId,
        categoryId: foodCat,
        transactionDate: DateTime(2026, 12, 11, 0, 0, 0).millisecondsSinceEpoch,
        note: 'Sesudah rentang',
      );

      final report = await db.transactionDao.getStatementReport(
        StatementFilter(
          startDate: DateTime(2026, 11, 15, 10, 0),
          endDate: DateTime(2026, 12, 10, 8, 0),
          walletIds: {bcaId},
        ),
      );

      expect(report.walletNames, ['BCA']);
      expect(report.rows, hasLength(3));
      expect(report.rows.map((r) => r.type), ['income', 'transfer', 'expense']);
      expect(report.rows[1].displayWallet, 'BCA -> GoPay');
      expect(report.totalIncome, 5000000);
      expect(report.totalExpense, 150000);
      expect(report.netCashflow, 4850000);
    },
  );

  test(
    'starts with UTF-8 BOM, exact header, and chronological rows',
    () async {
      final bcaId = await insertWallet('BCA');
      final foodCat = await insertCategory('Makan', 'expense');
      final salaryCat = await insertCategory('Gaji', 'income');

      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 50000,
        walletId: bcaId,
        categoryId: foodCat,
        transactionDate: DateTime(2026, 12, 2, 18, 15).millisecondsSinceEpoch,
        note: 'Makan sore',
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'income',
        amount: 1000000,
        walletId: bcaId,
        categoryId: salaryCat,
        transactionDate: DateTime(2026, 12, 1, 9, 5).millisecondsSinceEpoch,
        note: 'Bonus',
      );

      final report = await db.transactionDao.getStatementReport(
        StatementFilter(
          startDate: DateTime(2026, 12, 1),
          endDate: DateTime(2026, 12, 31),
        ),
      );

      final csv = exporter.generate(report);
      expect(csv.startsWith('\uFEFF'), isTrue);

      final lines = csv.substring(1).split('\r\n');
      expect(lines[0], 'Tanggal,Jam,Tipe,Dompet,Kategori,Catatan,Nominal');
      expect(lines[1], '2026-12-01,09:05,Pemasukan,BCA,Gaji,Bonus,1000000');
      expect(lines[2], '2026-12-02,18:15,Pengeluaran,BCA,Makan,Makan sore,50000');
    },
  );

  test('escapes comma, double quotes, and newline per RFC 4180', () {
    final report = StatementReportData(
      filter: StatementFilter(
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 1),
      ),
      walletNames: const ['Tunai'],
      totalIncome: 0,
      totalExpense: 25000,
      netCashflow: -25000,
      rows: [
        StatementRow(
          dateTime: DateTime(2026, 12, 1, 12, 30),
          type: 'expense',
          walletName: 'Tunai',
          categoryName: 'Makan, Minum',
          note: 'Makan "siang", warteg\npedas',
          amount: 25000,
        ),
      ],
    );

    final csv = exporter.generate(report);
    expect(
      csv,
      '\uFEFFTanggal,Jam,Tipe,Dompet,Kategori,Catatan,Nominal\r\n'
      '2026-12-01,12:30,Pengeluaran,Tunai,"Makan, Minum","Makan ""siang"", warteg\npedas",25000',
    );
  });

  test('empty period produces valid BOM + header without error', () {
    final report = StatementReportData(
      filter: StatementFilter(
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 31),
      ),
      walletNames: const ['BCA'],
      totalIncome: 0,
      totalExpense: 0,
      netCashflow: 0,
      rows: const [],
    );

    final csv = exporter.generate(report);
    expect(csv, '\uFEFFTanggal,Jam,Tipe,Dompet,Kategori,Catatan,Nominal');
  });
}
