import 'package:drift/drift.dart';

class Wallets extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get name => text().withLength(min: 1, max: 60)();

  // ignore: recursive_getters
  TextColumn get type => text().check(
    // ignore: recursive_getters
    type.isIn(const ['cash', 'bank', 'ewallet', 'other']),
  )();

  IntColumn get initialBalance => integer().withDefault(const Constant(0))();

  TextColumn get colorHex => text()();

  TextColumn get iconName => text()();

  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();

  BoolColumn get excludeFromOperationalBalance =>
      boolean().withDefault(const Constant(false))();

  IntColumn get createdAt => integer()();
}
