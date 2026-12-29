import 'package:drift/drift.dart';

import 'package:artha_android/core/utils/artha_error.dart';
import 'package:artha_android/core/utils/currency_formatter.dart';
import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/ai/ai_action_proposal.dart';
import 'package:artha_android/data/ai/ai_client_models.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/domain/services/financial_insight_service.dart';

class AiActionExecutor {
  AiActionExecutor({
    required AppDatabase db,
    FinancialInsightService? insightService,
    this.providerLabel = 'AI BYOK',
    DateTime Function()? nowProvider,
  })  : _db = db,
        _insightService = insightService ?? FinancialInsightService(db),
        _nowProvider = nowProvider ?? DateTime.now;

  static const String _defaultWalletColorHex = '#355E3B';
  static const String _defaultWalletIconName = 'wallet';
  static const Set<String> _allowedWalletTypes = <String>{
    'cash',
    'bank',
    'ewallet',
    'other',
  };

  final AppDatabase _db;
  final FinancialInsightService _insightService;
  final String providerLabel;
  final DateTime Function() _nowProvider;

  Future<AiProposalValidationResult> validateAndBuildProposal(
    AiToolCall call,
  ) async {
    return switch (call.name) {
      'propose_transaction_action' => _validateTransaction(call.arguments),
      'propose_budget_action' => _validateBudget(call.arguments),
      'propose_wallet_action' => _validateWallet(call.arguments),
      'propose_debt_action' => _validateDebt(call.arguments),
      'propose_recurring_action' => _validateRecurring(call.arguments),
      'save_monthly_insight_report' => _validateReport(call.arguments),
      _ => AiProposalValidationResult.invalid(
          'Aksi "${call.name}" tidak dikenali.',
        ),
    };
  }

  Future<AiExecutionResult> executeProposal(AiActionProposal proposal) async {
    try {
      final message = switch (proposal.domain) {
        AiActionDomain.transaction => await _executeTransaction(proposal),
        AiActionDomain.budget => await _executeBudget(proposal),
        AiActionDomain.wallet => await _executeWallet(proposal),
        AiActionDomain.debt => await _executeDebt(proposal),
        AiActionDomain.recurring => await _executeRecurring(proposal),
        AiActionDomain.report => await _executeReport(proposal),
      };
      return AiExecutionResult(success: true, message: message);
    } on Object catch (error) {
      return AiExecutionResult(
        success: false,
        message: formatUserError(error),
      );
    }
  }

  // --- VALIDATORS (READ-ONLY) ---

