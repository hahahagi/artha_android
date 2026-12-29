import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/ai/ai_action_proposal.dart';
import 'package:artha_android/data/ai/ai_client_models.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/data/database/daos/transaction_dao.dart';
import 'package:artha_android/domain/services/ai_action_executor.dart';
import 'package:artha_android/domain/services/financial_insight_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late AiActionExecutor executor;
  late int walletA;
  late int walletB;
  late int expenseCatId;
  late int incomeCatId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    executor = AiActionExecutor(
      db: db,
      insightService: FinancialInsightService(db),
      providerLabel: 'Google Gemini',
    );

    final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
    if (wallets.length >= 2) {
      walletA = wallets[0].wallet.id;
      walletB = wallets[1].wallet.id;
    } else {
      walletA = await db.walletDao.createWallet(
        name: 'Tunai',
        type: 'cash',
        initialBalance: 0,
        colorHex: '#355E3B',
        iconName: 'wallet',
      );
      walletB = await db.walletDao.createWallet(
        name: 'BCA',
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

  test('validateAndBuildProposal builds preview without mutating DB and rejects invalid args',
      () async {
    final before = await db.transactionDao
        .watchTransactions(const TransactionFilter())
        .first;

    final validResult = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 't1',
        name: 'propose_transaction_action',
        arguments: {
          'operation': 'create',
          'type': 'expense',
          'amount': 45000,
          'wallet_id': walletA,
          'category_id': expenseCatId,
          'date': '2026-12-20',
          'note': 'Makan siang',
        },
      ),
    );
    expect(validResult.isValid, isTrue);
    expect(validResult.proposal, isNotNull);
    expect(validResult.proposal!.domain, AiActionDomain.transaction);
    expect(validResult.proposal!.isDestructive, isFalse);
    expect(validResult.proposal!.previewFields, isNotEmpty);

    // JSON round-trip check
    final decoded =
        AiActionProposal.fromJsonString(validResult.proposal!.toJsonString());
    expect(decoded.toolName, 'propose_transaction_action');
    expect(decoded.operation, 'create');
    expect(decoded.payload['amount'], 45000);

    // DB must remain untouched after validation
    final after = await db.transactionDao
        .watchTransactions(const TransactionFilter())
        .first;
    expect(after.length, before.length);

    final badWallet = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 't2',
        name: 'propose_transaction_action',
        arguments: {
          'operation': 'create',
          'type': 'expense',
          'amount': 15000,
          'wallet_id': 99999,
          'category_id': expenseCatId,
          'date': '2026-12-20',
        },
      ),
    );
    expect(badWallet.isValid, isFalse);
    expect(badWallet.validationError, isNotNull);

    final badAmount = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 't3',
        name: 'propose_transaction_action',
        arguments: {
          'operation': 'create',
          'type': 'expense',
          'amount': 0,
          'wallet_id': walletA,
          'category_id': expenseCatId,
          'date': '2026-12-20',
        },
      ),
    );
    expect(badAmount.isValid, isFalse);
    expect(badAmount.validationError, isNotNull);
  });

  test('transaction domain supports create/update/delete and blocks deleting debt disbursement',
      () async {
    // Create expense
    final createExp = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 'tx1',
        name: 'propose_transaction_action',
        arguments: {
          'operation': 'create',
          'type': 'expense',
          'amount': 25000,
          'wallet_id': walletA,
          'category_id': expenseCatId,
          'date': '2026-12-10',
          'note': 'Kopi',
        },
      ),
    );
    expect((await executor.executeProposal(createExp.proposal!)).success, isTrue);

    // Create income
    final createInc = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 'tx2',
        name: 'propose_transaction_action',
        arguments: {
          'operation': 'create',
          'type': 'income',
          'amount': 500000,
          'wallet_id': walletB,
          'category_id': incomeCatId,
          'date': '2026-12-11',
          'note': 'Freelance',
        },
      ),
    );
    expect((await executor.executeProposal(createInc.proposal!)).success, isTrue);

    // Create transfer with admin fee
    final createTrf = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 'tx3',
        name: 'propose_transaction_action',
        arguments: {
          'operation': 'create',
          'type': 'transfer',
          'amount': 100000,
          'wallet_id': walletB,
          'destination_wallet_id': walletA,
          'admin_fee': 2500,
          'date': '2026-12-12',
          'note': 'Tarik saldo',
        },
      ),
    );
    expect((await executor.executeProposal(createTrf.proposal!)).success, isTrue);

    final list = await db.transactionDao
        .watchTransactions(const TransactionFilter())
        .first;
    final kopiTx = list.firstWhere((d) => d.transaction.note == 'Kopi');
    final trfTx = list.firstWhere((d) => d.transaction.type == 'transfer');
    expect(trfTx.linkedAdminFee?.amount, 2500);

    // Update expense
    final upd = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 'tx4',
        name: 'propose_transaction_action',
        arguments: {
          'operation': 'update',
          'transaction_id': kopiTx.transaction.id,
          'type': 'expense',
          'amount': 30000,
          'wallet_id': walletA,
          'category_id': expenseCatId,
          'date': '2026-12-10',
          'note': 'Kopi Susu',
        },
      ),
    );
    expect((await executor.executeProposal(upd.proposal!)).success, isTrue);

    // Delete expense
    final del = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 'tx5',
        name: 'propose_transaction_action',
        arguments: {
          'operation': 'delete',
          'transaction_id': kopiTx.transaction.id,
        },
      ),
    );
    expect(del.isValid, isTrue);
    expect(del.proposal!.isDestructive, isTrue);
    expect((await executor.executeProposal(del.proposal!)).success, isTrue);

    // Guard: block deleting debt disbursement directly
    await db.debtDao.createDebt(
      direction: 'payable',
      partyName: 'Bank',
      totalAmount: 1000000,
      affectWalletNow: true,
      walletId: walletB,
      transactionDate: DateTime(2026, 12, 13).millisecondsSinceEpoch,
    );
    final allAfterDebt = await db.transactionDao
        .watchTransactions(const TransactionFilter())
        .first;
    final disb = allAfterDebt
        .firstWhere((d) => d.transaction.debtEntryKind == 'disbursement');

    final delDisb = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 'tx6',
        name: 'propose_transaction_action',
        arguments: {
          'operation': 'delete',
          'transaction_id': disb.transaction.id,
        },
      ),
    );
    if (delDisb.isValid) {
      final execRes = await executor.executeProposal(delDisb.proposal!);
      expect(execRes.success, isFalse);
      expect(execRes.message.toLowerCase(), contains('pencairan'));
    } else {
      expect(delDisb.validationError!.toLowerCase(), contains('pencairan'));
    }
  });

  test('budget domain supports set, copy_previous_month, and delete', () async {
    final setPrev = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 'b1',
        name: 'propose_budget_action',
        arguments: {
          'operation': 'set',
          'category_id': expenseCatId,
          'period_month': '2026-11',
          'limit_amount': 800000,
        },
      ),
    );
    expect(setPrev.isValid, isTrue);
    expect((await executor.executeProposal(setPrev.proposal!)).success, isTrue);

    final copy = await executor.validateAndBuildProposal(
      const AiToolCall(
        id: 'b2',
        name: 'propose_budget_action',
        arguments: {
          'operation': 'copy_previous_month',
          'period_month': '2026-12',
        },
      ),
    );
    expect(copy.isValid, isTrue);
    expect((await executor.executeProposal(copy.proposal!)).success, isTrue);

    final decBudgets = await db.budgetReportDao
        .watchMonthlyBudgets(const MonthPeriod(2026, 12))
        .first;
    expect(decBudgets.length, 1);
    expect(decBudgets.first.budget.limitAmount, 800000);

    final del = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 'b3',
        name: 'propose_budget_action',
        arguments: {
          'operation': 'delete',
          'budget_id': decBudgets.first.budget.id,
          'period_month': '2026-12',
        },
      ),
    );
    expect(del.isValid, isTrue);
    expect(del.proposal!.isDestructive, isTrue);
    expect((await executor.executeProposal(del.proposal!)).success, isTrue);

    final afterDel = await db.budgetReportDao
        .watchMonthlyBudgets(const MonthPeriod(2026, 12))
        .first;
    expect(afterDel, isEmpty);
  });

  test('wallet domain supports create/update/archive/restore and blocks non-zero balance archive',
      () async {
    final createRes = await executor.validateAndBuildProposal(
      const AiToolCall(
        id: 'w1',
        name: 'propose_wallet_action',
        arguments: {
          'operation': 'create',
          'name': 'Tabungan Emas',
          'type': 'other',
          'initial_balance': 0,
        },
      ),
    );
    expect(createRes.isValid, isTrue);
    expect((await executor.executeProposal(createRes.proposal!)).success, isTrue);

    var active = await db.walletDao.watchActiveWalletsWithBalance().first;
    final newWallet = active.firstWhere((w) => w.wallet.name == 'Tabungan Emas');

    final updRes = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 'w2',
        name: 'propose_wallet_action',
        arguments: {
          'operation': 'update',
          'wallet_id': newWallet.wallet.id,
          'name': 'Tabungan Utama',
          'type': 'bank',
          'initial_balance': 0,
        },
      ),
    );
    expect((await executor.executeProposal(updRes.proposal!)).success, isTrue);

    // Archive zero-balance wallet succeeds
    final archZero = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 'w3',
        name: 'propose_wallet_action',
        arguments: {
          'operation': 'archive',
          'wallet_id': newWallet.wallet.id,
        },
      ),
    );
    expect(archZero.proposal!.isDestructive, isTrue);
    expect((await executor.executeProposal(archZero.proposal!)).success, isTrue);

    // Restore wallet succeeds
    final restoreRes = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 'w4',
        name: 'propose_wallet_action',
        arguments: {
          'operation': 'restore',
          'wallet_id': newWallet.wallet.id,
        },
      ),
    );
    expect((await executor.executeProposal(restoreRes.proposal!)).success, isTrue);

    // Archive non-zero wallet fails safely
    await db.transactionDao.recordSingleTransaction(
      type: 'income',
      amount: 100000,
      walletId: newWallet.wallet.id,
      categoryId: incomeCatId,
      transactionDate: DateTime(2026, 12, 15).millisecondsSinceEpoch,
    );
    final archNonZero = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 'w5',
        name: 'propose_wallet_action',
        arguments: {
          'operation': 'archive',
          'wallet_id': newWallet.wallet.id,
        },
      ),
    );
    expect(archNonZero.isValid, isTrue);
    final failExec = await executor.executeProposal(archNonZero.proposal!);
    expect(failExec.success, isFalse);
    expect(failExec.message.toLowerCase(), contains('saldo'));
  });

  test('debt domain supports create/payment/close/archive and blocks overpayment',
      () async {
    final createRes = await executor.validateAndBuildProposal(
      const AiToolCall(
        id: 'd1',
        name: 'propose_debt_action',
        arguments: {
          'operation': 'create',
          'direction': 'payable',
          'party_name': 'Siti',
          'total_amount': 500000,
          'affect_wallet_now': false,
        },
      ),
    );
    expect(createRes.isValid, isTrue);
    expect((await executor.executeProposal(createRes.proposal!)).success, isTrue);

    final debts = await db.debtDao.watchDebtsWithProgress().first;
    final siti = debts.firstWhere((d) => d.debt.partyName == 'Siti');

    // Overpayment blocked safely
    final overPay = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 'd2',
        name: 'propose_debt_action',
        arguments: {
          'operation': 'record_payment',
          'debt_id': siti.debt.id,
          'amount': 600000,
          'wallet_id': walletA,
        },
      ),
    );
    if (overPay.isValid) {
      final execOver = await executor.executeProposal(overPay.proposal!);
      expect(execOver.success, isFalse);
      expect(execOver.message.toLowerCase(), contains('melebihi'));
    } else {
      expect(overPay.validationError!.toLowerCase(), contains('melebihi'));
    }

    // Valid partial payment
    final pay = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 'd3',
        name: 'propose_debt_action',
        arguments: {
          'operation': 'record_payment',
          'debt_id': siti.debt.id,
          'amount': 200000,
          'wallet_id': walletA,
        },
      ),
    );
    expect((await executor.executeProposal(pay.proposal!)).success, isTrue);

    // Mark closed
    final closeRes = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 'd4',
        name: 'propose_debt_action',
        arguments: {
          'operation': 'mark_closed',
          'debt_id': siti.debt.id,
        },
      ),
    );
    expect((await executor.executeProposal(closeRes.proposal!)).success, isTrue);

    // Archive
    final archRes = await executor.validateAndBuildProposal(
      AiToolCall(
        id: 'd5',
        name: 'propose_debt_action',
        arguments: {
          'operation': 'archive',
          'debt_id': siti.debt.id,
        },
      ),
    );
    expect(archRes.proposal!.isDestructive, isTrue);
    expect((await executor.executeProposal(archRes.proposal!)).success, isTrue);
  });

  test('recurring domain sets initialLastTriggeredPeriod for past day and supports CRUD',
      () async {
    final now = DateTime(2026, 12, 20);
    final customExec = AiActionExecutor(
      db: db,
      insightService: FinancialInsightService(db),
      providerLabel: 'Google Gemini',
      nowProvider: () => now,
    );

    final createRes = await customExec.validateAndBuildProposal(
      AiToolCall(
        id: 'r1',
        name: 'propose_recurring_action',
        arguments: {
          'operation': 'create',
          'title': 'Listrik PLN',
          'type': 'expense',
          'amount': 300000,
          'wallet_id': walletB,
          'category_id': expenseCatId,
          'day_of_month': 5, // already passed on Dec 20
        },
      ),
    );
    expect(createRes.isValid, isTrue);
    expect((await customExec.executeProposal(createRes.proposal!)).success, isTrue);

    final rules = await db.recurringDao.watchAllRules().first;
    final pln = rules.firstWhere((r) => r.title == 'Listrik PLN');
    expect(pln.lastTriggeredPeriod, '2026-12');

    final upd = await customExec.validateAndBuildProposal(
      AiToolCall(
        id: 'r2',
        name: 'propose_recurring_action',
        arguments: {
          'operation': 'update',
          'rule_id': pln.id,
          'title': 'Listrik & Air',
          'type': 'expense',
          'amount': 400000,
          'wallet_id': walletB,
          'category_id': expenseCatId,
          'day_of_month': 25,
          'is_active': true,
          'auto_post': false,
        },
      ),
    );
    expect((await customExec.executeProposal(upd.proposal!)).success, isTrue);

    final toggle = await customExec.validateAndBuildProposal(
      AiToolCall(
        id: 'r3',
        name: 'propose_recurring_action',
        arguments: {
          'operation': 'toggle_active',
          'rule_id': pln.id,
          'is_active': false,
        },
      ),
    );
    expect((await customExec.executeProposal(toggle.proposal!)).success, isTrue);
    final toggled = (await db.recurringDao.watchAllRules().first)
        .firstWhere((r) => r.id == pln.id);
    expect(toggled.isActive, isFalse);

    final del = await customExec.validateAndBuildProposal(
      AiToolCall(
        id: 'r4',
        name: 'propose_recurring_action',
        arguments: {
          'operation': 'delete',
          'rule_id': pln.id,
        },
      ),
    );
    expect(del.proposal!.isDestructive, isTrue);
    expect((await customExec.executeProposal(del.proposal!)).success, isTrue);
    expect(await db.recurringDao.watchAllRules().first, isEmpty);
  });

  test('save_monthly_insight_report saves summary with current dataFingerprint',
      () async {
    await db.transactionDao.recordSingleTransaction(
      type: 'expense',
      amount: 120000,
      walletId: walletA,
      categoryId: expenseCatId,
      transactionDate: DateTime(2026, 12, 10).millisecondsSinceEpoch,
    );
    final expectedInsight = await FinancialInsightService(db)
        .computeMonthlyInsight(const MonthPeriod(2026, 12));

    final proposalRes = await executor.validateAndBuildProposal(
      const AiToolCall(
        id: 'rep1',
        name: 'save_monthly_insight_report',
        arguments: {
          'period_month': '2026-12',
          'summary_text': 'Pengeluaran bulan Desember terkendali dengan baik.',
        },
      ),
    );
    expect(proposalRes.isValid, isTrue);
    expect(proposalRes.proposal!.domain, AiActionDomain.report);
    expect((await executor.executeProposal(proposalRes.proposal!)).success, isTrue);

    final saved = await db.aiDao.getMonthlyInsight('2026-12');
    expect(saved, isNotNull);
    expect(saved!.summaryText, 'Pengeluaran bulan Desember terkendali dengan baik.');
    expect(saved.dataFingerprint, expectedInsight.dataFingerprint);
    expect(saved.providerLabel, 'Google Gemini');
  });

  test('destructive flag is always true for delete and archive operations',
      () async {
    final txId = await db.transactionDao.recordSingleTransaction(
      type: 'expense',
      amount: 10000,
      walletId: walletA,
      categoryId: expenseCatId,
      transactionDate: DateTime(2026, 12, 10).millisecondsSinceEpoch,
    );
    await db.budgetReportDao.upsertBudget(
      categoryId: expenseCatId,
      period: const MonthPeriod(2026, 12),
      limitAmount: 100000,
    );
    final budgetId = (await db.budgetReportDao
            .watchMonthlyBudgets(const MonthPeriod(2026, 12))
            .first)
        .first
        .budget
        .id;
    final emptyWalletId = await db.walletDao.createWallet(
      name: 'Kosong',
      type: 'other',
      initialBalance: 0,
      colorHex: '#64748B',
      iconName: 'wallet',
    );
    final debtId = await db.debtDao.createDebt(
      direction: 'receivable',
      partyName: 'Andi',
      totalAmount: 50000,
    );
    final ruleId = await db.recurringDao.createRule(
      title: 'Musik',
      type: 'expense',
      amount: 55000,
      walletId: walletA,
      categoryId: expenseCatId,
      dayOfMonth: 28,
    );

    final calls = <AiToolCall>[
      AiToolCall(
        id: 'd_tx',
        name: 'propose_transaction_action',
        arguments: {'operation': 'delete', 'transaction_id': txId},
      ),
      AiToolCall(
        id: 'd_bg',
        name: 'propose_budget_action',
        arguments: {
          'operation': 'delete',
          'budget_id': budgetId,
          'period_month': '2026-12',
        },
      ),
      AiToolCall(
        id: 'd_wl',
        name: 'propose_wallet_action',
        arguments: {'operation': 'archive', 'wallet_id': emptyWalletId},
      ),
      AiToolCall(
        id: 'd_db',
        name: 'propose_debt_action',
        arguments: {'operation': 'archive', 'debt_id': debtId},
      ),
      AiToolCall(
        id: 'd_rc',
        name: 'propose_recurring_action',
        arguments: {'operation': 'delete', 'rule_id': ruleId},
      ),
    ];

    for (final call in calls) {
      final res = await executor.validateAndBuildProposal(call);
      expect(res.isValid, isTrue, reason: '${call.name} should be valid');
      expect(
        res.proposal!.isDestructive,
        isTrue,
        reason: '${call.name} (${call.arguments['operation']}) must be destructive',
      );
    }
  });
}
