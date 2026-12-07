import 'package:drift/drift.dart';

class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get name => text().withLength(min: 1, max: 60)();

  // ignore: recursive_getters
  TextColumn get type => text().check(type.isIn(const ['income', 'expense']))();

  TextColumn get colorHex => text()();

  TextColumn get iconName => text()();

  BoolColumn get isSystem => boolean().withDefault(const Constant(false))();

  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();

  @override
  List<Set<Column>> get uniqueKeys => [
    {name, type},
  ];
}