  Future<AiProposalValidationResult> _validateTransaction(
    Map<String, dynamic> args,
  ) async {
    final op = _string(args['operation']);
    if (op != 'create' && op != 'update' && op != 'delete') {
      return const AiProposalValidationResult.invalid(
        'Operasi transaksi harus create, update, atau delete.',
      );
    }

    if (op == 'delete') {
      final txId = _int(args['transaction_id']);
      if (txId == null) {
        return const AiProposalValidationResult.invalid(
          'ID transaksi wajib diisi untuk operasi delete.',
        );
      }
      final existing = await (_db.select(_db.transactions)
            ..where((t) => t.id.equals(txId)))
          .getSingleOrNull();
      if (existing == null) {
        return AiProposalValidationResult.invalid(
          'Transaksi dengan ID $txId tidak ditemukan.',
        );
      }
      return AiProposalValidationResult.valid(
        AiActionProposal(
          toolName: 'propose_transaction_action',
          domain: AiActionDomain.transaction,
          operation: 'delete',
          title: 'Hapus Transaksi',
          isDestructive: true,
          previewFields: <AiPreviewField>[
            AiPreviewField(label: 'ID', value: '#$txId'),
            AiPreviewField(label: 'Tipe', value: existing.type),
            AiPreviewField(
              label: 'Nominal',
              value: formatRupiah(existing.amount),
              semanticTone: 'negative',
            ),
            if (existing.note != null && existing.note!.isNotEmpty)
              AiPreviewField(label: 'Catatan', value: existing.note!),
          ],
          payload: <String, dynamic>{'transaction_id': txId},
        ),
      );
    }

    final txId = op == 'update' ? _int(args['transaction_id']) : null;
    if (op == 'update') {
      if (txId == null) {
        return const AiProposalValidationResult.invalid(
          'ID transaksi wajib diisi untuk operasi update.',
        );
      }
      final existing = await (_db.select(_db.transactions)
            ..where((t) => t.id.equals(txId)))
          .getSingleOrNull();
      if (existing == null) {
        return AiProposalValidationResult.invalid(
          'Transaksi dengan ID $txId tidak ditemukan.',
        );
      }
    }

    final type = _string(args['type']);
    if (type != 'income' && type != 'expense' && type != 'transfer') {
      return const AiProposalValidationResult.invalid(
        'Tipe transaksi harus income, expense, atau transfer.',
      );
    }

    final amount = _int(args['amount']);
    if (amount == null || amount <= 0) {
      return const AiProposalValidationResult.invalid(
        'Nominal transaksi harus lebih dari 0.',
      );
    }

    final walletId = _int(args['wallet_id']);
    if (walletId == null) {
      return const AiProposalValidationResult.invalid(
        'ID dompet wajib diisi.',
      );
    }
    final wallet = await _findWallet(walletId);
    if (wallet == null) {
      return AiProposalValidationResult.invalid(
        'Dompet dengan ID $walletId tidak ditemukan.',
      );
    }
    if (wallet.isArchived) {
      return AiProposalValidationResult.invalid(
        'Dompet "${wallet.name}" sudah diarsipkan.',
      );
    }

    final date = _parseIsoDate(args['date']) ?? _nowProvider();
    final dateStr = _formatIsoDate(date);
    final note = _nullableString(args['note']);

    if (type == 'transfer') {
      final destWalletId = _int(args['destination_wallet_id']);
      if (destWalletId == null) {
        return const AiProposalValidationResult.invalid(
          'ID dompet tujuan wajib diisi untuk transfer.',
        );
      }
      if (destWalletId == walletId) {
        return const AiProposalValidationResult.invalid(
          'Dompet asal dan tujuan tidak boleh sama.',
        );
      }
      final destWallet = await _findWallet(destWalletId);
      if (destWallet == null) {
        return AiProposalValidationResult.invalid(
          'Dompet tujuan dengan ID $destWalletId tidak ditemukan.',
        );
      }
      if (destWallet.isArchived) {
        return AiProposalValidationResult.invalid(
          'Dompet tujuan "${destWallet.name}" sudah diarsipkan.',
        );
      }
      final adminFee = _int(args['admin_fee']) ?? 0;
      if (adminFee < 0) {
        return const AiProposalValidationResult.invalid(
          'Biaya admin tidak boleh negatif.',
        );
      }

      return AiProposalValidationResult.valid(
        AiActionProposal(
          toolName: 'propose_transaction_action',
          domain: AiActionDomain.transaction,
          operation: op!,
          title: op == 'create' ? 'Catat Transfer' : 'Ubah Transfer',
          isDestructive: false,
          previewFields: <AiPreviewField>[
            AiPreviewField(label: 'Nominal', value: formatRupiah(amount)),
            AiPreviewField(
              label: 'Dari -> Ke',
              value: '${wallet.name} -> ${destWallet.name}',
            ),
            if (adminFee > 0)
              AiPreviewField(
                label: 'Biaya Admin',
                value: formatRupiah(adminFee),
                semanticTone: 'negative',
              ),
            AiPreviewField(label: 'Tanggal', value: dateStr),
            if (note != null) AiPreviewField(label: 'Catatan', value: note),
          ],
          payload: <String, dynamic>{
            if (txId != null) 'transaction_id': txId,
            'type': type,
            'amount': amount,
            'wallet_id': walletId,
            'destination_wallet_id': destWalletId,
            'admin_fee': adminFee,
            'date': dateStr,
            'note': note,
          },
        ),
      );
    }

    final categoryId = _int(args['category_id']);
    if (categoryId == null) {
      return const AiProposalValidationResult.invalid(
        'ID kategori wajib diisi untuk pemasukan atau pengeluaran.',
      );
    }
    final category = await _findCategory(categoryId);
    if (category == null) {
      return AiProposalValidationResult.invalid(
        'Kategori dengan ID $categoryId tidak ditemukan.',
      );
    }
    if (category.type != type) {
      return AiProposalValidationResult.invalid(
        'Kategori "${category.name}" bukan bertipe $type.',
      );
    }
    if (category.isArchived) {
      return AiProposalValidationResult.invalid(
        'Kategori "${category.name}" sudah diarsipkan.',
      );
    }

    return AiProposalValidationResult.valid(
      AiActionProposal(
        toolName: 'propose_transaction_action',
        domain: AiActionDomain.transaction,
        operation: op!,
        title: op == 'create'
            ? (type == 'income' ? 'Catat Pemasukan' : 'Catat Pengeluaran')
            : 'Ubah Transaksi',
        isDestructive: false,
        previewFields: <AiPreviewField>[
          AiPreviewField(
            label: 'Nominal',
            value: formatRupiah(amount),
            semanticTone: type == 'income' ? 'positive' : 'negative',
          ),
          AiPreviewField(label: 'Dompet', value: wallet.name),
          AiPreviewField(label: 'Kategori', value: category.name),
          AiPreviewField(label: 'Tanggal', value: dateStr),
          if (note != null) AiPreviewField(label: 'Catatan', value: note),
        ],
        payload: <String, dynamic>{
          if (txId != null) 'transaction_id': txId,
          'type': type,
          'amount': amount,
          'wallet_id': walletId,
          'category_id': categoryId,
          'date': dateStr,
          'note': note,
        },
      ),
    );
  }

