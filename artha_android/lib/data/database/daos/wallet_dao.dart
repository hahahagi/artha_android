import 'package:drift/drift.dart';

import '../../../core/utils/artha_error.dart';
import '../../../core/utils/currency_formatter.dart';
import '../app_database.dart';
import '../tables/transactions.dart';
import '../tables/wallets.dart';

part 'wallet_dao.g.dart';

class WalletWithBalance {
  final Wallet wallet;
  final int currentBalance;

  const WalletWithBalance({required this.wallet, required this.currentBalance});

  bool get excludeFromOperationalBalance =>
      wallet.excludeFromOperationalBalance;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WalletWithBalance &&
          wallet == other.wallet &&
          currentBalance == other.currentBalance;

  @override
  int get hashCode => Object.hash(wallet, currentBalance);
}

@DriftAccessor(tables: [Wallets, Transactions])
class WalletDao extends DatabaseAccessor<AppDatabase> with _$WalletDaoMixin {
  WalletDao(super.db);

  static const Set<String> _allowedTypes = {'cash', 'bank', 'ewallet', 'other'};

  Stream<List<WalletWithBalance>> watchActiveWalletsWithBalance() {
    return _watchWalletsWithBalance(archived: false);
  }

  Stream<List<WalletWithBalance>> watchArchivedWalletsWithBalance() {
    return _watchWalletsWithBalance(archived: true);
  }

  Stream<List<WalletWithBalance>> _watchWalletsWithBalance({
    required bool archived,
  }) {
    final archivedFlag = archived ? 1 : 0;
    return customSelect(
      '''
      SELECT w.id, w.name, w.type, w.initial_balance, w.color_hex, w.icon_name,
             w.is_archived, w.exclude_from_operational_balance, w.created_at,
             w.initial_balance + COALESCE(
               SUM(
                 CASE
                   WHEN t.wallet_id = w.id AND t.type IN ('income', 'debt_in') THEN t.amount
                   WHEN t.wallet_id = w.id AND t.type IN ('expense', 'transfer', 'debt_out') THEN -t.amount
                   WHEN t.destination_wallet_id = w.id AND t.type = 'transfer' THEN t.amount
                   ELSE 0
                 END
               ),
               0
             ) AS current_balance
      FROM wallets w
      LEFT JOIN transactions t
        ON t.wallet_id = w.id OR t.destination_wallet_id = w.id
      WHERE w.is_archived = ?
      GROUP BY w.id
      ORDER BY w.id ASC
      ''',
      variables: [Variable.withInt(archivedFlag)],
      readsFrom: {wallets, transactions},
    ).watch().map((rows) {
      return rows.map((row) {
        final wallet = Wallet(
          id: row.read<int>('id'),
          name: row.read<String>('name'),
          type: row.read<String>('type'),
          initialBalance: row.read<int>('initial_balance'),
          colorHex: row.read<String>('color_hex'),
          iconName: row.read<String>('icon_name'),
          isArchived: row.read<bool>('is_archived'),
          excludeFromOperationalBalance: row.read<bool>(
            'exclude_from_operational_balance',
          ),
          createdAt: row.read<int>('created_at'),
        );
        return WalletWithBalance(
          wallet: wallet,
          currentBalance: row.read<int>('current_balance'),
        );
      }).toList();
    });
  }

