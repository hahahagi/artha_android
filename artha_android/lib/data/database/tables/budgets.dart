import 'package:drift/drift.dart';

import 'categories.dart';

class Budgets extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get categoryId =>
      integer().references(Categories, #id, onDelete: KeyAction.restrict)();

  TextColumn get periodMonth => text()();

  // ignore: recursive_getters
  IntColumn get limitAmount =>
      // ignore: recursive_getters
      integer().check(limitAmount.isBiggerThanValue(0))();

  IntColumn get createdAt => integer()();

  IntColumn get updatedAt => integer()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {categoryId, periodMonth},
  ];
}