  Future<AiProposalValidationResult> _validateBudget(
    Map<String, dynamic> args,
  ) async {
    final op = _string(args['operation']);
    if (op != 'set' && op != 'delete' && op != 'copy_previous_month') {
      return const AiProposalValidationResult.invalid(
        'Operasi budget harus set, delete, atau copy_previous_month.',
      );
    }
    final period = _parseMonthPeriod(args['period_month']);
    if (period == null) {
      return const AiProposalValidationResult.invalid(
        'Periode bulan harus berformat YYYY-MM.',
      );
    }
    final periodKey = period.toKey();

    if (op == 'copy_previous_month') {
      return AiProposalValidationResult.valid(
        AiActionProposal(
          toolName: 'propose_budget_action',
          domain: AiActionDomain.budget,
          operation: op!,
          title: 'Salin Budget Bulan Sebelumnya',
          isDestructive: false,
          previewFields: <AiPreviewField>[
            AiPreviewField(label: 'Dari', value: period.previous().toKey()),
            AiPreviewField(label: 'Ke', value: periodKey),
          ],
          payload: <String, dynamic>{'period_month': periodKey},
        ),
      );
    }

    if (op == 'delete') {
      var budgetId = _int(args['budget_id']);
      final categoryId = _int(args['category_id']);
      Budget? existing;
      if (budgetId != null) {
        final targetBudgetId = budgetId;
        existing = await (_db.select(_db.budgets)
              ..where((b) => b.id.equals(targetBudgetId)))
            .getSingleOrNull();
      } else if (categoryId != null) {
        existing = await (_db.select(_db.budgets)
              ..where(
                (b) =>
                    b.categoryId.equals(categoryId) &
                    b.periodMonth.equals(periodKey),
              ))
            .getSingleOrNull();
        budgetId = existing?.id;
      }
      if (existing == null || budgetId == null) {
        return const AiProposalValidationResult.invalid(
          'Target budget yang akan dihapus tidak ditemukan.',
        );
      }
      final cat = await _findCategory(existing.categoryId);
      return AiProposalValidationResult.valid(
        AiActionProposal(
          toolName: 'propose_budget_action',
          domain: AiActionDomain.budget,
          operation: 'delete',
          title: 'Hapus Budget',
          isDestructive: true,
          previewFields: <AiPreviewField>[
            AiPreviewField(label: 'Periode', value: existing.periodMonth),
            AiPreviewField(label: 'Kategori', value: cat?.name ?? '-'),
            AiPreviewField(
              label: 'Limit',
              value: formatRupiah(existing.limitAmount),
              semanticTone: 'negative',
            ),
          ],
          payload: <String, dynamic>{
            'budget_id': budgetId,
            'period_month': existing.periodMonth,
          },
        ),
      );
    }

    final categoryId = _int(args['category_id']);
    if (categoryId == null) {
      return const AiProposalValidationResult.invalid(
        'ID kategori wajib diisi untuk mengatur budget.',
      );
    }
    final cat = await _findCategory(categoryId);
    if (cat == null) {
      return AiProposalValidationResult.invalid(
        'Kategori dengan ID $categoryId tidak ditemukan.',
      );
    }
    if (cat.type != 'expense') {
      return AiProposalValidationResult.invalid(
        'Budget hanya berlaku untuk kategori pengeluaran (expense).',
      );
    }
    final limitAmount = _int(args['limit_amount']);
    if (limitAmount == null || limitAmount <= 0) {
      return const AiProposalValidationResult.invalid(
        'Limit budget harus lebih dari 0.',
      );
    }

    return AiProposalValidationResult.valid(
      AiActionProposal(
        toolName: 'propose_budget_action',
        domain: AiActionDomain.budget,
        operation: 'set',
        title: 'Atur Budget Bulanan',
        isDestructive: false,
        previewFields: <AiPreviewField>[
          AiPreviewField(label: 'Periode', value: periodKey),
          AiPreviewField(label: 'Kategori', value: cat.name),
          AiPreviewField(label: 'Limit', value: formatRupiah(limitAmount)),
        ],
        payload: <String, dynamic>{
          'category_id': categoryId,
          'period_month': periodKey,
          'limit_amount': limitAmount,
        },
      ),
    );
  }

