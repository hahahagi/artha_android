import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../../../core/utils/currency_formatter.dart';
import '../app_database.dart';
import '../tables/categories.dart';
import '../tables/debts.dart';
import '../tables/transactions.dart';
import '../tables/wallets.dart';

part 'debt_dao.g.dart';

class DebtFilter {
  final String? direction;
  final bool? isSettled;

  const DebtFilter({this.direction, this.isSettled});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DebtFilter &&
          direction == other.direction &&
          isSettled == other.isSettled;

  @override
  int get hashCode => Object.hash(direction, isSettled);
}

class DebtWithProgress {
  final Debt debt;
  final int paidAmount;
  final int paidInstallments;

  const DebtWithProgress({
    required this.debt,
    required this.paidAmount,
    required this.paidInstallments,
  });

  int get remainingAmount => math.max(0, debt.totalAmount - paidAmount);

  bool get isSettled =>
      paidAmount >= debt.totalAmount || debt.closedAt != null;

  int get effectiveRemaining => isSettled ? 0 : remainingAmount;

  double get progressRatio {
    if (debt.closedAt != null) {
      return 1.0;
    }
    if (debt.totalAmount <= 0) {
      return 0.0;
    }
    return (paidAmount / debt.totalAmount).clamp(0.0, 1.0);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DebtWithProgress &&
          debt == other.debt &&
          paidAmount == other.paidAmount &&
          paidInstallments == other.paidInstallments;

  @override
  int get hashCode => Object.hash(debt, paidAmount, paidInstallments);
}

class ActiveDebtSummary {
  final int totalPayableRemaining;
  final int totalReceivableRemaining;
  final int activePayableCount;
  final int activeReceivableCount;

  const ActiveDebtSummary({
    required this.totalPayableRemaining,
    required this.totalReceivableRemaining,
    required this.activePayableCount,
    required this.activeReceivableCount,
  });

  int get totalActiveCount => activePayableCount + activeReceivableCount;

  bool get hasActiveDebts => totalActiveCount > 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ActiveDebtSummary &&
          totalPayableRemaining == other.totalPayableRemaining &&
          totalReceivableRemaining == other.totalReceivableRemaining &&
          activePayableCount == other.activePayableCount &&
          activeReceivableCount == other.activeReceivableCount;

  @override
  int get hashCode => Object.hash(
    totalPayableRemaining,
    totalReceivableRemaining,
    activePayableCount,
    activeReceivableCount,
  );
}

@DriftAccessor(tables: [Debts, Transactions, Wallets, Categories])
class DebtDao extends DatabaseAccessor<AppDatabase> with _$DebtDaoMixin {
  DebtDao(super.db);

  static const Set<String> _allowedDirections = {'payable', 'receivable'};

