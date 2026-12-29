import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../seed/default_seed_data.dart';
import 'daos/ai_dao.dart';
import 'daos/budget_report_dao.dart';
import 'daos/category_dao.dart';
import 'daos/debt_dao.dart';
import 'daos/pending_inbox_dao.dart';
import 'daos/recurring_dao.dart';
import 'daos/transaction_dao.dart';
import 'daos/wallet_dao.dart';
import 'tables/ai_chat_messages.dart';
import 'tables/ai_chat_sessions.dart';
import 'tables/ai_monthly_insights.dart';
import 'tables/budgets.dart';
import 'tables/categories.dart';
import 'tables/debts.dart';
import 'tables/pending_transactions.dart';
import 'tables/recurring_rules.dart';
import 'tables/transactions.dart';
import 'tables/wallets.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Wallets,
    Categories,
    Transactions,
    Budgets,
    Debts,
    RecurringRules,
    PendingTransactions,
    AiMonthlyInsights,
    AiChatSessions,
    AiChatMessages,
  ],
  daos: [
    WalletDao,
    CategoryDao,
    TransactionDao,
    BudgetReportDao,
    DebtDao,
    RecurringDao,
    PendingInboxDao,
    AiDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await m.createIndex(idxAiMessagesSession);
      await seedDefaultData(this);
    },
    onUpgrade: (m, from, to) async {
      await customStatement('PRAGMA foreign_keys = OFF;');
      try {
        await transaction(() async {
          if (from < 2) {
            await m.createTable(debts);
            await m.alterTable(
              TableMigration(
                transactions,
                newColumns: [transactions.debtId, transactions.debtEntryKind],
              ),
            );
            await m.createIndex(idxDebtsActive);
            await m.createIndex(idxTxDebt);
            await into(categories).insert(
              installmentDebtCategoryCompanion(),
              mode: InsertMode.insertOrIgnore,
            );
          }
          if (from < 3) {
            await m.addColumn(wallets, wallets.excludeFromOperationalBalance);
          }
          if (from < 4) {
            await m.createTable(recurringRules);
            await m.createTable(pendingTransactions);
          }
          if (from < 5) {
            await m.createTable(aiMonthlyInsights);
            await m.createTable(aiChatSessions);
            await m.createTable(aiChatMessages);
            await m.createIndex(idxAiMessagesSession);
          }
        });
      } finally {
        await customStatement('PRAGMA foreign_keys = ON;');
      }

      final fkErrors = await customSelect('PRAGMA foreign_key_check;').get();
      if (fkErrors.isNotEmpty) {
        throw StateError(
          'Migrasi database gagal pada pemeriksaan foreign key: '
          '${fkErrors.map((row) => row.data).toList()}',
        );
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON;');
    },
  );

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'artha_cashflow');
  }
}