  Future<AiProposalValidationResult> _validateWallet(
    Map<String, dynamic> args,
  ) async {
    final op = _string(args['operation']);
    if (op != 'create' && op != 'update' && op != 'archive' && op != 'restore') {
      return const AiProposalValidationResult.invalid(
        'Operasi dompet harus create, update, archive, atau restore.',
      );
    }

    if (op == 'archive' || op == 'restore') {
      final walletId = _int(args['wallet_id']);
      if (walletId == null) {
        return AiProposalValidationResult.invalid(
          'ID dompet wajib diisi untuk operasi $op.',
        );
      }
      final wallet = await _findWallet(walletId);
      if (wallet == null) {
        return AiProposalValidationResult.invalid(
          'Dompet dengan ID $walletId tidak ditemukan.',
        );
      }
      return AiProposalValidationResult.valid(
        AiActionProposal(
          toolName: 'propose_wallet_action',
          domain: AiActionDomain.wallet,
          operation: op!,
          title: op == 'archive' ? 'Arsipkan Dompet' : 'Pulihkan Dompet',
          isDestructive: op == 'archive',
          previewFields: <AiPreviewField>[
            AiPreviewField(label: 'Dompet', value: wallet.name),
            AiPreviewField(label: 'Tipe', value: wallet.type),
          ],
          payload: <String, dynamic>{'wallet_id': walletId},
        ),
      );
    }

    final name = _nullableString(args['name']);
    if (name == null) {
      return const AiProposalValidationResult.invalid(
        'Nama dompet wajib diisi.',
      );
    }
    final type = _string(args['type']) ?? 'other';
    if (!_allowedWalletTypes.contains(type)) {
      return const AiProposalValidationResult.invalid(
        'Tipe dompet harus cash, bank, ewallet, atau other.',
      );
    }
    final initialBalance = _int(args['initial_balance']) ?? 0;
    final colorHex = _nullableString(args['color_hex']) ?? _defaultWalletColorHex;
    final iconName = _nullableString(args['icon_name']) ?? _defaultWalletIconName;
    final excludeRaw = args['exclude_from_operational_balance'];
    final exclude = excludeRaw is bool ? excludeRaw : null;

    int? walletId;
    if (op == 'update') {
      walletId = _int(args['wallet_id']);
      if (walletId == null) {
        return const AiProposalValidationResult.invalid(
          'ID dompet wajib diisi untuk operasi update.',
        );
      }
      final existing = await _findWallet(walletId);
      if (existing == null) {
        return AiProposalValidationResult.invalid(
          'Dompet dengan ID $walletId tidak ditemukan.',
        );
      }
    }

    return AiProposalValidationResult.valid(
      AiActionProposal(
        toolName: 'propose_wallet_action',
        domain: AiActionDomain.wallet,
        operation: op!,
        title: op == 'create' ? 'Tambah Dompet' : 'Ubah Dompet',
        isDestructive: false,
        previewFields: <AiPreviewField>[
          AiPreviewField(label: 'Nama', value: name),
          AiPreviewField(label: 'Tipe', value: type),
          AiPreviewField(label: 'Saldo Awal', value: formatRupiah(initialBalance)),
        ],
        payload: <String, dynamic>{
          if (walletId != null) 'wallet_id': walletId,
          'name': name,
          'type': type,
          'initial_balance': initialBalance,
          'color_hex': colorHex,
          'icon_name': iconName,
          if (exclude != null) 'exclude_from_operational_balance': exclude,
        },
      ),
    );
  }

  Future<AiProposalValidationResult> _validateDebt(
    Map<String, dynamic> args,
  ) async {
    final op = _string(args['operation']);
    if (op != 'create' &&
        op != 'record_payment' &&
        op != 'mark_closed' &&
        op != 'archive') {
      return const AiProposalValidationResult.invalid(
        'Operasi utang harus create, record_payment, mark_closed, atau archive.',
      );
    }

    if (op == 'mark_closed' || op == 'archive') {
      final debtId = _int(args['debt_id']);
      if (debtId == null) {
        return AiProposalValidationResult.invalid(
          'ID utang/piutang wajib diisi untuk operasi $op.',
        );
      }
      final debt = await (_db.select(_db.debts)..where((d) => d.id.equals(debtId)))
          .getSingleOrNull();
      if (debt == null) {
        return AiProposalValidationResult.invalid(
          'Utang/piutang dengan ID $debtId tidak ditemukan.',
        );
      }
      return AiProposalValidationResult.valid(
        AiActionProposal(
          toolName: 'propose_debt_action',
          domain: AiActionDomain.debt,
          operation: op!,
          title: op == 'archive' ? 'Arsipkan Utang/Piutang' : 'Tandai Lunas',
          isDestructive: op == 'archive',
          previewFields: <AiPreviewField>[
            AiPreviewField(label: 'Pihak', value: debt.partyName),
            AiPreviewField(label: 'Total', value: formatRupiah(debt.totalAmount)),
          ],
          payload: <String, dynamic>{'debt_id': debtId},
        ),
      );
    }

    if (op == 'record_payment') {
      final debtId = _int(args['debt_id']);
      if (debtId == null) {
        return const AiProposalValidationResult.invalid(
          'ID utang/piutang wajib diisi.',
        );
      }
      final debt = await (_db.select(_db.debts)..where((d) => d.id.equals(debtId)))
          .getSingleOrNull();
      if (debt == null) {
        return AiProposalValidationResult.invalid(
          'Utang/piutang dengan ID $debtId tidak ditemukan.',
        );
      }
      final amount = _int(args['amount']);
      if (amount == null || amount <= 0) {
        return const AiProposalValidationResult.invalid(
          'Nominal pembayaran harus lebih dari 0.',
        );
      }
      final walletId = _int(args['wallet_id']);
      if (walletId == null) {
        return const AiProposalValidationResult.invalid(
          'ID dompet wajib diisi untuk pembayaran.',
        );
      }
      final wallet = await _findWallet(walletId);
      if (wallet == null) {
        return AiProposalValidationResult.invalid(
          'Dompet dengan ID $walletId tidak ditemukan.',
        );
      }
      final categoryId = _int(args['category_id']);
      final date = _parseIsoDate(args['date']) ?? _nowProvider();
      final dateStr = _formatIsoDate(date);
      final note = _nullableString(args['note']);

      return AiProposalValidationResult.valid(
        AiActionProposal(
          toolName: 'propose_debt_action',
          domain: AiActionDomain.debt,
          operation: 'record_payment',
          title: 'Bayar Cicilan Utang/Piutang',
          isDestructive: false,
          previewFields: <AiPreviewField>[
            AiPreviewField(label: 'Pihak', value: debt.partyName),
            AiPreviewField(label: 'Nominal Bayar', value: formatRupiah(amount)),
            AiPreviewField(label: 'Dompet', value: wallet.name),
            AiPreviewField(label: 'Tanggal', value: dateStr),
          ],
          payload: <String, dynamic>{
            'debt_id': debtId,
            'amount': amount,
            'wallet_id': walletId,
            if (categoryId != null) 'category_id': categoryId,
            'date': dateStr,
            'note': note,
          },
        ),
      );
    }

    // create
    final direction = _string(args['direction']);
    if (direction != 'payable' && direction != 'receivable') {
      return const AiProposalValidationResult.invalid(
        'Arah utang harus payable atau receivable.',
      );
    }
    final partyName = _nullableString(args['party_name']);
    if (partyName == null) {
      return const AiProposalValidationResult.invalid(
        'Nama pihak wajib diisi.',
      );
    }
    final totalAmount = _int(args['total_amount']);
    if (totalAmount == null || totalAmount <= 0) {
      return const AiProposalValidationResult.invalid(
        'Nominal total utang/piutang harus lebih dari 0.',
      );
    }
    final affectWalletNow = args['affect_wallet_now'] == true;
    final walletId = _int(args['wallet_id']);
    if (affectWalletNow) {
      if (walletId == null) {
        return const AiProposalValidationResult.invalid(
          'ID dompet wajib diisi jika affect_wallet_now aktif.',
        );
      }
      final wallet = await _findWallet(walletId);
      if (wallet == null) {
        return AiProposalValidationResult.invalid(
          'Dompet dengan ID $walletId tidak ditemukan.',
        );
      }
    }
    final installmentCount = _int(args['installment_count']);
    final dueDate = _parseIsoDate(args['due_date']);
    final date = _parseIsoDate(args['date']) ?? _nowProvider();
    final countsAsExpense = args['payment_counts_as_expense'] is bool
        ? args['payment_counts_as_expense'] as bool
        : null;
    final note = _nullableString(args['note']);

    return AiProposalValidationResult.valid(
      AiActionProposal(
        toolName: 'propose_debt_action',
        domain: AiActionDomain.debt,
        operation: 'create',
        title: direction == 'payable' ? 'Catat Utang Baru' : 'Catat Piutang Baru',
        isDestructive: false,
        previewFields: <AiPreviewField>[
          AiPreviewField(label: 'Pihak', value: partyName),
          AiPreviewField(
            label: 'Total',
            value: formatRupiah(totalAmount),
          ),
          if (installmentCount != null)
            AiPreviewField(label: 'Cicilan', value: '${installmentCount}x'),
          if (dueDate != null)
            AiPreviewField(label: 'Jatuh Tempo', value: _formatIsoDate(dueDate)),
        ],
        payload: <String, dynamic>{
          'direction': direction,
          'party_name': partyName,
          'total_amount': totalAmount,
          if (installmentCount != null) 'installment_count': installmentCount,
          if (dueDate != null) 'due_date': _formatIsoDate(dueDate),
          'affect_wallet_now': affectWalletNow,
          if (walletId != null) 'wallet_id': walletId,
          'date': _formatIsoDate(date),
          if (countsAsExpense != null)
            'payment_counts_as_expense': countsAsExpense,
          'note': note,
        },
      ),
    );
  }

