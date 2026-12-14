import 'package:drift/drift.dart';

@TableIndex(
  name: 'idx_debts_active',
  columns: {#isArchived, #closedAt, #direction},
)
class Debts extends Table {
  IntColumn get id => integer().autoIncrement()();

  // ignore: recursive_getters
  TextColumn get direction =>
      // ignore: recursive_getters
      text().check(direction.isIn(const ['payable', 'receivable']))();

  TextColumn get partyName => text().withLength(min: 1)();

  // ignore: recursive_getters
  IntColumn get totalAmount =>
      // ignore: recursive_getters
      integer().check(totalAmount.isBiggerThanValue(0))();

  // ignore: recursive_getters
  IntColumn get installmentCount => integer().nullable().check(
    // ignore: recursive_getters
    installmentCount.isNull() | installmentCount.isBiggerOrEqualValue(1),
  )();

  IntColumn get dueDate => integer().nullable()();

  BoolColumn get paymentCountsAsExpense =>
      boolean().withDefault(const Constant(false))();

  TextColumn get note => text().nullable()();

  IntColumn get closedAt => integer().nullable()();

  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();

  IntColumn get createdAt => integer()();

  IntColumn get updatedAt => integer()();
}
