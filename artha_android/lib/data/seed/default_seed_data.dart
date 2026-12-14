import 'package:drift/drift.dart';

import '../database/app_database.dart';

CategoriesCompanion installmentDebtCategoryCompanion() {
  return CategoriesCompanion.insert(
    name: 'Cicilan & Utang',
    type: 'expense',
    colorHex: '#C22E4D',
    iconName: 'receipt_long',
    isSystem: const Value(false),
  );
}

Future<void> seedDefaultData(AppDatabase db) async {
  final now = DateTime.now().millisecondsSinceEpoch;

  await db.batch((batch) {
    batch.insertAll(db.wallets, [
      WalletsCompanion.insert(
        name: 'Tunai',
        type: 'cash',
        initialBalance: const Value(0),
        colorHex: '#1F6E58',
        iconName: 'payments',
        createdAt: now,
      ),
      WalletsCompanion.insert(
        name: 'BCA',
        type: 'bank',
        initialBalance: const Value(0),
        colorHex: '#2B617A',
        iconName: 'account_balance',
        createdAt: now,
      ),
      WalletsCompanion.insert(
        name: 'GoPay',
        type: 'ewallet',
        initialBalance: const Value(0),
        colorHex: '#C22E4D',
        iconName: 'account_balance_wallet',
        createdAt: now,
      ),
    ]);

    batch.insertAll(db.categories, [
      CategoriesCompanion.insert(
        name: 'Makan & Minum',
        type: 'expense',
        colorHex: '#EC6280',
        iconName: 'restaurant',
      ),
      CategoriesCompanion.insert(
        name: 'Transportasi & Parkir',
        type: 'expense',
        colorHex: '#2B617A',
        iconName: 'directions_car',
      ),
      CategoriesCompanion.insert(
        name: 'Belanja',
        type: 'expense',
        colorHex: '#F0AE31',
        iconName: 'shopping_bag',
      ),
      CategoriesCompanion.insert(
        name: 'Tagihan',
        type: 'expense',
        colorHex: '#925B00',
        iconName: 'receipt',
      ),
      CategoriesCompanion.insert(
        name: 'Hiburan',
        type: 'expense',
        colorHex: '#34796B',
        iconName: 'movie',
      ),
      CategoriesCompanion.insert(
        name: 'Lainnya',
        type: 'expense',
        colorHex: '#6C7360',
        iconName: 'category',
      ),
      installmentDebtCategoryCompanion(),
      CategoriesCompanion.insert(
        name: 'Biaya Admin',
        type: 'expense',
        colorHex: '#925B00',
        iconName: 'receipt_long',
        isSystem: const Value(true),
      ),
      CategoriesCompanion.insert(
        name: 'Gaji & Bonus',
        type: 'income',
        colorHex: '#1F6E58',
        iconName: 'south_west',
      ),
      CategoriesCompanion.insert(
        name: 'Pendapatan Lain',
        type: 'income',
        colorHex: '#34796B',
        iconName: 'redeem',
      ),
    ]);
  });
}