  Future<AiProposalValidationResult> _validateRecurring(
    Map<String, dynamic> args,
  ) async {
    final op = _string(args['operation']);
    if (op != 'create' &&
        op != 'update' &&
        op != 'toggle_active' &&
        op != 'delete') {
      return const AiProposalValidationResult.invalid(
        'Operasi rutin harus create, update, toggle_active, atau delete.',
      );
    }

    if (op == 'delete' || op == 'toggle_active') {
      final ruleId = _int(args['rule_id']);
      if (ruleId == null) {
        return AiProposalValidationResult.invalid(
          'ID aturan rutin wajib diisi untuk operasi $op.',
        );
      }
      final targetRuleId = ruleId;
      final existing = await (_db.select(_db.recurringRules)
            ..where((r) => r.id.equals(targetRuleId)))
          .getSingleOrNull();
      if (existing == null) {
        return AiProposalValidationResult.invalid(
          'Aturan rutin dengan ID $targetRuleId tidak ditemukan.',
        );
      }
      final nextActive = args['is_active'] is bool
          ? args['is_active'] as bool
          : !existing.isActive;
      return AiProposalValidationResult.valid(
        AiActionProposal(
          toolName: 'propose_recurring_action',
          domain: AiActionDomain.recurring,
          operation: op!,
          title: op == 'delete'
              ? 'Hapus Jadwal Rutin'
              : (nextActive ? 'Aktifkan Jadwal Rutin' : 'Nonaktifkan Jadwal Rutin'),
          isDestructive: op == 'delete',
          previewFields: <AiPreviewField>[
            AiPreviewField(label: 'Judul', value: existing.title),
            AiPreviewField(label: 'Nominal', value: formatRupiah(existing.amount)),
            if (op == 'toggle_active')
              AiPreviewField(
                label: 'Status Baru',
                value: nextActive ? 'Aktif' : 'Nonaktif',
              ),
          ],
          payload: <String, dynamic>{
            'rule_id': ruleId,
            if (op == 'toggle_active') 'is_active': nextActive,
          },
        ),
      );
    }

    int? ruleId;
    if (op == 'update') {
      ruleId = _int(args['rule_id']);
      if (ruleId == null) {
        return const AiProposalValidationResult.invalid(
          'ID aturan rutin wajib diisi untuk operasi update.',
        );
      }
      final targetRuleId = ruleId;
      final existing = await (_db.select(_db.recurringRules)
            ..where((r) => r.id.equals(targetRuleId)))
          .getSingleOrNull();
      if (existing == null) {
        return AiProposalValidationResult.invalid(
          'Aturan rutin dengan ID $targetRuleId tidak ditemukan.',
        );
      }
    }

    final title = _nullableString(args['title']);
    if (title == null) {
      return const AiProposalValidationResult.invalid(
        'Judul jadwal rutin wajib diisi.',
      );
    }
    final type = _string(args['type']);
    if (type != 'income' && type != 'expense') {
      return const AiProposalValidationResult.invalid(
        'Tipe jadwal rutin harus income atau expense.',
      );
    }
    final amount = _int(args['amount']);
    if (amount == null || amount <= 0) {
      return const AiProposalValidationResult.invalid(
        'Nominal jadwal rutin harus lebih dari 0.',
      );
    }
    final walletId = _int(args['wallet_id']);
    if (walletId == null) {
      return const AiProposalValidationResult.invalid(
        'ID dompet wajib diisi untuk jadwal rutin.',
      );
    }
    final wallet = await _findWallet(walletId);
    if (wallet == null) {
      return AiProposalValidationResult.invalid(
        'Dompet dengan ID $walletId tidak ditemukan.',
      );
    }
    final categoryId = _int(args['category_id']);
    if (categoryId != null) {
      final cat = await _findCategory(categoryId);
      if (cat == null) {
        return AiProposalValidationResult.invalid(
          'Kategori dengan ID $categoryId tidak ditemukan.',
        );
      }
    }
    final dayOfMonth = _int(args['day_of_month']);
    if (dayOfMonth == null || dayOfMonth < 1 || dayOfMonth > 31) {
      return const AiProposalValidationResult.invalid(
        'Tanggal jatuh tempo harus antara 1 sampai 31.',
      );
    }
    final isActive = args['is_active'] is bool ? args['is_active'] as bool : true;
    final autoPost = args['auto_post'] == true;

    return AiProposalValidationResult.valid(
      AiActionProposal(
        toolName: 'propose_recurring_action',
        domain: AiActionDomain.recurring,
        operation: op!,
        title: op == 'create' ? 'Tambah Jadwal Rutin' : 'Ubah Jadwal Rutin',
        isDestructive: false,
        previewFields: <AiPreviewField>[
          AiPreviewField(label: 'Judul', value: title),
          AiPreviewField(label: 'Nominal', value: formatRupiah(amount)),
          AiPreviewField(label: 'Dompet', value: wallet.name),
          AiPreviewField(label: 'Setiap Tanggal', value: '$dayOfMonth'),
        ],
        payload: <String, dynamic>{
          if (ruleId != null) 'rule_id': ruleId,
          'title': title,
          'type': type,
          'amount': amount,
          'wallet_id': walletId,
          if (categoryId != null) 'category_id': categoryId,
          'day_of_month': dayOfMonth,
          'is_active': isActive,
          'auto_post': autoPost,
        },
      ),
    );
  }