  Future<int> createDebt({
    required String direction,
    required String partyName,
    required int totalAmount,
    int? installmentCount,
    int? dueDate,
    bool affectWalletNow = false,
    int? walletId,
    int? transactionDate,
    bool? paymentCountsAsExpense,
    String? note,
  }) async {
    if (!_allowedDirections.contains(direction)) {
      throw ArgumentError.value(direction, 'direction', 'Arah utang tidak valid');
    }
    final trimmedParty = partyName.trim();
    if (trimmedParty.isEmpty) {
      throw ArgumentError.value(partyName, 'partyName', 'Nama pihak wajib diisi');
    }
    if (totalAmount <= 0) {
      throw ArgumentError.value(
        totalAmount,
        'totalAmount',
        'Nominal total harus lebih dari 0',
      );
    }
    if (installmentCount != null && installmentCount < 1) {
      throw ArgumentError.value(
        installmentCount,
        'installmentCount',
        'Jumlah cicilan minimal 1',
      );
    }
    if (affectWalletNow && walletId == null) {
      throw ArgumentError.notNull('walletId');
    }

    final countsAsExpense =
        paymentCountsAsExpense ?? (direction == 'payable' && !affectWalletNow);
    if (countsAsExpense && direction != 'payable') {
      throw ArgumentError(
        'Piutang tidak dapat dicatat sebagai beban pengeluaran',
      );
    }
    if (countsAsExpense && affectWalletNow) {
      throw ArgumentError(
        'Utang yang langsung memengaruhi saldo dompet tidak boleh dicatat sebagai beban saat pembayaran',
      );
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final cleanNote = _normalizeNote(note);

    return transaction(() async {
      if (affectWalletNow) {
        await _assertWalletExists(walletId!);
      }

      final debtId = await into(debts).insert(
        DebtsCompanion.insert(
          direction: direction,
          partyName: trimmedParty,
          totalAmount: totalAmount,
          installmentCount: Value(installmentCount),
          dueDate: Value(dueDate),
          paymentCountsAsExpense: Value(countsAsExpense),
          note: Value(cleanNote),
          createdAt: now,
          updatedAt: now,
        ),
      );

      if (affectWalletNow) {
        final txType = direction == 'payable' ? 'debt_in' : 'debt_out';
        await into(transactions).insert(
          TransactionsCompanion.insert(
            type: txType,
            amount: totalAmount,
            walletId: walletId!,
            debtId: Value(debtId),
            debtEntryKind: const Value('disbursement'),
            transactionDate: transactionDate ?? now,
            note: Value(cleanNote),
            createdAt: now,
            updatedAt: now,
          ),
        );
      }

      return debtId;
    });
  }

  Future<int> recordDebtPayment({
    required int debtId,
    required int amount,
    required int walletId,
    int? categoryId,
    int? transactionDate,
    String? note,
  }) async {
    if (amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Nominal bayar harus lebih dari 0');
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final txDate = transactionDate ?? now;
    final cleanNote = _normalizeNote(note);

    return transaction(() async {
      final debt = await (select(debts)..where((d) => d.id.equals(debtId)))
          .getSingleOrNull();
      if (debt == null) {
        throw ArgumentError.value(debtId, 'debtId', 'Utang/piutang tidak ditemukan');
      }
      if (debt.isArchived) {
        throw StateError('Utang/piutang yang diarsipkan tidak dapat dibayar');
      }
      if (debt.closedAt != null) {
        throw StateError('Utang/piutang ini sudah ditandai lunas');
      }

      final paidRow = await customSelect(
        '''
        SELECT COALESCE(SUM(amount), 0) AS paid_amount
        FROM transactions
        WHERE debt_id = ? AND debt_entry_kind = 'payment'
        ''',
        variables: [Variable.withInt(debtId)],
        readsFrom: {transactions},
      ).getSingle();
      final paidAmount = paidRow.read<int>('paid_amount');
      if (paidAmount >= debt.totalAmount) {
        throw StateError('Utang/piutang ini sudah lunas');
      }
      final remainingAmount = debt.totalAmount - paidAmount;
      if (amount > remainingAmount) {
        throw ArgumentError.value(
          amount,
          'amount',
          'Nominal pembayaran melebihi sisa utang/piutang (${formatRupiah(remainingAmount)})',
        );
      }

      await _assertWalletExists(walletId);

      final int txId;
      if (debt.paymentCountsAsExpense) {
        final resolvedCategoryId = await _resolveExpenseCategoryId(categoryId);
        txId = await into(transactions).insert(
          TransactionsCompanion.insert(
            type: 'expense',
            amount: amount,
            walletId: walletId,
            categoryId: Value(resolvedCategoryId),
            debtId: Value(debtId),
            debtEntryKind: const Value('payment'),
            transactionDate: txDate,
            note: Value(cleanNote),
            createdAt: now,
            updatedAt: now,
          ),
        );
      } else {
        if (categoryId != null) {
          throw ArgumentError.value(
            categoryId,
            'categoryId',
            'Pembayaran utang/piutang non-beban tidak menggunakan kategori',
          );
        }
        final txType = debt.direction == 'payable' ? 'debt_out' : 'debt_in';
        txId = await into(transactions).insert(
          TransactionsCompanion.insert(
            type: txType,
            amount: amount,
            walletId: walletId,
            debtId: Value(debtId),
            debtEntryKind: const Value('payment'),
            transactionDate: txDate,
            note: Value(cleanNote),
            createdAt: now,
            updatedAt: now,
          ),
        );
      }

      await (update(debts)..where((d) => d.id.equals(debtId))).write(
        DebtsCompanion(updatedAt: Value(now)),
      );

      return txId;
    });
  }

  Future<void> markDebtClosed(int id) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await transaction(() async {
      final debt = await (select(debts)..where((d) => d.id.equals(id)))
          .getSingleOrNull();
      if (debt == null) {
        throw ArgumentError.value(id, 'id', 'Utang/piutang tidak ditemukan');
      }
      if (debt.isArchived) {
        throw StateError('Utang/piutang yang diarsipkan tidak dapat ditandai lunas');
      }
      if (debt.closedAt != null) {
        return;
      }

      await (update(debts)..where((d) => d.id.equals(id))).write(
        DebtsCompanion(
          closedAt: Value(now),
          updatedAt: Value(now),
        ),
      );
    });
  }

  /// Clears `closedAt` so a manually closed debt becomes active again.
  Future<void> reopenDebt(int debtId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await transaction(() async {
      final debt = await (select(debts)..where((d) => d.id.equals(debtId)))
          .getSingleOrNull();
      if (debt == null) {
        throw ArgumentError.value(debtId, 'debtId', 'Utang/piutang tidak ditemukan');
      }
      if (debt.isArchived) {
        throw StateError(
          'Pulihkan utang/piutang dari arsip terlebih dahulu sebelum membukanya kembali',
        );
      }
      if (debt.closedAt == null) {
        return;
      }

      await (update(debts)..where((d) => d.id.equals(debtId))).write(
        DebtsCompanion(
          closedAt: const Value(null),
          updatedAt: Value(now),
        ),
      );
    });
  }

  /// Soft-archives a debt regardless of whether it has linked transactions.
  Future<void> archiveDebt(int debtId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await transaction(() async {
      final existing = await (select(debts)..where((d) => d.id.equals(debtId)))
          .getSingleOrNull();
      if (existing == null) {
        throw ArgumentError.value(debtId, 'debtId', 'Utang/piutang tidak ditemukan');
      }
      if (existing.isArchived) {
        return;
      }

      await (update(debts)..where((d) => d.id.equals(debtId))).write(
        DebtsCompanion(
          isArchived: const Value(true),
          updatedAt: Value(now),
        ),
      );
    });
  }

  /// Restores an archived debt back to active/settled lists.
  Future<void> restoreDebt(int debtId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await transaction(() async {
      final existing = await (select(debts)..where((d) => d.id.equals(debtId)))
          .getSingleOrNull();
      if (existing == null) {
        throw ArgumentError.value(debtId, 'debtId', 'Utang/piutang tidak ditemukan');
      }
      if (!existing.isArchived) {
        return;
      }

      await (update(debts)..where((d) => d.id.equals(debtId))).write(
        DebtsCompanion(
          isArchived: const Value(false),
          updatedAt: Value(now),
        ),
      );
    });
  }

  /// Counts all disbursement/payment transactions linked to [debtId].
  Future<int> countDebtTransactions(int debtId) async {
    final row = await customSelect(
      '''
      SELECT COUNT(*) AS tx_count
      FROM transactions
      WHERE debt_id = ?
      ''',
      variables: [Variable.withInt(debtId)],
      readsFrom: {transactions},
    ).getSingle();
    return row.read<int>('tx_count');
  }

  /// Permanently deletes all linked transactions first (FK-safe), then deletes the debt row.
  /// Returns the number of deleted transactions.
  Future<int> deleteDebtPermanently(int debtId) async {
    return transaction(() async {
      final existing = await (select(debts)..where((d) => d.id.equals(debtId)))
          .getSingleOrNull();
      if (existing == null) {
        throw ArgumentError.value(debtId, 'debtId', 'Utang/piutang tidak ditemukan');
      }

      final deletedTxCount = await (delete(transactions)
            ..where((t) => t.debtId.equals(debtId)))
          .go();
      await (delete(debts)..where((d) => d.id.equals(debtId))).go();
      return deletedTxCount;
    });
  }

  /// Deletes permanently if no transactions reference this debt; otherwise archives it.
  /// Returns `true` when permanently deleted, `false` when archived.
  Future<bool> deleteOrArchiveDebt(int id) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return transaction(() async {
      final existing = await (select(debts)..where((d) => d.id.equals(id)))
          .getSingleOrNull();
      if (existing == null) {
        throw ArgumentError.value(id, 'id', 'Utang/piutang tidak ditemukan');
      }

      final refRow = await customSelect(
        '''
        SELECT EXISTS(
          SELECT 1 FROM transactions WHERE debt_id = ?
        ) AS has_refs
        ''',
        variables: [Variable.withInt(id)],
        readsFrom: {transactions},
      ).getSingle();

      final hasRefs = refRow.read<int>('has_refs') == 1;
      if (!hasRefs) {
        await (delete(debts)..where((d) => d.id.equals(id))).go();
        return true;
      }

      await (update(debts)..where((d) => d.id.equals(id))).write(
        DebtsCompanion(
          isArchived: const Value(true),
          updatedAt: Value(now),
        ),
      );
      return false;
    });
  }

