import 'package:drift/drift.dart';

import '../../../core/utils/month_period.dart';
import '../../export/statement_export_models.dart';
import '../app_database.dart';
import '../tables/categories.dart';
import '../tables/debts.dart';
import '../tables/transactions.dart';
import '../tables/wallets.dart';

part 'transaction_dao.g.dart';

class TransactionFilter {
  final MonthPeriod? period;
  final int? walletId;
  final String? type;
  final String? searchQuery;

  const TransactionFilter({
    this.period,
    this.walletId,
    this.type,
    this.searchQuery,
  });

  TransactionFilter copyWith({
    MonthPeriod? period,
    bool clearPeriod = false,
    int? walletId,
    bool clearWallet = false,
    String? type,
    bool clearType = false,
    String? searchQuery,
    bool clearSearch = false,
  }) {
    return TransactionFilter(
      period: clearPeriod ? null : (period ?? this.period),
      walletId: clearWallet ? null : (walletId ?? this.walletId),
      type: clearType ? null : (type ?? this.type),
      searchQuery: clearSearch ? null : (searchQuery ?? this.searchQuery),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TransactionFilter &&
          period == other.period &&
          walletId == other.walletId &&
          type == other.type &&
          searchQuery == other.searchQuery;

  @override
  int get hashCode => Object.hash(period, walletId, type, searchQuery);
}

class TransactionDetail {
  final Transaction transaction;
  final Wallet wallet;
  final Wallet? destinationWallet;
  final Category? category;
  final Transaction? linkedAdminFee;
  final Debt? debt;

  const TransactionDetail({
    required this.transaction,
    required this.wallet,
    this.destinationWallet,
    this.category,
    this.linkedAdminFee,
    this.debt,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TransactionDetail &&
          transaction == other.transaction &&
          wallet == other.wallet &&
          destinationWallet == other.destinationWallet &&
          category == other.category &&
          linkedAdminFee == other.linkedAdminFee &&
          debt == other.debt;

  @override
  int get hashCode => Object.hash(
    transaction,
    wallet,
    destinationWallet,
    category,
    linkedAdminFee,
    debt,
  );
}

@DriftAccessor(tables: [Transactions, Wallets, Categories, Debts])
class TransactionDao extends DatabaseAccessor<AppDatabase>
    with _$TransactionDaoMixin {
  TransactionDao(super.db);

  Future<int> recordSingleTransaction({
    required String type,
    required int amount,
    required int walletId,
    required int categoryId,
    required int transactionDate,
    String? note,
  }) async {
    _validateSingle(type: type, amount: amount);
    final now = DateTime.now().millisecondsSinceEpoch;
    final cleanNote = _normalizeNote(note);

    return transaction(() async {
      await _assertCategoryMatchesType(categoryId, type);
      return into(transactions).insert(
        TransactionsCompanion.insert(
          type: type,
          amount: amount,
          walletId: walletId,
          categoryId: Value(categoryId),
          transactionDate: transactionDate,
          note: Value(cleanNote),
          createdAt: now,
          updatedAt: now,
        ),
      );
    });
  }

  Future<void> updateSingleTransaction(
    int id, {
    required String type,
    required int amount,
    required int walletId,
    required int categoryId,
    required int transactionDate,
    String? note,
  }) async {
    _validateSingle(type: type, amount: amount);
    final now = DateTime.now().millisecondsSinceEpoch;
    final cleanNote = _normalizeNote(note);

    await transaction(() async {
      final existing = await (select(transactions)..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      if (existing == null) {
        throw ArgumentError.value(id, 'id', 'Transaksi tidak ditemukan');
      }
      if (existing.type == 'transfer') {
        throw StateError('Gunakan updateTransfer untuk mengubah transaksi transfer');
      }
      if (existing.debtId != null) {
        throw StateError(
          'Transaksi terkait utang/piutang tidak dapat diubah langsung; kelola dari menu Utang & Piutang.',
        );
      }
      await _assertCategoryMatchesType(categoryId, type);

      await (update(transactions)..where((t) => t.id.equals(id))).write(
        TransactionsCompanion(
          type: Value(type),
          amount: Value(amount),
          walletId: Value(walletId),
          destinationWalletId: const Value(null),
          categoryId: Value(categoryId),
          parentTransferId: const Value(null),
          transactionDate: Value(transactionDate),
          note: Value(cleanNote),
          updatedAt: Value(now),
        ),
      );
    });
  }

  Future<int> recordTransfer({
    required int amount,
    required int sourceWalletId,
    required int destinationWalletId,
    int adminFee = 0,
    required int transactionDate,
    String? note,
  }) async {
    _validateTransfer(
      amount: amount,
      sourceWalletId: sourceWalletId,
      destinationWalletId: destinationWalletId,
      adminFee: adminFee,
    );
    final now = DateTime.now().millisecondsSinceEpoch;
    final cleanNote = _normalizeNote(note);

    return transaction(() async {
      final transferId = await into(transactions).insert(
        TransactionsCompanion.insert(
          type: 'transfer',
          amount: amount,
          walletId: sourceWalletId,
          destinationWalletId: Value(destinationWalletId),
          transactionDate: transactionDate,
          note: Value(cleanNote),
          createdAt: now,
          updatedAt: now,
        ),
      );

      if (adminFee > 0) {
        await _syncLinkedAdminFee(
          transferId: transferId,
          sourceWalletId: sourceWalletId,
          adminFee: adminFee,
          transactionDate: transactionDate,
          now: now,
        );
      }

      return transferId;
    });
  }

  Future<void> updateTransfer(
    int id, {
    required int amount,
    required int sourceWalletId,
    required int destinationWalletId,
    int adminFee = 0,
    required int transactionDate,
    String? note,
  }) async {
    _validateTransfer(
      amount: amount,
      sourceWalletId: sourceWalletId,
      destinationWalletId: destinationWalletId,
      adminFee: adminFee,
    );
    final now = DateTime.now().millisecondsSinceEpoch;
    final cleanNote = _normalizeNote(note);

    await transaction(() async {
      final existing = await (select(transactions)..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      if (existing == null) {
        throw ArgumentError.value(id, 'id', 'Transaksi transfer tidak ditemukan');
      }
      if (existing.type != 'transfer') {
        throw StateError('Transaksi ini bukan tipe transfer');
      }

      await (update(transactions)..where((t) => t.id.equals(id))).write(
        TransactionsCompanion(
          amount: Value(amount),
          walletId: Value(sourceWalletId),
          destinationWalletId: Value(destinationWalletId),
          categoryId: const Value(null),
          parentTransferId: const Value(null),
          transactionDate: Value(transactionDate),
          note: Value(cleanNote),
          updatedAt: Value(now),
        ),
      );

      await _syncLinkedAdminFee(
        transferId: id,
        sourceWalletId: sourceWalletId,
        adminFee: adminFee,
        transactionDate: transactionDate,
        now: now,
      );
    });
  }

  Future<void> deleteTransaction(int id) async {
    await transaction(() async {
      final existing = await (select(transactions)..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      if (existing == null) {
        return;
      }
      if (existing.debtEntryKind == 'disbursement') {
        throw StateError(
          'Transaksi pencairan utang/piutang tidak dapat dihapus langsung. Kelola dari detail Utang & Piutang.',
        );
      }
      await (delete(transactions)..where((t) => t.id.equals(id))).go();
    });
  }

  Stream<List<TransactionDetail>> watchTransactions(TransactionFilter filter) {
    final clauses = <String>['t.parent_transfer_id IS NULL'];
    final variables = <Variable>[];

    final period = filter.period;
    if (period != null) {
      clauses.add('t.transaction_date >= ? AND t.transaction_date < ?');
      variables.add(Variable.withInt(period.startInclusive().millisecondsSinceEpoch));
      variables.add(Variable.withInt(period.endExclusive().millisecondsSinceEpoch));
    }

    final walletId = filter.walletId;
    if (walletId != null) {
      clauses.add('(t.wallet_id = ? OR t.destination_wallet_id = ?)');
      variables.add(Variable.withInt(walletId));
      variables.add(Variable.withInt(walletId));
    }

    final type = filter.type;
    if (type != null && type.isNotEmpty) {
      clauses.add('t.type = ?');
      variables.add(Variable.withString(type));
    }

    final rawSearch = filter.searchQuery?.trim();
    if (rawSearch != null && rawSearch.isNotEmpty) {
      final escaped = rawSearch
          .toLowerCase()
          .replaceAll('\\', '\\\\')
          .replaceAll('%', '\\%')
          .replaceAll('_', '\\_');
      final pattern = '%$escaped%';
      clauses.add(
        "(LOWER(COALESCE(t.note, '')) LIKE ? ESCAPE '\\' OR "
        "LOWER(COALESCE(c.name, '')) LIKE ? ESCAPE '\\' OR "
        "LOWER(sw.name) LIKE ? ESCAPE '\\' OR "
        "LOWER(COALESCE(dw.name, '')) LIKE ? ESCAPE '\\' OR "
        "LOWER(COALESCE(d.party_name, '')) LIKE ? ESCAPE '\\')",
      );
      variables.addAll([
        Variable.withString(pattern),
        Variable.withString(pattern),
        Variable.withString(pattern),
        Variable.withString(pattern),
        Variable.withString(pattern),
      ]);
    }

    final sql = '''
      SELECT
        t.id AS tx_id, t.type AS tx_type, t.amount AS tx_amount,
        t.wallet_id AS tx_wallet_id, t.destination_wallet_id AS tx_dest_wallet_id,
        t.category_id AS tx_category_id, t.parent_transfer_id AS tx_parent_transfer_id,
        t.debt_id AS tx_debt_id, t.debt_entry_kind AS tx_debt_entry_kind,
        t.transaction_date AS tx_transaction_date, t.note AS tx_note,
        t.created_at AS tx_created_at, t.updated_at AS tx_updated_at,
        sw.id AS sw_id, sw.name AS sw_name, sw.type AS sw_type,
        sw.initial_balance AS sw_initial_balance, sw.color_hex AS sw_color_hex,
        sw.icon_name AS sw_icon_name, sw.is_archived AS sw_is_archived,
        sw.exclude_from_operational_balance AS sw_exclude_from_operational_balance,
        sw.created_at AS sw_created_at,
        dw.id AS dw_id, dw.name AS dw_name, dw.type AS dw_type,
        dw.initial_balance AS dw_initial_balance, dw.color_hex AS dw_color_hex,
        dw.icon_name AS dw_icon_name, dw.is_archived AS dw_is_archived,
        dw.exclude_from_operational_balance AS dw_exclude_from_operational_balance,
        dw.created_at AS dw_created_at,
        c.id AS cat_id, c.name AS cat_name, c.type AS cat_type,
        c.color_hex AS cat_color_hex, c.icon_name AS cat_icon_name,
        c.is_system AS cat_is_system, c.is_archived AS cat_is_archived,
        fee.id AS fee_id, fee.type AS fee_type, fee.amount AS fee_amount,
        fee.wallet_id AS fee_wallet_id, fee.destination_wallet_id AS fee_dest_wallet_id,
        fee.category_id AS fee_category_id, fee.parent_transfer_id AS fee_parent_transfer_id,
        fee.debt_id AS fee_debt_id, fee.debt_entry_kind AS fee_debt_entry_kind,
        fee.transaction_date AS fee_transaction_date, fee.note AS fee_note,
        fee.created_at AS fee_created_at, fee.updated_at AS fee_updated_at,
        d.id AS debt_id, d.direction AS debt_direction, d.party_name AS debt_party_name,
        d.total_amount AS debt_total_amount, d.installment_count AS debt_installment_count,
        d.due_date AS debt_due_date, d.payment_counts_as_expense AS debt_payment_counts_as_expense,
        d.note AS debt_note, d.closed_at AS debt_closed_at,
        d.is_archived AS debt_is_archived, d.created_at AS debt_created_at,
        d.updated_at AS debt_updated_at
      FROM transactions t
      INNER JOIN wallets sw ON sw.id = t.wallet_id
      LEFT JOIN wallets dw ON dw.id = t.destination_wallet_id
      LEFT JOIN categories c ON c.id = t.category_id
      LEFT JOIN transactions fee ON fee.parent_transfer_id = t.id
      LEFT JOIN debts d ON d.id = t.debt_id
      WHERE ${clauses.join(' AND ')}
      ORDER BY t.transaction_date DESC, t.id DESC
    ''';

    return customSelect(
      sql,
      variables: variables,
      readsFrom: {transactions, wallets, categories, debts},
    ).watch().map((rows) {
      return rows.map((row) {
        final tx = _readTransaction(row, 'tx_');
        final wallet = _readWallet(row, 'sw_');
        final destWallet = row.readNullable<int>('dw_id') != null
            ? _readWallet(row, 'dw_')
            : null;
        final category = row.readNullable<int>('cat_id') != null
            ? _readCategory(row)
            : null;
        final feeTx = row.readNullable<int>('fee_id') != null
            ? _readTransaction(row, 'fee_')
            : null;
        final debt = row.readNullable<int>('debt_id') != null
            ? _readDebt(row)
            : null;
        return TransactionDetail(
          transaction: tx,
          wallet: wallet,
          destinationWallet: destWallet,
          category: category,
          linkedAdminFee: feeTx,
          debt: debt,
        );
      }).toList();
    });
  }

  Future<StatementReportData> getStatementReport(StatementFilter filter) async {
    final walletIds = filter.walletIds.toList()..sort();

    final List<Wallet> scopeWallets;
    if (walletIds.isEmpty) {
      scopeWallets = await (select(wallets)
            ..where((w) => w.isArchived.equals(false))
            ..orderBy([(w) => OrderingTerm(expression: w.id)]))
          .get();
    } else {
      scopeWallets = await (select(wallets)
            ..where((w) => w.id.isIn(walletIds))
            ..orderBy([(w) => OrderingTerm(expression: w.id)]))
          .get();
    }

    final clauses = <String>[
      "t.type IN ('income', 'expense', 'transfer')",
      't.transaction_date >= ? AND t.transaction_date <= ?',
    ];
    final variables = <Variable>[
      Variable.withInt(filter.startEpochMs),
      Variable.withInt(filter.endEpochMs),
    ];

    if (walletIds.isEmpty) {
      clauses.add(
        '(sw.is_archived = 0 OR (t.destination_wallet_id IS NOT NULL AND dw.is_archived = 0))',
      );
    } else {
      final placeholders = List.filled(walletIds.length, '?').join(', ');
      clauses.add(
        '(t.wallet_id IN ($placeholders) OR t.destination_wallet_id IN ($placeholders))',
      );
      for (final id in walletIds) {
        variables.add(Variable.withInt(id));
      }
      for (final id in walletIds) {
        variables.add(Variable.withInt(id));
      }
    }

    final sql = '''
      SELECT
        t.type AS tx_type,
        t.amount AS tx_amount,
        t.transaction_date AS tx_transaction_date,
        t.note AS tx_note,
        sw.name AS sw_name,
        dw.name AS dw_name,
        c.name AS cat_name
      FROM transactions t
      INNER JOIN wallets sw ON sw.id = t.wallet_id
      LEFT JOIN wallets dw ON dw.id = t.destination_wallet_id
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE ${clauses.join(' AND ')}
      ORDER BY t.transaction_date ASC, t.id ASC
    ''';

    final queryRows = await customSelect(
      sql,
      variables: variables,
      readsFrom: {transactions, wallets, categories},
    ).get();

    var totalIncome = 0;
    var totalExpense = 0;
    final rows = <StatementRow>[];

    for (final row in queryRows) {
      final type = row.read<String>('tx_type');
      final amount = row.read<int>('tx_amount');
      final txDateMs = row.read<int>('tx_transaction_date');
      final note = row.readNullable<String>('tx_note') ?? '';
      final walletName = row.read<String>('sw_name');
      final destWalletName = row.readNullable<String>('dw_name');
      final categoryName = row.readNullable<String>('cat_name') ??
          (type == 'transfer' ? 'Transfer' : '');

      if (type == 'income') {
        totalIncome += amount;
      } else if (type == 'expense') {
        totalExpense += amount;
      }

      rows.add(
        StatementRow(
          dateTime: DateTime.fromMillisecondsSinceEpoch(txDateMs),
          type: type,
          walletName: walletName,
          destinationWalletName: destWalletName,
          categoryName: categoryName,
          note: note,
          amount: amount,
        ),
      );
    }

    return StatementReportData(
      filter: filter,
      walletNames: scopeWallets.map((w) => w.name).toList(),
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      netCashflow: totalIncome - totalExpense,
      rows: rows,
    );
  }

  Future<void> _syncLinkedAdminFee({
    required int transferId,
    required int sourceWalletId,
    required int adminFee,
    required int transactionDate,
    required int now,
  }) async {
    final existingFee = await (select(transactions)
          ..where((t) => t.parentTransferId.equals(transferId)))
        .getSingleOrNull();

    if (adminFee == 0) {
      if (existingFee != null) {
        await (delete(transactions)..where((t) => t.id.equals(existingFee.id)))
            .go();
      }
      return;
    }

    final adminCat = await (select(categories)
          ..where((c) => c.name.equals('Biaya Admin') & c.isSystem.equals(true)))
        .getSingleOrNull();
    if (adminCat == null) {
      throw StateError('Kategori sistem Biaya Admin tidak ditemukan');
    }

    if (existingFee != null) {
      await (update(transactions)..where((t) => t.id.equals(existingFee.id)))
          .write(
        TransactionsCompanion(
          amount: Value(adminFee),
          walletId: Value(sourceWalletId),
          categoryId: Value(adminCat.id),
          transactionDate: Value(transactionDate),
          updatedAt: Value(now),
        ),
      );
    } else {
      await into(transactions).insert(
        TransactionsCompanion.insert(
          type: 'expense',
          amount: adminFee,
          walletId: sourceWalletId,
          categoryId: Value(adminCat.id),
          parentTransferId: Value(transferId),
          transactionDate: transactionDate,
          note: const Value('Biaya admin transfer'),
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
  }

  Future<void> _assertCategoryMatchesType(int categoryId, String type) async {
    final category = await (select(categories)..where((c) => c.id.equals(categoryId)))
        .getSingleOrNull();
    if (category == null) {
      throw ArgumentError.value(categoryId, 'categoryId', 'Kategori tidak ditemukan');
    }
    if (category.type != type) {
      throw ArgumentError('Kategori "${category.name}" bukan bertipe $type');
    }
  }

  void _validateSingle({required String type, required int amount}) {
    if (type != 'income' && type != 'expense') {
      throw ArgumentError.value(type, 'type', 'Tipe transaksi harus income atau expense');
    }
    if (amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Nominal harus lebih dari 0');
    }
  }

  void _validateTransfer({
    required int amount,
    required int sourceWalletId,
    required int destinationWalletId,
    required int adminFee,
  }) {
    if (sourceWalletId == destinationWalletId) {
      throw ArgumentError('Dompet asal dan tujuan tidak boleh sama');
    }
    if (amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Nominal transfer harus lebih dari 0');
    }
    if (adminFee < 0) {
      throw ArgumentError.value(adminFee, 'adminFee', 'Biaya admin minimal 0');
    }
  }

  String? _normalizeNote(String? note) {
    final trimmed = note?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  Transaction _readTransaction(QueryRow row, String prefix) {
    return Transaction(
      id: row.read<int>('${prefix}id'),
      type: row.read<String>('${prefix}type'),
      amount: row.read<int>('${prefix}amount'),
      walletId: row.read<int>('${prefix}wallet_id'),
      destinationWalletId: row.readNullable<int>('${prefix}dest_wallet_id'),
      categoryId: row.readNullable<int>('${prefix}category_id'),
      parentTransferId: row.readNullable<int>('${prefix}parent_transfer_id'),
      debtId: row.readNullable<int>('${prefix}debt_id'),
      debtEntryKind: row.readNullable<String>('${prefix}debt_entry_kind'),
      transactionDate: row.read<int>('${prefix}transaction_date'),
      note: row.readNullable<String>('${prefix}note'),
      createdAt: row.read<int>('${prefix}created_at'),
      updatedAt: row.read<int>('${prefix}updated_at'),
    );
  }

  Wallet _readWallet(QueryRow row, String prefix) {
    return Wallet(
      id: row.read<int>('${prefix}id'),
      name: row.read<String>('${prefix}name'),
      type: row.read<String>('${prefix}type'),
      initialBalance: row.read<int>('${prefix}initial_balance'),
      colorHex: row.read<String>('${prefix}color_hex'),
      iconName: row.read<String>('${prefix}icon_name'),
      isArchived: row.read<bool>('${prefix}is_archived'),
      excludeFromOperationalBalance: row.read<bool>(
        '${prefix}exclude_from_operational_balance',
      ),
      createdAt: row.read<int>('${prefix}created_at'),
    );
  }

  Category _readCategory(QueryRow row) {
    return Category(
      id: row.read<int>('cat_id'),
      name: row.read<String>('cat_name'),
      type: row.read<String>('cat_type'),
      colorHex: row.read<String>('cat_color_hex'),
      iconName: row.read<String>('cat_icon_name'),
      isSystem: row.read<bool>('cat_is_system'),
      isArchived: row.read<bool>('cat_is_archived'),
    );
  }

  Debt _readDebt(QueryRow row) {
    return Debt(
      id: row.read<int>('debt_id'),
      direction: row.read<String>('debt_direction'),
      partyName: row.read<String>('debt_party_name'),
      totalAmount: row.read<int>('debt_total_amount'),
      installmentCount: row.readNullable<int>('debt_installment_count'),
      dueDate: row.readNullable<int>('debt_due_date'),
      paymentCountsAsExpense: row.read<bool>('debt_payment_counts_as_expense'),
      note: row.readNullable<String>('debt_note'),
      closedAt: row.readNullable<int>('debt_closed_at'),
      isArchived: row.read<bool>('debt_is_archived'),
      createdAt: row.read<int>('debt_created_at'),
      updatedAt: row.read<int>('debt_updated_at'),
    );
  }
}