  Future<AiProposalValidationResult> _validateReport(
    Map<String, dynamic> args,
  ) async {
    final period = _parseMonthPeriod(args['period_month']);
    if (period == null) {
      return const AiProposalValidationResult.invalid(
        'Periode bulan harus berformat YYYY-MM.',
      );
    }
    final summaryText = _nullableString(args['summary_text']);
    if (summaryText == null) {
      return const AiProposalValidationResult.invalid(
        'Teks ringkasan analisis wajib diisi.',
      );
    }

    return AiProposalValidationResult.valid(
      AiActionProposal(
        toolName: 'save_monthly_insight_report',
        domain: AiActionDomain.report,
        operation: 'save',
        title: 'Simpan Ringkasan Insight AI',
        isDestructive: false,
        previewFields: <AiPreviewField>[
          AiPreviewField(label: 'Periode', value: period.toKey()),
          AiPreviewField(
            label: 'Ringkasan',
            value: summaryText.length > 120
                ? '${summaryText.substring(0, 120)}...'
                : summaryText,
          ),
        ],
        payload: <String, dynamic>{
          'period_month': period.toKey(),
          'summary_text': summaryText,
        },
      ),
    );
  }

  // --- EXECUTORS (OFFICIAL DAOS) ---

  Future<String> _executeTransaction(AiActionProposal proposal) async {
    final p = proposal.payload;
    switch (proposal.operation) {
      case 'delete':
        final txId = _int(p['transaction_id'])!;
        await _db.transactionDao.deleteTransaction(txId);
        return 'Transaksi berhasil dihapus.';
      case 'create':
        final type = _string(p['type'])!;
        final dateMs = (_parseIsoDate(p['date']) ?? _nowProvider())
            .millisecondsSinceEpoch;
        if (type == 'transfer') {
          await _db.transactionDao.recordTransfer(
            amount: _int(p['amount'])!,
            sourceWalletId: _int(p['wallet_id'])!,
            destinationWalletId: _int(p['destination_wallet_id'])!,
            adminFee: _int(p['admin_fee']) ?? 0,
            transactionDate: dateMs,
            note: _nullableString(p['note']),
          );
          return 'Transfer berhasil dicatat.';
        }
        await _db.transactionDao.recordSingleTransaction(
          type: type,
          amount: _int(p['amount'])!,
          walletId: _int(p['wallet_id'])!,
          categoryId: _int(p['category_id'])!,
          transactionDate: dateMs,
          note: _nullableString(p['note']),
        );
        return type == 'income'
            ? 'Pemasukan berhasil dicatat.'
            : 'Pengeluaran berhasil dicatat.';
      case 'update':
        final txId = _int(p['transaction_id'])!;
        final type = _string(p['type'])!;
        final dateMs = (_parseIsoDate(p['date']) ?? _nowProvider())
            .millisecondsSinceEpoch;
        if (type == 'transfer') {
          await _db.transactionDao.updateTransfer(
            txId,
            amount: _int(p['amount'])!,
            sourceWalletId: _int(p['wallet_id'])!,
            destinationWalletId: _int(p['destination_wallet_id'])!,
            adminFee: _int(p['admin_fee']) ?? 0,
            transactionDate: dateMs,
            note: _nullableString(p['note']),
          );
          return 'Transfer berhasil diperbarui.';
        }
        await _db.transactionDao.updateSingleTransaction(
          txId,
          type: type,
          amount: _int(p['amount'])!,
          walletId: _int(p['wallet_id'])!,
          categoryId: _int(p['category_id'])!,
          transactionDate: dateMs,
          note: _nullableString(p['note']),
        );
        return 'Transaksi berhasil diperbarui.';
      default:
        throw StateError('Operasi transaksi tidak didukung: ${proposal.operation}');
    }
  }

