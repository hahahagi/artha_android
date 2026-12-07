import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:file_picker/file_picker.dart';

import '../../core/utils/month_period.dart';
import '../database/app_database.dart';

class BackupValidationException implements Exception {
  final String message;

  const BackupValidationException(this.message);

  @override
  String toString() => 'BackupValidationException: $message';
}

class JsonBackupService {
  static const int currentBackupFormatVersion = 1;

  final AppDatabase _db;

  JsonBackupService(this._db);

  Future<String> exportToJsonString() async {
    return _db.transaction(() async {
      final walletsList = await (_db.select(_db.wallets)
            ..orderBy([(w) => OrderingTerm(expression: w.id)]))
          .get();
      final categoriesList = await (_db.select(_db.categories)
            ..orderBy([(c) => OrderingTerm(expression: c.id)]))
          .get();
      final budgetsList = await (_db.select(_db.budgets)
            ..orderBy([(b) => OrderingTerm(expression: b.id)]))
          .get();
      final transactionsList = await (_db.select(_db.transactions)
            ..orderBy([(t) => OrderingTerm(expression: t.id)]))
          .get();

      final payload = <String, dynamic>{
        'backup_format_version': currentBackupFormatVersion,
        'app_schema_version': _db.schemaVersion,
        'exported_at': DateTime.now().toUtc().toIso8601String(),
        'wallets': walletsList
            .map(
              (w) => {
                'id': w.id,
                'name': w.name,
                'type': w.type,
                'initial_balance': w.initialBalance,
                'color_hex': w.colorHex,
                'icon_name': w.iconName,
                'is_archived': w.isArchived,
                'created_at': w.createdAt,
              },
            )
            .toList(),
        'categories': categoriesList
            .map(
              (c) => {
                'id': c.id,
                'name': c.name,
                'type': c.type,
                'color_hex': c.colorHex,
                'icon_name': c.iconName,
                'is_system': c.isSystem,
                'is_archived': c.isArchived,
              },
            )
            .toList(),
        'budgets': budgetsList
            .map(
              (b) => {
                'id': b.id,
                'category_id': b.categoryId,
                'period_month': b.periodMonth,
                'limit_amount': b.limitAmount,
                'created_at': b.createdAt,
                'updated_at': b.updatedAt,
              },
            )
            .toList(),
        'transactions': transactionsList
            .map(
              (t) => {
                'id': t.id,
                'type': t.type,
                'amount': t.amount,
                'wallet_id': t.walletId,
                'destination_wallet_id': t.destinationWalletId,
                'category_id': t.categoryId,
                'parent_transfer_id': t.parentTransferId,
                'transaction_date': t.transactionDate,
                'note': t.note,
                'created_at': t.createdAt,
                'updated_at': t.updatedAt,
              },
            )
            .toList(),
      };

      return const JsonEncoder.withIndent('  ').convert(payload);
    });
  }

