import 'package:drift/drift.dart';

import 'categories.dart';
import 'recurring_rules.dart';
import 'wallets.dart';

class PendingTransactions extends Table {
  IntColumn get id => integer().autoIncrement()();

  // ignore: recursive_getters
  TextColumn get source =>
      // ignore: recursive_getters
      text().check(source.isIn(const ['recurring', 'notification']))();

  TextColumn get sourceAppPackage => text().nullable()();

  IntColumn get sourceRuleId => integer().nullable().references(
    RecurringRules,
    #id,
    onDelete: KeyAction.setNull,
  )();

  TextColumn get dedupKey => text().unique()();

  TextColumn get rawText => text().nullable()();

  // ignore: recursive_getters
  TextColumn get type =>
      // ignore: recursive_getters
      text().check(type.isIn(const ['income', 'expense', 'transfer']))();

  // ignore: recursive_getters
  IntColumn get amount =>
      // ignore: recursive_getters
      integer().check(amount.isBiggerThanValue(0))();

  IntColumn get suggestedWalletId => integer().nullable().references(
    Wallets,
    #id,
    onDelete: KeyAction.setNull,
  )();

  IntColumn get suggestedCategoryId => integer().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.setNull,
  )();

  TextColumn get note => text().withDefault(const Constant(''))();

  IntColumn get occurredAt => integer()();

  // ignore: recursive_getters
  TextColumn get status => text()
      .withDefault(const Constant('pending'))
      .check(
        // ignore: recursive_getters
        status.isIn(const ['pending', 'approved', 'dismissed']),
      )();

  IntColumn get createdAt => integer()();
}