  Future<String> _executeBudget(AiActionProposal proposal) async {
    final p = proposal.payload;
    final period = _parseMonthPeriod(p['period_month'])!;
    switch (proposal.operation) {
      case 'set':
        await _db.budgetReportDao.upsertBudget(
          categoryId: _int(p['category_id'])!,
          period: period,
          limitAmount: _int(p['limit_amount'])!,
        );
        return 'Budget bulan ${period.toKey()} berhasil disimpan.';
      case 'delete':
        await _db.budgetReportDao.deleteBudget(_int(p['budget_id'])!);
        return 'Budget berhasil dihapus.';
      case 'copy_previous_month':
        final count = await _db.budgetReportDao.copyBudgetsFromPreviousMonth(period);
        return '$count budget berhasil disalin ke ${period.toKey()}.';
      default:
        throw StateError('Operasi budget tidak didukung: ${proposal.operation}');
    }
  }

  Future<String> _executeWallet(AiActionProposal proposal) async {
    final p = proposal.payload;
    switch (proposal.operation) {
      case 'create':
        await _db.walletDao.createWallet(
          name: _string(p['name'])!,
          type: _string(p['type'])!,
          initialBalance: _int(p['initial_balance']) ?? 0,
          colorHex: _string(p['color_hex']) ?? _defaultWalletColorHex,
          iconName: _string(p['icon_name']) ?? _defaultWalletIconName,
          excludeFromOperationalBalance:
              p['exclude_from_operational_balance'] == true,
        );
        return 'Dompet berhasil ditambahkan.';
      case 'update':
        await _db.walletDao.updateWallet(
          _int(p['wallet_id'])!,
          name: _string(p['name'])!,
          type: _string(p['type'])!,
          initialBalance: _int(p['initial_balance']) ?? 0,
          colorHex: _string(p['color_hex']) ?? _defaultWalletColorHex,
          iconName: _string(p['icon_name']) ?? _defaultWalletIconName,
          excludeFromOperationalBalance:
              p['exclude_from_operational_balance'] is bool
                  ? p['exclude_from_operational_balance'] as bool
                  : null,
        );
        return 'Dompet berhasil diperbarui.';
      case 'archive':
        await _db.walletDao.archiveWallet(_int(p['wallet_id'])!);
        return 'Dompet berhasil diarsipkan.';
      case 'restore':
        await _db.walletDao.restoreWallet(_int(p['wallet_id'])!);
        return 'Dompet berhasil dipulihkan.';
      default:
        throw StateError('Operasi dompet tidak didukung: ${proposal.operation}');
    }
  }

