import 'package:drift/drift.dart';

import 'categories.dart';
import 'wallets.dart';

class RecurringRules extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get title => text().withLength(min: 1, max: 120)();

  // ignore: recursive_getters
  TextColumn get type =>
      // ignore: recursive_getters
      text().check(type.isIn(const ['income', 'expense']))();

  // ignore: recursive_getters
  IntColumn get amount =>
      // ignore: recursive_getters
      integer().check(amount.isBiggerThanValue(0))();

  IntColumn get walletId => integer().references(Wallets, #id, onDelete: KeyAction.restrict)();

  IntColumn get targetWalletId =>
      integer().nullable().references(Wallets, #id, onDelete: KeyAction.restrict)();

  IntColumn get categoryId =>
      integer().nullable().references(Categories, #id, onDelete: KeyAction.restrict)();

  // ignore: recursive_getters
  IntColumn get dayOfMonth => integer().check(
    // ignore: recursive_getters
    dayOfMonth.isBiggerOrEqualValue(1) & dayOfMonth.isSmallerOrEqualValue(31),
  )();

  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  BoolColumn get autoPost => boolean().withDefault(const Constant(false))();

  TextColumn get lastTriggeredPeriod => text().nullable()();

  IntColumn get createdAt => integer()();

  IntColumn get updatedAt => integer()();
}
