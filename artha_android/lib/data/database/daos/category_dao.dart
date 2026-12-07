import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/budgets.dart';
import '../tables/categories.dart';
import '../tables/transactions.dart';

part 'category_dao.g.dart';

@DriftAccessor(tables: [Categories, Transactions, Budgets])
class CategoryDao extends DatabaseAccessor<AppDatabase>
    with _$CategoryDaoMixin {
  CategoryDao(super.db);

  static const Set<String> _allowedTypes = {'income', 'expense'};

  Stream<List<Category>> watchActiveCategories({
    String? type,
    bool includeSystem = false,
  }) {
    final query = select(categories)
      ..where((c) {
        Expression<bool> predicate = c.isArchived.equals(false);
        if (!includeSystem) {
          predicate = predicate & c.isSystem.equals(false);
        }
        if (type != null) {
          predicate = predicate & c.type.equals(type);
        }
        return predicate;
      })
      ..orderBy([
        (c) => OrderingTerm(expression: c.isSystem),
        (c) => OrderingTerm(expression: c.id),
      ]);
    return query.watch();
  }

  Future<int> createCategory({
    required String name,
    required String type,
    required String colorHex,
    required String iconName,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Nama kategori wajib diisi');
    }
    if (trimmedName.length > 60) {
      throw ArgumentError.value(
        name,
        'name',
        'Nama kategori maksimal 60 karakter',
      );
    }
    if (!_allowedTypes.contains(type)) {
      throw ArgumentError.value(type, 'type', 'Tipe kategori tidak valid');
    }

    return transaction(() async {
      final existing =
          await (select(categories)..where(
                (c) => c.name.equals(trimmedName) & c.type.equals(type),
              ))
              .getSingleOrNull();
      if (existing != null) {
        if (existing.isArchived && !existing.isSystem) {
          await (update(categories)..where((c) => c.id.equals(existing.id)))
              .write(
                CategoriesCompanion(
                  colorHex: Value(colorHex),
                  iconName: Value(iconName),
                  isArchived: const Value(false),
                ),
              );
          return existing.id;
        }
        throw ArgumentError.value(
          name,
          'name',
          'Kategori "$trimmedName" sudah ada',
        );
      }

      return into(categories).insert(
        CategoriesCompanion.insert(
          name: trimmedName,
          type: type,
          colorHex: colorHex,
          iconName: iconName,
        ),
      );
    });
  }

  Future<void> updateCategory(
    int id, {
    required String name,
    required String colorHex,
    required String iconName,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Nama kategori wajib diisi');
    }
    if (trimmedName.length > 60) {
      throw ArgumentError.value(
        name,
        'name',
        'Nama kategori maksimal 60 karakter',
      );
    }

    await transaction(() async {
      final existing = await (select(categories)..where((c) => c.id.equals(id)))
          .getSingleOrNull();
      if (existing == null) {
        throw ArgumentError.value(id, 'id', 'Kategori tidak ditemukan');
      }
      if (existing.isSystem) {
        throw StateError('Kategori sistem tidak dapat diubah');
      }

      final duplicate =
          await (select(categories)..where(
                (c) =>
                    c.name.equals(trimmedName) &
                    c.type.equals(existing.type) &
                    c.id.isNotValue(id),
              ))
              .getSingleOrNull();
      if (duplicate != null) {
        throw ArgumentError.value(
          name,
          'name',
          'Nama kategori "$trimmedName" sudah digunakan',
        );
      }

      await (update(categories)..where((c) => c.id.equals(id))).write(
        CategoriesCompanion(
          name: Value(trimmedName),
          colorHex: Value(colorHex),
          iconName: Value(iconName),
        ),
      );
    });
  }

  /// Deletes the category if unused; otherwise soft-archives it.
  /// Throws [StateError] when targeting a system category (`isSystem == true`).
  Future<bool> deleteOrArchiveCategory(int id) async {
    return transaction(() async {
      final existing = await (select(categories)..where((c) => c.id.equals(id)))
          .getSingleOrNull();
      if (existing == null) {
        throw ArgumentError.value(id, 'id', 'Kategori tidak ditemukan');
      }
      if (existing.isSystem) {
        throw StateError('Kategori sistem tidak dapat dihapus');
      }

      final refRow = await customSelect(
        '''
        SELECT (
          EXISTS(SELECT 1 FROM transactions WHERE category_id = ?) OR
          EXISTS(SELECT 1 FROM budgets WHERE category_id = ?)
        ) AS has_refs
        ''',
        variables: [Variable.withInt(id), Variable.withInt(id)],
        readsFrom: {transactions, budgets},
      ).getSingle();

      final hasRefs = refRow.read<int>('has_refs') == 1;
      if (!hasRefs) {
        await (delete(categories)..where((c) => c.id.equals(id))).go();
        return true;
      }

      await (update(categories)..where((c) => c.id.equals(id))).write(
        const CategoriesCompanion(isArchived: Value(true)),
      );
      return false;
    });
  }
}