  Stream<List<DebtWithProgress>> watchDebtsWithProgress([
    DebtFilter filter = const DebtFilter(),
  ]) {
    final direction = filter.direction;
    if (direction != null && !_allowedDirections.contains(direction)) {
      throw ArgumentError.value(direction, 'direction', 'Arah utang tidak valid');
    }

    final clauses = <String>['d.is_archived = 0'];
    final variables = <Variable>[];
    if (direction != null) {
      clauses.add('d.direction = ?');
      variables.add(Variable.withString(direction));
    }

    final sql = '''
      SELECT
        d.id, d.direction, d.party_name, d.total_amount, d.installment_count,
        d.due_date, d.payment_counts_as_expense, d.note, d.closed_at,
        d.is_archived, d.created_at, d.updated_at,
        COALESCE(
          SUM(CASE WHEN t.debt_entry_kind = 'payment' THEN t.amount ELSE 0 END),
          0
        ) AS paid_amount,
        COUNT(CASE WHEN t.debt_entry_kind = 'payment' THEN 1 END) AS paid_installments
      FROM debts d
      LEFT JOIN transactions t ON t.debt_id = d.id
      WHERE ${clauses.join(' AND ')}
      GROUP BY d.id
      ORDER BY
        CASE
          WHEN d.closed_at IS NULL AND COALESCE(
            SUM(CASE WHEN t.debt_entry_kind = 'payment' THEN t.amount ELSE 0 END),
            0
          ) < d.total_amount THEN 0
          ELSE 1
        END ASC,
        CASE WHEN d.due_date IS NULL THEN 1 ELSE 0 END ASC,
        d.due_date ASC,
        d.created_at DESC,
        d.id DESC
    ''';

    return customSelect(
      sql,
      variables: variables,
      readsFrom: {debts, transactions},
    ).watch().map((rows) {
      final items = rows.map(_readDebtWithProgress);

      final settledFilter = filter.isSettled;
      if (settledFilter == null) {
        return items.toList();
      }
      return items.where((item) => item.isSettled == settledFilter).toList();
    });
  }