  Future<void> restoreFromJsonString(String rawJson) async {
    final decoded = _parseRootMap(rawJson);
    final version = _requireInt(decoded['backup_format_version'], 'backup_format_version');
    if (version != currentBackupFormatVersion) {
      throw BackupValidationException(
        'Versi format backup ($version) tidak didukung',
      );
    }
    final appSchemaVersion = _requirePositiveInt(
      decoded['app_schema_version'],
      'app_schema_version',
    );
    if (appSchemaVersion > _db.schemaVersion) {
      throw BackupValidationException(
        'Versi schema backup ($appSchemaVersion) lebih baru dari aplikasi (${_db.schemaVersion})',
      );
    }

    final rawWallets = _requireList(decoded['wallets'], 'wallets');
    final rawCategories = _requireList(decoded['categories'], 'categories');
    final rawBudgets = _requireList(decoded['budgets'], 'budgets');
    final rawTransactions = _requireList(decoded['transactions'], 'transactions');

    final parsedWallets = _parseWallets(rawWallets);
    final walletIds = parsedWallets.map((w) => w.id).toSet();

    final parsedCategories = _parseCategories(rawCategories);
    final categoriesById = {for (final c in parsedCategories) c.id: c};
    final hasSystemAdminFee = parsedCategories.any(
      (c) => c.name == 'Biaya Admin' && c.type == 'expense' && c.isSystem && !c.isArchived,
    );

    final parsedBudgets = _parseBudgets(rawBudgets, categoriesById);
    final parsedTransactions = _parseTransactions(
      rawTransactions,
      walletIds: walletIds,
      categoriesById: categoriesById,
    );

    final parentTxs = parsedTransactions
        .where((t) => t.parentTransferId == null)
        .toList();
    final childTxs = parsedTransactions
        .where((t) => t.parentTransferId != null)
        .toList();

    await _db.transaction(() async {
      await _db.delete(_db.transactions).go();
      await _db.delete(_db.budgets).go();
      await _db.delete(_db.categories).go();
      await _db.delete(_db.wallets).go();

      await _db.batch((batch) {
        if (parsedWallets.isNotEmpty) {
          batch.insertAll(
            _db.wallets,
            parsedWallets
                .map(
                  (w) => WalletsCompanion.insert(
                    id: Value(w.id),
                    name: w.name,
                    type: w.type,
                    initialBalance: Value(w.initialBalance),
                    colorHex: w.colorHex,
                    iconName: w.iconName,
                    isArchived: Value(w.isArchived),
                    createdAt: w.createdAt,
                  ),
                )
                .toList(),
          );
        }
        if (parsedCategories.isNotEmpty) {
          batch.insertAll(
            _db.categories,
            parsedCategories
                .map(
                  (c) => CategoriesCompanion.insert(
                    id: Value(c.id),
                    name: c.name,
                    type: c.type,
                    colorHex: c.colorHex,
                    iconName: c.iconName,
                    isSystem: Value(c.isSystem),
                    isArchived: Value(c.isArchived),
                  ),
                )
                .toList(),
          );
        }
        if (!hasSystemAdminFee) {
          batch.insert(
            _db.categories,
            CategoriesCompanion.insert(
              name: 'Biaya Admin',
              type: 'expense',
              colorHex: '#925B00',
              iconName: 'receipt_long',
              isSystem: const Value(true),
            ),
          );
        }
        if (parsedBudgets.isNotEmpty) {
          batch.insertAll(
            _db.budgets,
            parsedBudgets
                .map(
                  (b) => BudgetsCompanion.insert(
                    id: Value(b.id),
                    categoryId: b.categoryId,
                    periodMonth: b.periodMonth,
                    limitAmount: b.limitAmount,
                    createdAt: b.createdAt,
                    updatedAt: b.updatedAt,
                  ),
                )
                .toList(),
          );
        }
        if (parentTxs.isNotEmpty) {
          batch.insertAll(
            _db.transactions,
            parentTxs.map(_txToCompanion).toList(),
          );
        }
        if (childTxs.isNotEmpty) {
          batch.insertAll(
            _db.transactions,
            childTxs.map(_txToCompanion).toList(),
          );
        }
      });
    });
  }

  Future<Uri?> exportWithFilePicker() async {
    final json = await exportToJsonString();
    final now = DateTime.now();
    final timestamp =
        '${now.year.toString().padLeft(4, '0')}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}';
    final bytes = Uint8List.fromList(utf8.encode(json));
    final savedLocation = await FilePicker.saveFile(
      dialogTitle: 'Simpan Backup Artha',
      fileName: 'artha_backup_$timestamp.json',
      type: FileType.custom,
      allowedExtensions: const ['json'],
      bytes: bytes,
    );
    if (savedLocation == null || savedLocation.isEmpty) {
      return null;
    }
    return Uri.tryParse(savedLocation) ?? Uri.file(savedLocation);
  }