  Future<int> createWallet({
    required String name,
    required String type,
    required int initialBalance,
    required String colorHex,
    required String iconName,
    bool excludeFromOperationalBalance = false,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Nama dompet wajib diisi');
    }
    if (!_allowedTypes.contains(type)) {
      throw ArgumentError.value(type, 'type', 'Tipe dompet tidak valid');
    }

    return into(wallets).insert(
      WalletsCompanion.insert(
        name: trimmedName,
        type: type,
        initialBalance: Value(initialBalance),
        colorHex: colorHex,
        iconName: iconName,
        excludeFromOperationalBalance: Value(excludeFromOperationalBalance),
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<void> updateWallet(
    int id, {
    required String name,
    required String type,
    required int initialBalance,
    required String colorHex,
    required String iconName,
    bool? excludeFromOperationalBalance,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Nama dompet wajib diisi');
    }
    if (!_allowedTypes.contains(type)) {
      throw ArgumentError.value(type, 'type', 'Tipe dompet tidak valid');
    }

    await (update(wallets)..where((w) => w.id.equals(id))).write(
      WalletsCompanion(
        name: Value(trimmedName),
        type: Value(type),
        initialBalance: Value(initialBalance),
        colorHex: Value(colorHex),
        iconName: Value(iconName),
        excludeFromOperationalBalance: excludeFromOperationalBalance == null
            ? const Value.absent()
            : Value(excludeFromOperationalBalance),
      ),
    );
  }

  /// Soft-archives the wallet when its current balance is zero, regardless of
  /// whether it has linked transactions.
  ///
  /// Throws [ArthaValidationException] when current balance is non-zero.
  Future<void> archiveWallet(int walletId) async {
    await transaction(() async {
      final wallet = await (select(wallets)..where((w) => w.id.equals(walletId)))
          .getSingleOrNull();
      if (wallet == null) {
        throw ArgumentError.value(walletId, 'walletId', 'Dompet tidak ditemukan');
      }
      if (wallet.isArchived) {
        return;
      }

      final currentBalance = await _getWalletCurrentBalance(walletId);
      if (currentBalance != 0) {
        throw ArthaValidationException(
          'Dompet "${wallet.name}" masih memiliki saldo ${formatRupiah(currentBalance)}. Kosongkan atau pindahkan saldo terlebih dahulu sebelum mengarsipkan.',
        );
      }

      await (update(wallets)..where((w) => w.id.equals(walletId))).write(
        const WalletsCompanion(isArchived: Value(true)),
      );
      await db.recurringDao.deactivateByWalletId(walletId);
    });
  }

  Future<int> _getWalletCurrentBalance(int walletId) async {
    final balRow = await customSelect(
      '''
      SELECT w.initial_balance + COALESCE(
        SUM(
          CASE
            WHEN t.wallet_id = w.id AND t.type IN ('income', 'debt_in') THEN t.amount
            WHEN t.wallet_id = w.id AND t.type IN ('expense', 'transfer', 'debt_out') THEN -t.amount
            WHEN t.destination_wallet_id = w.id AND t.type = 'transfer' THEN t.amount
            ELSE 0
          END
        ),
        0
      ) AS current_balance
      FROM wallets w
      LEFT JOIN transactions t
        ON t.wallet_id = w.id OR t.destination_wallet_id = w.id
      WHERE w.id = ?
      GROUP BY w.id
      ''',
      variables: [Variable.withInt(walletId)],
      readsFrom: {wallets, transactions},
    ).getSingle();
    return balRow.read<int>('current_balance');
  }

  /// Deletes the wallet if it has never been referenced; otherwise soft-archives it.
  /// Blocks archiving when current balance is non-zero.
  /// Returns `true` when permanently deleted, `false` when archived.
  Future<bool> deleteOrArchiveWallet(int id) async {
    return transaction(() async {
      final wallet = await (select(wallets)..where((w) => w.id.equals(id)))
          .getSingleOrNull();
      if (wallet == null) {
        throw ArgumentError.value(id, 'id', 'Dompet tidak ditemukan');
      }

      final refRow = await customSelect(
        '''
        SELECT EXISTS(
          SELECT 1 FROM transactions
          WHERE wallet_id = ? OR destination_wallet_id = ?
        ) AS has_refs
        ''',
        variables: [Variable.withInt(id), Variable.withInt(id)],
        readsFrom: {transactions},
      ).getSingle();

      final hasRefs = refRow.read<int>('has_refs') == 1;
      if (!hasRefs) {
        await (delete(wallets)..where((w) => w.id.equals(id))).go();
        return true;
      }

      final currentBalance = await _getWalletCurrentBalance(id);
      if (currentBalance != 0) {
        throw ArthaValidationException(
          'Dompet "${wallet.name}" masih memiliki saldo ${formatRupiah(currentBalance)}. Kosongkan atau pindahkan saldo terlebih dahulu sebelum mengarsipkan.',
        );
      }

      await (update(wallets)..where((w) => w.id.equals(id))).write(
        const WalletsCompanion(isArchived: Value(true)),
      );
      return false;
    });
  }

  /// Restores an archived wallet back to active wallets.
  Future<void> restoreWallet(int walletId) async {
    await transaction(() async {
      final wallet = await (select(wallets)..where((w) => w.id.equals(walletId)))
          .getSingleOrNull();
      if (wallet == null) {
        throw ArgumentError.value(walletId, 'walletId', 'Dompet tidak ditemukan');
      }
      if (!wallet.isArchived) {
        return;
      }

      await (update(wallets)..where((w) => w.id.equals(walletId))).write(
        const WalletsCompanion(isArchived: Value(false)),
      );
    });
  }
}