  Stream<List<DebtWithProgress>> watchArchivedDebtsWithProgress() {
    const sql = '''
      SELECT
        d.id, d.direction, d.party_name, d.total_amount, d.installment_count,
        d.due_date, d.payment_counts_as_expense, d.note, d.closed_at,
        d.is_archived, d.created_at, d.updated_at,
        COALESCE(
          SUM(CASE WHEN t.debt_entry_kind = 'payment' THEN t.amount ELSE 0 END),
          0
        ) AS paid_amount,
        COUNT(CASE WHEN t.debt_entry_kind = 'payment' THEN 1 END) AS paid_installments
      FROM debts d
      LEFT JOIN transactions t ON t.debt_id = d.id
      WHERE d.is_archived = 1
      GROUP BY d.id
      ORDER BY d.updated_at DESC, d.id DESC
    ''';

    return customSelect(
      sql,
      readsFrom: {debts, transactions},
    ).watch().map((rows) => rows.map(_readDebtWithProgress).toList());
  }

  Stream<DebtWithProgress?> watchDebtById(int debtId) {
    const sql = '''
      SELECT
        d.id, d.direction, d.party_name, d.total_amount, d.installment_count,
        d.due_date, d.payment_counts_as_expense, d.note, d.closed_at,
        d.is_archived, d.created_at, d.updated_at,
        COALESCE(
          SUM(CASE WHEN t.debt_entry_kind = 'payment' THEN t.amount ELSE 0 END),
          0
        ) AS paid_amount,
        COUNT(CASE WHEN t.debt_entry_kind = 'payment' THEN 1 END) AS paid_installments
      FROM debts d
      LEFT JOIN transactions t ON t.debt_id = d.id
      WHERE d.id = ?
      GROUP BY d.id
    ''';

    return customSelect(
      sql,
      variables: [Variable.withInt(debtId)],
      readsFrom: {debts, transactions},
    ).watch().map((rows) => rows.isEmpty ? null : _readDebtWithProgress(rows.first));
  }