  Future<bool> importWithFilePicker() async {
    final result = await FilePicker.pickFiles(
      dialogTitle: 'Pulihkan Backup Artha',
      type: FileType.custom,
      allowedExtensions: const ['json'],
      allowMultiple: false,
      withData: true,
    );
    if (result == null || result.files.isEmpty) {
      return false;
    }

    final file = result.files.first;
    final Uint8List bytes;
    if (file.bytes != null) {
      bytes = file.bytes!;
    } else if (file.path != null && file.path!.isNotEmpty) {
      bytes = await file.xFile.readAsBytes();
    } else {
      throw const BackupValidationException(
        'File backup tidak dapat dibaca oleh sistem',
      );
    }

    final rawJson = utf8.decode(bytes);
    await restoreFromJsonString(rawJson);
    return true;
  }

  TransactionsCompanion _txToCompanion(Transaction t) {
    return TransactionsCompanion.insert(
      id: Value(t.id),
      type: t.type,
      amount: t.amount,
      walletId: t.walletId,
      destinationWalletId: Value(t.destinationWalletId),
      categoryId: Value(t.categoryId),
      parentTransferId: Value(t.parentTransferId),
      transactionDate: t.transactionDate,
      note: Value(t.note),
      createdAt: t.createdAt,
      updatedAt: t.updatedAt,
    );
  }

