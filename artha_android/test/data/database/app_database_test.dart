import 'package:artha_android/core/utils/currency_formatter.dart';
import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('formatRupiah dan MonthPeriod menghasilkan nilai akurat', () {
    expect(formatRupiah(1250000), 'Rp 1.250.000');
    expect(formatRupiah(-50000), '-Rp 50.000');
    expect(parseRupiahInput('Rp 75.500'), 75500);

    final dec2026 = MonthPeriod(2026, 12);
    expect(dec2026.toKey(), '2026-12');
    expect(dec2026.previous().toKey(), '2026-11');
    expect(dec2026.next().toKey(), '2027-01');
  });

  test('database mengaktifkan foreign_keys dan mengisi seed default', () async {
    final fkResult = await db.customSelect('PRAGMA foreign_keys;').getSingle();
    expect(fkResult.read<int>('foreign_keys'), 1);

    final categories = await db.select(db.categories).get();
    expect(
      categories.any((c) => c.name == 'Biaya Admin' && c.isSystem),
      isTrue,
    );

    final wallets = await db.select(db.wallets).get();
    expect(wallets.length, greaterThanOrEqualTo(2));
  });

  test('CHECK constraint menolak transfer tanpa destinationWalletId', () async {
    final wallet = (await db.select(db.wallets).get()).first;
    final now = DateTime(2026, 12, 7).millisecondsSinceEpoch;

    expect(
      () => db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              type: 'transfer',
              amount: 10000,
              walletId: wallet.id,
              transactionDate: now,
              createdAt: now,
              updatedAt: now,
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });
}
