import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/pending_transactions.dart';

part 'pending_inbox_dao.g.dart';

@DriftAccessor(tables: [PendingTransactions])
class PendingInboxDao extends DatabaseAccessor<AppDatabase>
    with _$PendingInboxDaoMixin {
  PendingInboxDao(super.db);

  Stream<List<PendingTransaction>> watchPendingItems() {
    return (select(pendingTransactions)
          ..where((p) => p.status.equals('pending'))
          ..orderBy([
            (p) => OrderingTerm.desc(p.occurredAt),
            (p) => OrderingTerm.desc(p.id),
          ]))
        .watch();
  }

  /// Inserts [entry] if no row with the same `dedupKey` exists.
  /// Returns `true` if inserted, `false` if duplicate was ignored.
  Future<bool> insertIfNotDuplicate(PendingTransactionsCompanion entry) async {
    if (!entry.dedupKey.present) {
      throw ArgumentError.value(
        entry.dedupKey,
        'entry.dedupKey',
        'dedupKey wajib diisi',
      );
    }
    final dedupKey = entry.dedupKey.value;
    return transaction(() async {
      final existing = await (select(pendingTransactions)
            ..where((p) => p.dedupKey.equals(dedupKey)))
          .getSingleOrNull();
      if (existing != null) {
        return false;
      }
      await into(pendingTransactions).insert(entry);
      return true;
    });
  }

  /// Atomically approves a pending item, records it into `transactions`, and
  /// updates its status to `'approved'`.
  ///
  /// Supports `'income'`, `'expense'`, and `'transfer'` (with distinct
  /// [walletId] and [targetWalletId]). Throws [StateError] when the item does
  /// not exist or is no longer `'pending'`.
  Future<int> approvePendingItem(
    int pendingId, {
    required String type,
    required int walletId,
    int? targetWalletId,
    int? categoryId,
    required int amount,
    required String note,
    required DateTime occurredAt,
  }) async {
    if (type != 'income' && type != 'expense' && type != 'transfer') {
      throw ArgumentError.value(
        type,
        'type',
        'Tipe transaksi harus income, expense, atau transfer',
      );
    }
    if (amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Nominal harus lebih dari 0');
    }
    if (type == 'transfer') {
      if (targetWalletId == null || targetWalletId == walletId) {
        throw ArgumentError(
          'Dompet asal dan tujuan wajib diisi dan harus berbeda untuk transfer',
        );
      }
    } else if (categoryId == null) {
      throw ArgumentError.value(
        categoryId,
        'categoryId',
        'Kategori wajib dipilih untuk transaksi $type',
      );
    }

    return transaction(() async {
      final item = await (select(pendingTransactions)
            ..where((p) => p.id.equals(pendingId)))
          .getSingleOrNull();
      if (item == null) {
        throw StateError('Item antrean verifikasi tidak ditemukan.');
      }
      if (item.status != 'pending') {
        throw StateError(
          'Item antrean verifikasi sudah diproses sebelumnya.',
        );
      }

      final txDateMs = occurredAt.millisecondsSinceEpoch;
      final int txId;
      if (type == 'transfer') {
        txId = await db.transactionDao.recordTransfer(
          amount: amount,
          sourceWalletId: walletId,
          destinationWalletId: targetWalletId!,
          transactionDate: txDateMs,
          note: note,
        );
      } else {
        txId = await db.transactionDao.recordSingleTransaction(
          type: type,
          amount: amount,
          walletId: walletId,
          categoryId: categoryId!,
          transactionDate: txDateMs,
          note: note,
        );
      }

      final updated = await (update(pendingTransactions)
            ..where(
              (p) => p.id.equals(pendingId) & p.status.equals('pending'),
            ))
          .write(const PendingTransactionsCompanion(status: Value('approved')));
      if (updated == 0) {
        throw StateError(
          'Item antrean verifikasi sudah diproses sebelumnya.',
        );
      }

      return txId;
    });
  }

  Future<void> dismissPendingItem(int pendingId) async {
    await (update(pendingTransactions)..where(
          (p) => p.id.equals(pendingId) & p.status.equals('pending'),
        ))
        .write(const PendingTransactionsCompanion(status: Value('dismissed')));
  }
}