  Map<String, dynamic> _parseRootMap(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) {
        throw const BackupValidationException('Format JSON backup harus berupa objek');
      }
      return decoded;
    } on FormatException catch (e) {
      throw BackupValidationException('File JSON korup: ${e.message}');
    }
  }

  List<Wallet> _parseWallets(List<dynamic> rawList) {
    const allowedWalletTypes = {'cash', 'bank', 'ewallet', 'other'};
    final ids = <int>{};
    final result = <Wallet>[];

    for (final item in rawList) {
      final map = _requireMap(item, 'wallet');
      final id = _requirePositiveInt(map['id'], 'wallet.id');
      if (!ids.add(id)) {
        throw BackupValidationException('ID dompet duplikat: $id');
      }
      final name = _requireNonEmptyString(map['name'], 'wallet.name').trim();
      if (name.length > 60) {
        throw const BackupValidationException(
          'Nama dompet pada backup melebihi 60 karakter',
        );
      }
      final type = _requireNonEmptyString(map['type'], 'wallet.type');
      if (!allowedWalletTypes.contains(type)) {
        throw BackupValidationException('Tipe dompet tidak valid: $type');
      }
      result.add(
        Wallet(
          id: id,
          name: name,
          type: type,
          initialBalance: _requireInt(map['initial_balance'], 'wallet.initial_balance'),
          colorHex: _requireNonEmptyString(map['color_hex'], 'wallet.color_hex'),
          iconName: _requireNonEmptyString(map['icon_name'], 'wallet.icon_name'),
          isArchived: _requireBool(map['is_archived'], 'wallet.is_archived'),
          createdAt: _requireInt(map['created_at'], 'wallet.created_at'),
        ),
      );
    }
    return result;
  }

  List<Category> _parseCategories(List<dynamic> rawList) {
    const allowedCatTypes = {'income', 'expense'};
    final ids = <int>{};
    final nameTypeKeys = <String>{};
    final result = <Category>[];

    for (final item in rawList) {
      final map = _requireMap(item, 'category');
      final id = _requirePositiveInt(map['id'], 'category.id');
      if (!ids.add(id)) {
        throw BackupValidationException('ID kategori duplikat: $id');
      }
      final name = _requireNonEmptyString(map['name'], 'category.name').trim();
      if (name.length > 60) {
        throw const BackupValidationException(
          'Nama kategori pada backup melebihi 60 karakter',
        );
      }
      final type = _requireNonEmptyString(map['type'], 'category.type');
      if (!allowedCatTypes.contains(type)) {
        throw BackupValidationException('Tipe kategori tidak valid: $type');
      }
      if (!nameTypeKeys.add('$type:$name')) {
        throw BackupValidationException('Kategori duplikat: $name ($type)');
      }
      final isSystem = _requireBool(map['is_system'], 'category.is_system');
      final isArchived = _requireBool(map['is_archived'], 'category.is_archived');
      if (name == 'Biaya Admin' &&
          type == 'expense' &&
          (!isSystem || isArchived)) {
        throw const BackupValidationException(
          'Kategori sistem Biaya Admin harus bertipe sistem dan tidak boleh diarsipkan',
        );
      }
      result.add(
        Category(
          id: id,
          name: name,
          type: type,
          colorHex: _requireNonEmptyString(map['color_hex'], 'category.color_hex'),
          iconName: _requireNonEmptyString(map['icon_name'], 'category.icon_name'),
          isSystem: isSystem,
          isArchived: isArchived,
        ),
      );
    }
    return result;
  }

  List<Budget> _parseBudgets(
    List<dynamic> rawList,
    Map<int, Category> categoriesById,
  ) {
    final ids = <int>{};
    final catPeriodKeys = <String>{};
    final result = <Budget>[];

    for (final item in rawList) {
      final map = _requireMap(item, 'budget');
      final id = _requirePositiveInt(map['id'], 'budget.id');
      if (!ids.add(id)) {
        throw BackupValidationException('ID budget duplikat: $id');
      }
      final categoryId = _requirePositiveInt(map['category_id'], 'budget.category_id');
      final category = categoriesById[categoryId];
      if (category == null) {
        throw BackupValidationException(
          'Budget #$id merujuk kategori yatim ($categoryId)',
        );
      }
      if (category.type != 'expense') {
        throw BackupValidationException(
          'Budget #$id hanya boleh untuk kategori expense',
        );
      }
      final periodMonth = _requireNonEmptyString(
        map['period_month'],
        'budget.period_month',
      );
      try {
        MonthPeriod.fromKey(periodMonth);
      } on FormatException catch (_) {
        throw BackupValidationException(
          'Format period_month tidak valid pada budget #$id: $periodMonth',
        );
      }
      if (!catPeriodKeys.add('$categoryId:$periodMonth')) {
        throw BackupValidationException(
          'Budget duplikat untuk kategori $categoryId bulan $periodMonth',
        );
      }

      result.add(
        Budget(
          id: id,
          categoryId: categoryId,
          periodMonth: periodMonth,
          limitAmount: _requirePositiveInt(map['limit_amount'], 'budget.limit_amount'),
          createdAt: _requireInt(map['created_at'], 'budget.created_at'),
          updatedAt: _requireInt(map['updated_at'], 'budget.updated_at'),
        ),
      );
    }
    return result;
  }

  List<Transaction> _parseTransactions(
    List<dynamic> rawList, {
    required Set<int> walletIds,
    required Map<int, Category> categoriesById,
  }) {
    const allowedTxTypes = {'income', 'expense', 'transfer'};
    final byId = <int, Transaction>{};
    final result = <Transaction>[];

    for (final item in rawList) {
      final map = _requireMap(item, 'transaction');
      final id = _requirePositiveInt(map['id'], 'transaction.id');
      if (byId.containsKey(id)) {
        throw BackupValidationException('ID transaksi duplikat: $id');
      }
      final type = _requireNonEmptyString(map['type'], 'transaction.type');
      if (!allowedTxTypes.contains(type)) {
        throw BackupValidationException('Tipe transaksi tidak valid: $type');
      }
      final amount = _requirePositiveInt(map['amount'], 'transaction.amount');
      final walletId = _requirePositiveInt(map['wallet_id'], 'transaction.wallet_id');
      if (!walletIds.contains(walletId)) {
        throw BackupValidationException(
          'Transaksi #$id merujuk dompet yatim ($walletId)',
        );
      }

      final destWalletId = _optionalInt(
        map['destination_wallet_id'],
        'transaction.destination_wallet_id',
      );
      final categoryId = _optionalInt(
        map['category_id'],
        'transaction.category_id',
      );
      final parentTransferId = _optionalInt(
        map['parent_transfer_id'],
        'transaction.parent_transfer_id',
      );

      if (type == 'transfer') {
        if (destWalletId == null || !walletIds.contains(destWalletId)) {
          throw BackupValidationException(
            'Transfer #$id memiliki destination_wallet_id tidak valid',
          );
        }
        if (destWalletId == walletId) {
          throw BackupValidationException(
            'Transfer #$id memiliki dompet asal dan tujuan yang sama',
          );
        }
        if (categoryId != null || parentTransferId != null) {
          throw BackupValidationException(
            'Transfer #$id tidak boleh memiliki category_id atau parent_transfer_id',
          );
        }
      } else {
        if (destWalletId != null) {
          throw BackupValidationException(
            'Transaksi #$id ($type) tidak boleh memiliki destination_wallet_id',
          );
        }
        if (categoryId == null || !categoriesById.containsKey(categoryId)) {
          throw BackupValidationException(
            'Transaksi #$id merujuk kategori yatim ($categoryId)',
          );
        }
        if (categoriesById[categoryId]!.type != type) {
          throw BackupValidationException(
            'Transaksi #$id bertipe $type tidak cocok dengan kategori ${categoriesById[categoryId]!.type}',
          );
        }
        if (parentTransferId != null && type != 'expense') {
          throw BackupValidationException(
            'Transaksi anak #$id harus bertipe expense',
          );
        }
      }

      final rawNote = map['note'];
      if (rawNote != null && rawNote is! String) {
        throw const BackupValidationException('transaction.note harus String atau null');
      }

      final tx = Transaction(
        id: id,
        type: type,
        amount: amount,
        walletId: walletId,
        destinationWalletId: destWalletId,
        categoryId: categoryId,
        parentTransferId: parentTransferId,
        transactionDate: _requireInt(
          map['transaction_date'],
          'transaction.transaction_date',
        ),
        note: rawNote as String?,
        createdAt: _requireInt(map['created_at'], 'transaction.created_at'),
        updatedAt: _requireInt(map['updated_at'], 'transaction.updated_at'),
      );
      byId[id] = tx;
      result.add(tx);
    }

    for (final tx in result) {
      final parentId = tx.parentTransferId;
      if (parentId != null) {
        final parent = byId[parentId];
        if (parent == null || parent.id == tx.id || parent.type != 'transfer') {
          throw BackupValidationException(
            'Transaksi #${tx.id} merujuk parent_transfer_id yatim atau bukan transfer ($parentId)',
          );
        }
      }
    }

    return result;
  }

  Map<String, dynamic> _requireMap(Object? value, String label) {
    if (value is Map<String, dynamic>) {
      return value;
    }
    throw BackupValidationException('Entri $label tidak valid');
  }

  List<dynamic> _requireList(Object? value, String field) {
    if (value is List<dynamic>) {
      return value;
    }
    throw BackupValidationException('Field "$field" harus berupa daftar');
  }

  int _requireInt(Object? value, String field) {
    if (value is int) {
      return value;
    }
    throw BackupValidationException('Field "$field" harus berupa angka bulat');
  }

  int _requirePositiveInt(Object? value, String field) {
    final parsed = _requireInt(value, field);
    if (parsed <= 0) {
      throw BackupValidationException('Field "$field" harus > 0');
    }
    return parsed;
  }

  int? _optionalInt(Object? value, String field) {
    if (value == null) {
      return null;
    }
    return _requireInt(value, field);
  }

  String _requireNonEmptyString(Object? value, String field) {
    if (value is String && value.trim().isNotEmpty) {
      return value;
    }
    throw BackupValidationException('Field "$field" wajib berisi teks');
  }

  bool _requireBool(Object? value, String field) {
    if (value is bool) {
      return value;
    }
    throw BackupValidationException('Field "$field" harus berupa boolean');
  }
}