  DebtWithProgress _readDebtWithProgress(QueryRow row) {
    final debt = Debt(
      id: row.read<int>('id'),
      direction: row.read<String>('direction'),
      partyName: row.read<String>('party_name'),
      totalAmount: row.read<int>('total_amount'),
      installmentCount: row.readNullable<int>('installment_count'),
      dueDate: row.readNullable<int>('due_date'),
      paymentCountsAsExpense: row.read<bool>('payment_counts_as_expense'),
      note: row.readNullable<String>('note'),
      closedAt: row.readNullable<int>('closed_at'),
      isArchived: row.read<bool>('is_archived'),
      createdAt: row.read<int>('created_at'),
      updatedAt: row.read<int>('updated_at'),
    );
    return DebtWithProgress(
      debt: debt,
      paidAmount: row.read<int>('paid_amount'),
      paidInstallments: row.read<int>('paid_installments'),
    );
  }

  Stream<ActiveDebtSummary> watchActiveDebtSummary() {
    return customSelect(
      '''
      SELECT
        d.direction,
        d.total_amount,
        COALESCE(
          SUM(CASE WHEN t.debt_entry_kind = 'payment' THEN t.amount ELSE 0 END),
          0
        ) AS paid_amount
      FROM debts d
      LEFT JOIN transactions t ON t.debt_id = d.id
      WHERE d.is_archived = 0 AND d.closed_at IS NULL
      GROUP BY d.id
      ''',
      readsFrom: {debts, transactions},
    ).watch().map((rows) {
      var totalPayable = 0;
      var totalReceivable = 0;
      var payableCount = 0;
      var receivableCount = 0;

      for (final row in rows) {
        final remaining = row.read<int>('total_amount') - row.read<int>('paid_amount');
        if (remaining <= 0) {
          continue;
        }
        if (row.read<String>('direction') == 'payable') {
          totalPayable += remaining;
          payableCount++;
        } else {
          totalReceivable += remaining;
          receivableCount++;
        }
      }

      return ActiveDebtSummary(
        totalPayableRemaining: totalPayable,
        totalReceivableRemaining: totalReceivable,
        activePayableCount: payableCount,
        activeReceivableCount: receivableCount,
      );
    });
  }

  Future<void> _assertWalletExists(int walletId) async {
    final wallet = await (select(wallets)..where((w) => w.id.equals(walletId)))
        .getSingleOrNull();
    if (wallet == null) {
      throw ArgumentError.value(walletId, 'walletId', 'Dompet tidak ditemukan');
    }
    if (wallet.isArchived) {
      throw StateError(
        'Dompet "${wallet.name}" sudah diarsipkan dan tidak dapat digunakan',
      );
    }
  }

  Future<int> _resolveExpenseCategoryId(int? categoryId) async {
    if (categoryId != null) {
      final category = await (select(categories)
            ..where((c) => c.id.equals(categoryId)))
          .getSingleOrNull();
      if (category == null) {
        throw ArgumentError.value(
          categoryId,
          'categoryId',
          'Kategori tidak ditemukan',
        );
      }
      if (category.type != 'expense') {
        throw ArgumentError(
          'Kategori "${category.name}" bukan bertipe expense',
        );
      }
      if (category.isArchived) {
        throw StateError(
          'Kategori "${category.name}" sudah diarsipkan dan tidak dapat digunakan',
        );
      }
      return category.id;
    }

    final defaultCategory = await (select(categories)
          ..where(
            (c) =>
                c.name.equals('Cicilan & Utang') &
                c.type.equals('expense') &
                c.isArchived.equals(false),
          ))
        .getSingleOrNull();
    if (defaultCategory != null) {
      return defaultCategory.id;
    }

    final fallbackCategory = await (select(categories)
          ..where(
            (c) => c.type.equals('expense') & c.isArchived.equals(false),
          )
          ..orderBy([
            (c) => OrderingTerm(expression: c.isSystem),
            (c) => OrderingTerm(expression: c.id),
          ])
          ..limit(1))
        .getSingleOrNull();
    if (fallbackCategory == null) {
      throw StateError('Tidak ada kategori pengeluaran aktif yang tersedia');
    }
    return fallbackCategory.id;
  }

  String? _normalizeNote(String? note) {
    final trimmed = note?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}
