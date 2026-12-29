import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/ai/ai_client_models.dart';
import 'package:artha_android/data/ai/ai_tool_definitions.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/domain/services/ai_read_tool_executor.dart';
import 'package:artha_android/domain/services/financial_insight_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late AiReadToolExecutor executor;
  late int cashWalletId;
  late int bankWalletId;
  late int expenseCatId;
  late int incomeCatId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    executor = AiReadToolExecutor(
      db: db,
      insightService: FinancialInsightService(db),
    );

    final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
    if (wallets.length >= 2) {
      cashWalletId = wallets[0].wallet.id;
      bankWalletId = wallets[1].wallet.id;
    } else {
      cashWalletId = await db.walletDao.createWallet(
        name: 'Dompet Tunai',
        type: 'cash',
        initialBalance: 0,
        colorHex: '#355E3B',
        iconName: 'wallet',
      );
      bankWalletId = await db.walletDao.createWallet(
        name: 'Bank BCA',
        type: 'bank',
        initialBalance: 0,
        colorHex: '#2563EB',
        iconName: 'account_balance',
      );
    }

    final categories = await db.categoryDao.watchActiveCategories().first;
    expenseCatId =
        categories.firstWhere((c) => c.type == 'expense' && !c.isSystem).id;
    incomeCatId =
        categories.firstWhere((c) => c.type == 'income' && !c.isSystem).id;
  });

  tearDown(() async {
    await db.close();
  });

  test('registry has exactly 11 unique tools split into 5 read and 6 write', () {
    expect(arthaAiTools.length, 11);
    final names = arthaAiTools.map((t) => t.name).toList();
    expect(names.toSet().length, 11);

    final readTools = names.where(isReadTool).toList();
    final writeTools = names.where(isWriteTool).toList();

    expect(readTools.length, 5);
    expect(writeTools.length, 6);
    expect(readTools.toSet().intersection(writeTools.toSet()), isEmpty);
    expect(isReadTool('unknown_tool'), isFalse);
    expect(isWriteTool('unknown_tool'), isFalse);
  });

  test('get_financial_insight returns status, totals, top categories, and budgets',
      () async {
    final txDate = DateTime(2026, 12, 10, 12).millisecondsSinceEpoch;
    await db.transactionDao.recordSingleTransaction(
      type: 'income',
      amount: 5000000,
      walletId: bankWalletId,
      categoryId: incomeCatId,
      transactionDate: txDate,
      note: 'Gaji Desember',
    );
    await db.transactionDao.recordSingleTransaction(
      type: 'expense',
      amount: 1500000,
      walletId: bankWalletId,
      categoryId: expenseCatId,
      transactionDate: txDate,
      note: 'Belanja Bulanan',
    );
    await db.budgetReportDao.upsertBudget(
      categoryId: expenseCatId,
      period: const MonthPeriod(2026, 12),
      limitAmount: 2000000,
    );

    final result = await executor.execute(
      const AiToolCall(
        id: 'call_1',
        name: 'get_financial_insight',
        arguments: {'period_month': '2026-12'},
      ),
    );

    expect(result['period_month'], '2026-12');
    expect(result['status'], 'frugal');
    expect(result['status_label'], 'Hemat');
    expect(result['total_income'], 5000000);
    expect(result['total_expense'], 1500000);
    expect(result['net_cashflow'], 3500000);
    expect(result['top_categories'], isA<List<dynamic>>());
    expect((result['top_categories'] as List<dynamic>).isNotEmpty, isTrue);
    final budgets = result['budgets'] as List<dynamic>;
    expect(budgets.length, 1);
    final firstBudget = budgets.first as Map<String, dynamic>;
    expect(firstBudget['limit_amount'], 2000000);
    expect(firstBudget['spent_amount'], 1500000);
  });

  test('query_transactions caps results at 20 rows and sets truncated true',
      () async {
    for (var i = 0; i < 35; i++) {
      final date = DateTime(2026, 12, 1 + (i % 28), 10, i)
          .millisecondsSinceEpoch;
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 10000 + i * 1000,
        walletId: cashWalletId,
        categoryId: expenseCatId,
        transactionDate: date,
        note: 'Item $i',
      );
    }

    final result = await executor.execute(
      const AiToolCall(
        id: 'call_2',
        name: 'query_transactions',
        arguments: {'limit': 50, 'period_month': '2026-12'},
      ),
    );

    final items = result['transactions'] as List<dynamic>;
    expect(items.length, 20);
    expect(result['total_matched'], 35);
    expect(result['truncated'], isTrue);
  });

  test('list_wallets_and_categories returns dynamic balances and active categories',
      () async {
    await db.transactionDao.recordSingleTransaction(
      type: 'income',
      amount: 250000,
      walletId: cashWalletId,
      categoryId: incomeCatId,
      transactionDate: DateTime(2026, 12, 5).millisecondsSinceEpoch,
      note: 'Bonus',
    );
    await db.transactionDao.recordSingleTransaction(
      type: 'expense',
      amount: 50000,
      walletId: cashWalletId,
      categoryId: expenseCatId,
      transactionDate: DateTime(2026, 12, 6).millisecondsSinceEpoch,
      note: 'Makan',
    );

    final walletsBefore = await db.walletDao.watchActiveWalletsWithBalance().first;
    final expectedCashBal = walletsBefore
        .firstWhere((w) => w.wallet.id == cashWalletId)
        .currentBalance;

    final result = await executor.execute(
      const AiToolCall(
        id: 'call_3',
        name: 'list_wallets_and_categories',
        arguments: {},
      ),
    );

    final wallets = (result['wallets'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final categories = (result['categories'] as List<dynamic>)
        .cast<Map<String, dynamic>>();

    final cash = wallets.firstWhere((w) => w['id'] == cashWalletId);
    expect(cash['current_balance'], expectedCashBal);
    expect(categories.any((c) => c['id'] == expenseCatId && c['type'] == 'expense'),
        isTrue);
    expect(categories.any((c) => c['id'] == incomeCatId && c['type'] == 'income'),
        isTrue);
  });

  test('list_debts and list_recurring_rules return accurate progress and rules',
      () async {
    final debtId = await db.debtDao.createDebt(
      direction: 'payable',
      partyName: 'Budi',
      totalAmount: 1000000,
      installmentCount: 4,
      affectWalletNow: false,
    );
    await db.debtDao.recordDebtPayment(
      debtId: debtId,
      amount: 250000,
      walletId: cashWalletId,
      transactionDate: DateTime(2026, 12, 8).millisecondsSinceEpoch,
    );
    final ruleId = await db.recurringDao.createRule(
      title: 'Langganan Internet',
      type: 'expense',
      amount: 350000,
      walletId: bankWalletId,
      categoryId: expenseCatId,
      dayOfMonth: 15,
      isActive: true,
      autoPost: false,
    );

    final debtResult = await executor.execute(
      const AiToolCall(id: 'call_4', name: 'list_debts', arguments: {}),
    );
    final debts = (debtResult['debts'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final debt = debts.firstWhere((d) => d['id'] == debtId);
    expect(debt['party_name'], 'Budi');
    expect(debt['direction'], 'payable');
    expect(debt['total_amount'], 1000000);
    expect(debt['paid_amount'], 250000);
    expect(debt['remaining_amount'], 750000);
    expect(debt['paid_installments'], 1);
    expect(debt['is_settled'], isFalse);

    final recurringResult = await executor.execute(
      const AiToolCall(
        id: 'call_5',
        name: 'list_recurring_rules',
        arguments: {},
      ),
    );
    final rules = (recurringResult['rules'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final rule = rules.firstWhere((r) => r['id'] == ruleId);
    expect(rule['title'], 'Langganan Internet');
    expect(rule['amount'], 350000);
    expect(rule['day_of_month'], 15);
    expect(rule['is_active'], isTrue);
  });
}
