import 'package:drift/drift.dart';

import 'categories.dart';
import 'wallets.dart';

@TableIndex(name: 'idx_tx_date_type', columns: {#transactionDate, #type})
@TableIndex(name: 'idx_tx_wallet', columns: {#walletId})
@TableIndex(name: 'idx_tx_dest_wallet', columns: {#destinationWalletId})
@TableIndex(name: 'idx_tx_category_date', columns: {#categoryId, #transactionDate})
@TableIndex(name: 'idx_tx_parent_transfer', columns: {#parentTransferId})
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();

  // ignore: recursive_getters
  TextColumn get type =>
      // ignore: recursive_getters
      text().check(type.isIn(const ['income', 'expense', 'transfer']))();

  // ignore: recursive_getters
  IntColumn get amount => integer().check(amount.isBiggerThanValue(0))();

  @ReferenceName('outgoingTransactions')
  IntColumn get walletId =>
      integer().references(Wallets, #id, onDelete: KeyAction.restrict)();

  @ReferenceName('incomingTransfers')
  IntColumn get destinationWalletId => integer().nullable().references(
    Wallets,
    #id,
    onDelete: KeyAction.restrict,
  )();

  IntColumn get categoryId => integer().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.restrict,
  )();

  @ReferenceName('childTransactions')
  IntColumn get parentTransferId => integer().nullable().references(
    Transactions,
    #id,
    onDelete: KeyAction.cascade,
  )();

  IntColumn get transactionDate => integer()();

  TextColumn get note => text().nullable()();

  IntColumn get createdAt => integer()();

  IntColumn get updatedAt => integer()();

  @override
  List<String> get customConstraints => [
    "CHECK ((type = 'transfer' AND destination_wallet_id IS NOT NULL AND destination_wallet_id <> wallet_id AND category_id IS NULL AND parent_transfer_id IS NULL) OR (type IN ('income', 'expense') AND destination_wallet_id IS NULL AND category_id IS NOT NULL))",
    "CHECK (parent_transfer_id IS NULL OR type = 'expense')",
  ];
}