  Future<String> _executeDebt(AiActionProposal proposal) async {
    final p = proposal.payload;
    switch (proposal.operation) {
      case 'create':
        final dueDate = _parseIsoDate(p['due_date']);
        final txDate = _parseIsoDate(p['date']);
        await _db.debtDao.createDebt(
          direction: _string(p['direction'])!,
          partyName: _string(p['party_name'])!,
          totalAmount: _int(p['total_amount'])!,
          installmentCount: _int(p['installment_count']),
          dueDate: dueDate?.millisecondsSinceEpoch,
          affectWalletNow: p['affect_wallet_now'] == true,
          walletId: _int(p['wallet_id']),
          transactionDate: txDate?.millisecondsSinceEpoch,
          paymentCountsAsExpense: p['payment_counts_as_expense'] is bool
              ? p['payment_counts_as_expense'] as bool
              : null,
          note: _nullableString(p['note']),
        );
        return 'Catatan utang/piutang berhasil disimpan.';
      case 'record_payment':
        final txDate = _parseIsoDate(p['date']);
        await _db.debtDao.recordDebtPayment(
          debtId: _int(p['debt_id'])!,
          amount: _int(p['amount'])!,
          walletId: _int(p['wallet_id'])!,
          categoryId: _int(p['category_id']),
          transactionDate: txDate?.millisecondsSinceEpoch,
          note: _nullableString(p['note']),
        );
        return 'Pembayaran utang/piutang berhasil dicatat.';
      case 'mark_closed':
        await _db.debtDao.markDebtClosed(_int(p['debt_id'])!);
        return 'Utang/piutang berhasil ditandai lunas.';
      case 'archive':
        await _db.debtDao.archiveDebt(_int(p['debt_id'])!);
        return 'Utang/piutang berhasil diarsipkan.';
      default:
        throw StateError('Operasi utang tidak didukung: ${proposal.operation}');
    }
  }

  Future<String> _executeRecurring(AiActionProposal proposal) async {
    final p = proposal.payload;
    switch (proposal.operation) {
      case 'create':
        final dayOfMonth = _int(p['day_of_month'])!;
        final now = _nowProvider();
        final initialLastTriggeredPeriod = dayOfMonth <= now.day
            ? MonthPeriod.fromDateTime(now).toKey()
            : null;
        await _db.recurringDao.createRule(
          title: _string(p['title'])!,
          type: _string(p['type'])!,
          amount: _int(p['amount'])!,
          walletId: _int(p['wallet_id'])!,
          categoryId: _int(p['category_id']),
          dayOfMonth: dayOfMonth,
          isActive: p['is_active'] is bool ? p['is_active'] as bool : true,
          autoPost: p['auto_post'] == true,
          lastTriggeredPeriod: initialLastTriggeredPeriod,
        );
        return 'Jadwal transaksi rutin berhasil ditambahkan.';
      case 'update':
        await _db.recurringDao.updateRule(
          _int(p['rule_id'])!,
          title: _string(p['title'])!,
          type: _string(p['type'])!,
          amount: _int(p['amount'])!,
          walletId: _int(p['wallet_id'])!,
          categoryId: _int(p['category_id']),
          dayOfMonth: _int(p['day_of_month'])!,
          isActive: p['is_active'] is bool ? p['is_active'] as bool : true,
          autoPost: p['auto_post'] == true,
        );
        return 'Jadwal transaksi rutin berhasil diperbarui.';
      case 'toggle_active':
        final isActive = p['is_active'] == true;
        await _db.recurringDao.setRuleActive(_int(p['rule_id'])!, isActive);
        return isActive
            ? 'Jadwal transaksi rutin diaktifkan.'
            : 'Jadwal transaksi rutin dinonaktifkan.';
      case 'delete':
        await _db.recurringDao.deleteRule(_int(p['rule_id'])!);
        return 'Jadwal transaksi rutin berhasil dihapus.';
      default:
        throw StateError('Operasi rutin tidak didukung: ${proposal.operation}');
    }
  }

  Future<String> _executeReport(AiActionProposal proposal) async {
    final p = proposal.payload;
    final period = _parseMonthPeriod(p['period_month'])!;
    final summaryText = _string(p['summary_text'])!;
    final insight = await _insightService.computeMonthlyInsight(
      period,
      now: _nowProvider(),
    );
    await _db.aiDao.upsertMonthlyInsight(
      periodMonth: period.toKey(),
      summaryText: summaryText,
      dataFingerprint: insight.dataFingerprint,
      providerLabel: providerLabel,
      generatedAt: _nowProvider().millisecondsSinceEpoch,
    );
    return 'Ringkasan analisis AI bulan ${period.toKey()} berhasil disimpan.';
  }

  // --- HELPERS ---

  Future<Wallet?> _findWallet(int id) {
    return (_db.select(_db.wallets)..where((w) => w.id.equals(id)))
        .getSingleOrNull();
  }

  Future<Category?> _findCategory(int id) {
    return (_db.select(_db.categories)..where((c) => c.id.equals(id)))
        .getSingleOrNull();
  }

  String? _string(Object? raw) => raw is String ? raw.trim() : null;

  String? _nullableString(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  int? _int(Object? raw) {
    if (raw is int) return raw;
    if (raw is num && raw == raw.roundToDouble()) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  MonthPeriod? _parseMonthPeriod(Object? raw) {
    if (raw is! String) return null;
    final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(raw.trim());
    if (match == null) return null;
    final year = int.tryParse(match.group(1)!);
    final month = int.tryParse(match.group(2)!);
    if (year == null || month == null || month < 1 || month > 12) return null;
    return MonthPeriod(year, month);
  }

  DateTime? _parseIsoDate(Object? raw) {
    if (raw is! String) return null;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(raw.trim());
    if (match == null) return null;
    final y = int.tryParse(match.group(1)!);
    final m = int.tryParse(match.group(2)!);
    final d = int.tryParse(match.group(3)!);
    if (y == null || m == null || d == null || m < 1 || m > 12 || d < 1 || d > 31) {
      return null;
    }
    return DateTime(y, m, d, 12);
  }

  String _formatIsoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
