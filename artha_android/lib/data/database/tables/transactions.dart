import 'package:drift/drift.dart';

import 'categories.dart';
import 'debts.dart';
import 'wallets.dart';

@TableIndex(name: 'idx_tx_date_type', columns: {#transactionDate, #type})
@TableIndex(name: 'idx_tx_wallet', columns: {#walletId})
@TableIndex(name: 'idx_tx_dest_wallet', columns: {#destinationWalletId})
@TableIndex(name: 'idx_tx_category_date', columns: {#categoryId, #transactionDate})
@TableIndex(name: 'idx_tx_parent_transfer', columns: {#parentTransferId})
@TableIndex(name: 'idx_tx_debt', columns: {#debtId, #debtEntryKind})
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();

  // ignore: recursive_getters
  TextColumn get type => text().check(
    // ignore: recursive_getters
    type.isIn(const ['income', 'expense', 'transfer', 'debt_in', 'debt_out']),
  )();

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

  IntColumn get debtId => integer().nullable().references(
    Debts,
    #id,
    onDelete: KeyAction.restrict,
  )();

  // ignore: recursive_getters
  TextColumn get debtEntryKind => text().nullable().check(
    // ignore: recursive_getters
    debtEntryKind.isNull() |
        // ignore: recursive_getters
        debtEntryKind.isIn(const ['disbursement', 'payment']),
  )();

  IntColumn get transactionDate => integer()();

  TextColumn get note => text().nullable()();

  IntColumn get createdAt => integer()();

  IntColumn get updatedAt => integer()();

  @override
  List<String> get customConstraints => [
    "CHECK ("
        "(type = 'transfer' AND destination_wallet_id IS NOT NULL AND destination_wallet_id <> wallet_id AND category_id IS NULL AND parent_transfer_id IS NULL AND debt_id IS NULL AND debt_entry_kind IS NULL) "
        "OR (type = 'income' AND destination_wallet_id IS NULL AND category_id IS NOT NULL AND debt_id IS NULL AND debt_entry_kind IS NULL) "
        "OR (type = 'expense' AND destination_wallet_id IS NULL AND category_id IS NOT NULL AND ((debt_id IS NULL AND debt_entry_kind IS NULL) OR (debt_id IS NOT NULL AND debt_entry_kind = 'payment'))) "
        "OR (type IN ('debt_in', 'debt_out') AND destination_wallet_id IS NULL AND category_id IS NULL AND debt_id IS NOT NULL AND debt_entry_kind IN ('disbursement', 'payment'))"
        ")",
    "CHECK (parent_transfer_id IS NULL OR (type = 'expense' AND debt_id IS NULL AND debt_entry_kind IS NULL))",
  ];
}
