import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/month_period.dart';
import '../database/app_database.dart';
import '../seed/default_seed_data.dart';

class BackupValidationException implements Exception {
  final String message;

  const BackupValidationException(this.message);

  @override
  String toString() => 'BackupValidationException: $message';
}

class JsonBackupService {
  static const int currentBackupFormatVersion = 5;
  static const Set<int> supportedBackupFormatVersions = {1, 2, 3, 4, 5};
  static const String lastBackupAtPrefsKey = 'last_backup_at_ms';

  static Future<DateTime?> loadLastBackupAt() async {
    try {
      final values = await SharedPreferencesAsync().getAll(
        allowList: {lastBackupAtPrefsKey},
      );
      final rawMs = values[lastBackupAtPrefsKey];
      if (rawMs is int && rawMs > 0) {
        return DateTime.fromMillisecondsSinceEpoch(rawMs);
      }
      return null;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<void> saveLastBackupAt(DateTime timestamp) async {
    await SharedPreferencesAsync().setInt(
      lastBackupAtPrefsKey,
      timestamp.millisecondsSinceEpoch,
    );
  }

  final AppDatabase _db;

  JsonBackupService(this._db);

  Future<String> exportToJsonString() async {
    return _db.transaction(() async {
      final walletsList = await (_db.select(_db.wallets)
            ..orderBy([(w) => OrderingTerm(expression: w.id)]))
          .get();
      final categoriesList = await (_db.select(_db.categories)
            ..orderBy([(c) => OrderingTerm(expression: c.id)]))
          .get();
      final budgetsList = await (_db.select(_db.budgets)
            ..orderBy([(b) => OrderingTerm(expression: b.id)]))
          .get();
      final debtsList = await (_db.select(_db.debts)
            ..orderBy([(d) => OrderingTerm(expression: d.id)]))
          .get();
      final transactionsList = await (_db.select(_db.transactions)
            ..orderBy([(t) => OrderingTerm(expression: t.id)]))
          .get();
      final recurringRulesList = await (_db.select(_db.recurringRules)
            ..orderBy([(r) => OrderingTerm(expression: r.id)]))
          .get();
      final pendingList = await (_db.select(_db.pendingTransactions)
            ..where((p) => p.status.equals('pending'))
            ..orderBy([(p) => OrderingTerm(expression: p.id)]))
          .get();
      final aiInsightsList = await (_db.select(_db.aiMonthlyInsights)
            ..orderBy([(i) => OrderingTerm(expression: i.id)]))
          .get();
      final aiSessionsList = await (_db.select(_db.aiChatSessions)
            ..orderBy([(s) => OrderingTerm(expression: s.id)]))
          .get();
      final aiMessagesList = await (_db.select(_db.aiChatMessages)
            ..orderBy([(m) => OrderingTerm(expression: m.id)]))
          .get();

      final payload = <String, dynamic>{
        'backup_format_version': currentBackupFormatVersion,
        'app_schema_version': _db.schemaVersion,
        'exported_at': DateTime.now().toUtc().toIso8601String(),
        'wallets': walletsList
            .map(
              (w) => {
                'id': w.id,
                'name': w.name,
                'type': w.type,
                'initial_balance': w.initialBalance,
                'color_hex': w.colorHex,
                'icon_name': w.iconName,
                'is_archived': w.isArchived,
                'exclude_from_operational_balance':
                    w.excludeFromOperationalBalance,
                'created_at': w.createdAt,
              },
            )
            .toList(),
        'categories': categoriesList
            .map(
              (c) => {
                'id': c.id,
                'name': c.name,
                'type': c.type,
                'color_hex': c.colorHex,
                'icon_name': c.iconName,
                'is_system': c.isSystem,
                'is_archived': c.isArchived,
              },
            )
            .toList(),
        'budgets': budgetsList
            .map(
              (b) => {
                'id': b.id,
                'category_id': b.categoryId,
                'period_month': b.periodMonth,
                'limit_amount': b.limitAmount,
                'created_at': b.createdAt,
                'updated_at': b.updatedAt,
              },
            )
            .toList(),
        'debts': debtsList
            .map(
              (d) => {
                'id': d.id,
                'direction': d.direction,
                'party_name': d.partyName,
                'total_amount': d.totalAmount,
                'installment_count': d.installmentCount,
                'due_date': d.dueDate,
                'payment_counts_as_expense': d.paymentCountsAsExpense,
                'note': d.note,
                'closed_at': d.closedAt,
                'is_archived': d.isArchived,
                'created_at': d.createdAt,
                'updated_at': d.updatedAt,
              },
            )
            .toList(),
        'transactions': transactionsList
            .map(
              (t) => {
                'id': t.id,
                'type': t.type,
                'amount': t.amount,
                'wallet_id': t.walletId,
                'destination_wallet_id': t.destinationWalletId,
                'category_id': t.categoryId,
                'parent_transfer_id': t.parentTransferId,
                'debt_id': t.debtId,
                'debt_entry_kind': t.debtEntryKind,
                'transaction_date': t.transactionDate,
                'note': t.note,
                'created_at': t.createdAt,
                'updated_at': t.updatedAt,
              },
            )
            .toList(),
        'recurring_rules': recurringRulesList
            .map(
              (r) => {
                'id': r.id,
                'title': r.title,
                'type': r.type,
                'amount': r.amount,
                'wallet_id': r.walletId,
                'target_wallet_id': r.targetWalletId,
                'category_id': r.categoryId,
                'day_of_month': r.dayOfMonth,
                'is_active': r.isActive,
                'auto_post': r.autoPost,
                'last_triggered_period': r.lastTriggeredPeriod,
                'created_at': r.createdAt,
                'updated_at': r.updatedAt,
              },
            )
            .toList(),
        'pending_transactions': pendingList
            .map(
              (p) => {
                'id': p.id,
                'source': p.source,
                'source_app_package': p.sourceAppPackage,
                'source_rule_id': p.sourceRuleId,
                'dedup_key': p.dedupKey,
                'raw_text': p.rawText,
                'type': p.type,
                'amount': p.amount,
                'suggested_wallet_id': p.suggestedWalletId,
                'suggested_category_id': p.suggestedCategoryId,
                'note': p.note,
                'occurred_at': p.occurredAt,
                'status': p.status,
                'created_at': p.createdAt,
              },
            )
            .toList(),
        'ai_monthly_insights': aiInsightsList
            .map(
              (i) => {
                'id': i.id,
                'period_month': i.periodMonth,
                'summary_text': i.summaryText,
                'data_fingerprint': i.dataFingerprint,
                'provider_label': i.providerLabel,
                'generated_at': i.generatedAt,
              },
            )
            .toList(),
        'ai_chat_sessions': aiSessionsList
            .map(
              (s) => {
                'id': s.id,
                'title': s.title,
                'created_at': s.createdAt,
                'updated_at': s.updatedAt,
              },
            )
            .toList(),
        'ai_chat_messages': aiMessagesList
            .map(
              (m) => {
                'id': m.id,
                'session_id': m.sessionId,
                'role': m.role,
                'content': m.content,
                'proposal_json': m.proposalJson,
                'proposal_status': m.proposalStatus,
                'execution_result': m.executionResult,
                'created_at': m.createdAt,
              },
            )
            .toList(),
      };

      return const JsonEncoder.withIndent('  ').convert(payload);
    });
  }

  Future<void> restoreFromJsonString(String rawJson) async {
    final decoded = _parseRootMap(rawJson);
    final version = _requireInt(decoded['backup_format_version'], 'backup_format_version');
    if (!supportedBackupFormatVersions.contains(version)) {
      throw BackupValidationException(
        'Versi format backup ($version) tidak didukung',
      );
    }
    final appSchemaVersion = _requirePositiveInt(
      decoded['app_schema_version'],
      'app_schema_version',
    );
    if (appSchemaVersion > _db.schemaVersion) {
      throw BackupValidationException(
        'Versi schema backup ($appSchemaVersion) lebih baru dari aplikasi (${_db.schemaVersion})',
      );
    }

    final rawWallets = _requireList(decoded['wallets'], 'wallets');
    final rawCategories = _requireList(decoded['categories'], 'categories');
    final rawBudgets = _requireList(decoded['budgets'], 'budgets');
    final List<dynamic> rawDebts;
    if (version == 1) {
      final rawField = decoded['debts'];
      if (rawField != null) {
        final list = _requireList(rawField, 'debts');
        if (list.isNotEmpty) {
          throw const BackupValidationException(
            'Backup versi 1 tidak mendukung data debts',
          );
        }
      }
      rawDebts = const [];
    } else {
      rawDebts = _requireList(decoded['debts'], 'debts');
    }
    final rawTransactions = _requireList(decoded['transactions'], 'transactions');
    final rawRecurringRules = decoded['recurring_rules'] == null
        ? const <dynamic>[]
        : _requireList(decoded['recurring_rules'], 'recurring_rules');
    final rawPendingTransactions = decoded['pending_transactions'] == null
        ? const <dynamic>[]
        : _requireList(decoded['pending_transactions'], 'pending_transactions');
    final rawAiMonthlyInsights = decoded['ai_monthly_insights'] == null
        ? const <dynamic>[]
        : _requireList(decoded['ai_monthly_insights'], 'ai_monthly_insights');
    final rawAiChatSessions = decoded['ai_chat_sessions'] == null
        ? const <dynamic>[]
        : _requireList(decoded['ai_chat_sessions'], 'ai_chat_sessions');
    final rawAiChatMessages = decoded['ai_chat_messages'] == null
        ? const <dynamic>[]
        : _requireList(decoded['ai_chat_messages'], 'ai_chat_messages');

    final parsedWallets = _parseWallets(rawWallets);
    final walletIds = parsedWallets.map((w) => w.id).toSet();

    final parsedCategories = _parseCategories(rawCategories);
    final categoriesById = {for (final c in parsedCategories) c.id: c};
    final hasSystemAdminFee = parsedCategories.any(
      (c) => c.name == 'Biaya Admin' && c.type == 'expense' && c.isSystem && !c.isArchived,
    );
    final hasInstallmentDebtCategory = parsedCategories.any(
      (c) => c.name == 'Cicilan & Utang' && c.type == 'expense',
    );

    final parsedBudgets = _parseBudgets(rawBudgets, categoriesById);
    final parsedDebts = _parseDebts(rawDebts);
    final debtsById = {for (final d in parsedDebts) d.id: d};
    final parsedTransactions = _parseTransactions(
      rawTransactions,
      walletIds: walletIds,
      categoriesById: categoriesById,
      debtsById: debtsById,
      backupFormatVersion: version,
    );
    final parsedRecurringRules = _parseRecurringRules(
      rawRecurringRules,
      walletIds: walletIds,
      categoriesById: categoriesById,
    );
    final recurringRuleIds = parsedRecurringRules.map((r) => r.id).toSet();
    final parsedPendingTransactions = _parsePendingTransactions(
      rawPendingTransactions,
      walletIds: walletIds,
      categoriesById: categoriesById,
      recurringRuleIds: recurringRuleIds,
    );
    final parsedAiMonthlyInsights = _parseAiMonthlyInsights(
      rawAiMonthlyInsights,
    );
    final parsedAiChatSessions = _parseAiChatSessions(rawAiChatSessions);
    final aiSessionIds = parsedAiChatSessions.map((s) => s.id).toSet();
    final parsedAiChatMessages = _parseAiChatMessages(
      rawAiChatMessages,
      sessionIds: aiSessionIds,
    );

    final parentTxs = parsedTransactions
        .where((t) => t.parentTransferId == null)
        .toList();
    final childTxs = parsedTransactions
        .where((t) => t.parentTransferId != null)
        .toList();

    await _db.transaction(() async {
      await _db.delete(_db.aiChatMessages).go();
      await _db.delete(_db.aiChatSessions).go();
      await _db.delete(_db.aiMonthlyInsights).go();
      await _db.delete(_db.pendingTransactions).go();
      await _db.delete(_db.recurringRules).go();
      await _db.delete(_db.transactions).go();
      await _db.delete(_db.budgets).go();
      await _db.delete(_db.debts).go();
      await _db.delete(_db.categories).go();
      await _db.delete(_db.wallets).go();

      await _db.batch((batch) {
        if (parsedWallets.isNotEmpty) {
          batch.insertAll(
            _db.wallets,
            parsedWallets
                .map(
                  (w) => WalletsCompanion.insert(
                    id: Value(w.id),
                    name: w.name,
                    type: w.type,
                    initialBalance: Value(w.initialBalance),
                    colorHex: w.colorHex,
                    iconName: w.iconName,
                    isArchived: Value(w.isArchived),
                    excludeFromOperationalBalance: Value(
                      w.excludeFromOperationalBalance,
                    ),
                    createdAt: w.createdAt,
                  ),
                )
                .toList(),
          );
        }
        if (parsedCategories.isNotEmpty) {
          batch.insertAll(
            _db.categories,
            parsedCategories
                .map(
                  (c) => CategoriesCompanion.insert(
                    id: Value(c.id),
                    name: c.name,
                    type: c.type,
                    colorHex: c.colorHex,
                    iconName: c.iconName,
                    isSystem: Value(c.isSystem),
                    isArchived: Value(c.isArchived),
                  ),
                )
                .toList(),
          );
        }
        if (!hasSystemAdminFee) {
          batch.insert(
            _db.categories,
            CategoriesCompanion.insert(
              name: 'Biaya Admin',
              type: 'expense',
              colorHex: '#925B00',
              iconName: 'receipt_long',
              isSystem: const Value(true),
            ),
          );
        }
        if (version == 1 && !hasInstallmentDebtCategory) {
          batch.insert(
            _db.categories,
            installmentDebtCategoryCompanion(),
          );
        }
        if (parsedDebts.isNotEmpty) {
          batch.insertAll(
            _db.debts,
            parsedDebts
                .map(
                  (d) => DebtsCompanion.insert(
                    id: Value(d.id),
                    direction: d.direction,
                    partyName: d.partyName,
                    totalAmount: d.totalAmount,
                    installmentCount: Value(d.installmentCount),
                    dueDate: Value(d.dueDate),
                    paymentCountsAsExpense: Value(d.paymentCountsAsExpense),
                    note: Value(d.note),
                    closedAt: Value(d.closedAt),
                    isArchived: Value(d.isArchived),
                    createdAt: d.createdAt,
                    updatedAt: d.updatedAt,
                  ),
                )
                .toList(),
          );
        }
        if (parsedBudgets.isNotEmpty) {
          batch.insertAll(
            _db.budgets,
            parsedBudgets
                .map(
                  (b) => BudgetsCompanion.insert(
                    id: Value(b.id),
                    categoryId: b.categoryId,
                    periodMonth: b.periodMonth,
                    limitAmount: b.limitAmount,
                    createdAt: b.createdAt,
                    updatedAt: b.updatedAt,
                  ),
                )
                .toList(),
          );
        }
        if (parentTxs.isNotEmpty) {
          batch.insertAll(
            _db.transactions,
            parentTxs.map(_txToCompanion).toList(),
          );
        }
        if (childTxs.isNotEmpty) {
          batch.insertAll(
            _db.transactions,
            childTxs.map(_txToCompanion).toList(),
          );
        }
        if (parsedRecurringRules.isNotEmpty) {
          batch.insertAll(
            _db.recurringRules,
            parsedRecurringRules
                .map(
                  (r) => RecurringRulesCompanion.insert(
                    id: Value(r.id),
                    title: r.title,
                    type: r.type,
                    amount: r.amount,
                    walletId: r.walletId,
                    targetWalletId: Value(r.targetWalletId),
                    categoryId: Value(r.categoryId),
                    dayOfMonth: r.dayOfMonth,
                    isActive: Value(r.isActive),
                    autoPost: Value(r.autoPost),
                    lastTriggeredPeriod: Value(r.lastTriggeredPeriod),
                    createdAt: r.createdAt,
                    updatedAt: r.updatedAt,
                  ),
                )
                .toList(),
          );
        }
        if (parsedPendingTransactions.isNotEmpty) {
          batch.insertAll(
            _db.pendingTransactions,
            parsedPendingTransactions
                .map(
                  (p) => PendingTransactionsCompanion.insert(
                    id: Value(p.id),
                    source: p.source,
                    sourceAppPackage: Value(p.sourceAppPackage),
                    sourceRuleId: Value(p.sourceRuleId),
                    dedupKey: p.dedupKey,
                    rawText: Value(p.rawText),
                    type: p.type,
                    amount: p.amount,
                    suggestedWalletId: Value(p.suggestedWalletId),
                    suggestedCategoryId: Value(p.suggestedCategoryId),
                    note: Value(p.note),
                    occurredAt: p.occurredAt,
                    status: Value(p.status),
                    createdAt: p.createdAt,
                  ),
                )
                .toList(),
          );
        }
        if (parsedAiMonthlyInsights.isNotEmpty) {
          batch.insertAll(
            _db.aiMonthlyInsights,
            parsedAiMonthlyInsights
                .map(
                  (i) => AiMonthlyInsightsCompanion.insert(
                    id: Value(i.id),
                    periodMonth: i.periodMonth,
                    summaryText: i.summaryText,
                    dataFingerprint: i.dataFingerprint,
                    providerLabel: i.providerLabel,
                    generatedAt: i.generatedAt,
                  ),
                )
                .toList(),
          );
        }
        if (parsedAiChatSessions.isNotEmpty) {
          batch.insertAll(
            _db.aiChatSessions,
            parsedAiChatSessions
                .map(
                  (s) => AiChatSessionsCompanion.insert(
                    id: Value(s.id),
                    title: s.title,
                    createdAt: s.createdAt,
                    updatedAt: s.updatedAt,
                  ),
                )
                .toList(),
          );
        }
        if (parsedAiChatMessages.isNotEmpty) {
          batch.insertAll(
            _db.aiChatMessages,
            parsedAiChatMessages
                .map(
                  (m) => AiChatMessagesCompanion.insert(
                    id: Value(m.id),
                    sessionId: m.sessionId,
                    role: m.role,
                    content: m.content,
                    proposalJson: Value(m.proposalJson),
                    proposalStatus: Value(m.proposalStatus),
                    executionResult: Value(m.executionResult),
                    createdAt: m.createdAt,
                  ),
                )
                .toList(),
          );
        }
      });
    });
  }

  Future<Uri?> exportWithFilePicker() async {
    final json = await exportToJsonString();
    final now = DateTime.now();
    final timestamp =
        '${now.year.toString().padLeft(4, '0')}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}';
    final bytes = Uint8List.fromList(utf8.encode(json));
    final savedLocation = await FilePicker.saveFile(
      dialogTitle: 'Simpan Backup Artha',
      fileName: 'artha_backup_$timestamp.json',
      type: FileType.custom,
      allowedExtensions: const ['json'],
      bytes: bytes,
    );
    if (savedLocation == null || savedLocation.isEmpty) {
      return null;
    }
    await saveLastBackupAt(now);
    return Uri.tryParse(savedLocation) ?? Uri.file(savedLocation);
  }

  Future<bool> importWithFilePicker() async {
    final result = await FilePicker.pickFiles(
      dialogTitle: 'Pulihkan Backup Artha',
      type: FileType.custom,
      allowedExtensions: const ['json'],
      allowMultiple: false,
      withData: true,
    );
    if (result == null || result.files.isEmpty) {
      return false;
    }

    final file = result.files.first;
    final Uint8List bytes;
    if (file.bytes != null) {
      bytes = file.bytes!;
    } else if (file.path != null && file.path!.isNotEmpty) {
      bytes = await file.xFile.readAsBytes();
    } else {
      throw const BackupValidationException(
        'File backup tidak dapat dibaca oleh sistem',
      );
    }

    final rawJson = utf8.decode(bytes);
    await restoreFromJsonString(rawJson);
    return true;
  }

  TransactionsCompanion _txToCompanion(Transaction t) {
    return TransactionsCompanion.insert(
      id: Value(t.id),
      type: t.type,
      amount: t.amount,
      walletId: t.walletId,
      destinationWalletId: Value(t.destinationWalletId),
      categoryId: Value(t.categoryId),
      parentTransferId: Value(t.parentTransferId),
      debtId: Value(t.debtId),
      debtEntryKind: Value(t.debtEntryKind),
      transactionDate: t.transactionDate,
      note: Value(t.note),
      createdAt: t.createdAt,
      updatedAt: t.updatedAt,
    );
  }

  Map<String, dynamic> _parseRootMap(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) {
        throw const BackupValidationException('Format JSON backup harus berupa objek');
      }
      return decoded;
    } on FormatException catch (e) {
      throw BackupValidationException('File JSON korup: ${e.message}');
    }
  }

  List<Wallet> _parseWallets(List<dynamic> rawList) {
    const allowedWalletTypes = {'cash', 'bank', 'ewallet', 'other'};
    final ids = <int>{};
    final result = <Wallet>[];

    for (final item in rawList) {
      final map = _requireMap(item, 'wallet');
      final id = _requirePositiveInt(map['id'], 'wallet.id');
      if (!ids.add(id)) {
        throw BackupValidationException('ID dompet duplikat: $id');
      }
      final name = _requireNonEmptyString(map['name'], 'wallet.name').trim();
      if (name.length > 60) {
        throw const BackupValidationException(
          'Nama dompet pada backup melebihi 60 karakter',
        );
      }
      final type = _requireNonEmptyString(map['type'], 'wallet.type');
      if (!allowedWalletTypes.contains(type)) {
        throw BackupValidationException('Tipe dompet tidak valid: $type');
      }
      final excludeFromOperationalBalance =
          map.containsKey('exclude_from_operational_balance')
          ? _requireBool(
              map['exclude_from_operational_balance'],
              'wallet.exclude_from_operational_balance',
            )
          : false;
      result.add(
        Wallet(
          id: id,
          name: name,
          type: type,
          initialBalance: _requireInt(map['initial_balance'], 'wallet.initial_balance'),
          colorHex: _requireNonEmptyString(map['color_hex'], 'wallet.color_hex'),
          iconName: _requireNonEmptyString(map['icon_name'], 'wallet.icon_name'),
          isArchived: _requireBool(map['is_archived'], 'wallet.is_archived'),
          excludeFromOperationalBalance: excludeFromOperationalBalance,
          createdAt: _requireInt(map['created_at'], 'wallet.created_at'),
        ),
      );
    }
    return result;
  }

  List<Category> _parseCategories(List<dynamic> rawList) {
    const allowedCatTypes = {'income', 'expense'};
    final ids = <int>{};
    final nameTypeKeys = <String>{};
    final result = <Category>[];

    for (final item in rawList) {
      final map = _requireMap(item, 'category');
      final id = _requirePositiveInt(map['id'], 'category.id');
      if (!ids.add(id)) {
        throw BackupValidationException('ID kategori duplikat: $id');
      }
      final name = _requireNonEmptyString(map['name'], 'category.name').trim();
      if (name.length > 60) {
        throw const BackupValidationException(
          'Nama kategori pada backup melebihi 60 karakter',
        );
      }
      final type = _requireNonEmptyString(map['type'], 'category.type');
      if (!allowedCatTypes.contains(type)) {
        throw BackupValidationException('Tipe kategori tidak valid: $type');
      }
      if (!nameTypeKeys.add('$type:$name')) {
        throw BackupValidationException('Kategori duplikat: $name ($type)');
      }
      final isSystem = _requireBool(map['is_system'], 'category.is_system');
      final isArchived = _requireBool(map['is_archived'], 'category.is_archived');
      if (name == 'Biaya Admin' &&
          type == 'expense' &&
          (!isSystem || isArchived)) {
        throw const BackupValidationException(
          'Kategori sistem Biaya Admin harus bertipe sistem dan tidak boleh diarsipkan',
        );
      }
      result.add(
        Category(
          id: id,
          name: name,
          type: type,
          colorHex: _requireNonEmptyString(map['color_hex'], 'category.color_hex'),
          iconName: _requireNonEmptyString(map['icon_name'], 'category.icon_name'),
          isSystem: isSystem,
          isArchived: isArchived,
        ),
      );
    }
    return result;
  }

  List<Budget> _parseBudgets(
    List<dynamic> rawList,
    Map<int, Category> categoriesById,
  ) {
    final ids = <int>{};
    final catPeriodKeys = <String>{};
    final result = <Budget>[];

    for (final item in rawList) {
      final map = _requireMap(item, 'budget');
      final id = _requirePositiveInt(map['id'], 'budget.id');
      if (!ids.add(id)) {
        throw BackupValidationException('ID budget duplikat: $id');
      }
      final categoryId = _requirePositiveInt(map['category_id'], 'budget.category_id');
      final category = categoriesById[categoryId];
      if (category == null) {
        throw BackupValidationException(
          'Budget #$id merujuk kategori yatim ($categoryId)',
        );
      }
      if (category.type != 'expense') {
        throw BackupValidationException(
          'Budget #$id hanya boleh untuk kategori expense',
        );
      }
      final periodMonth = _requireNonEmptyString(
        map['period_month'],
        'budget.period_month',
      );
      try {
        MonthPeriod.fromKey(periodMonth);
      } on FormatException catch (_) {
        throw BackupValidationException(
          'Format period_month tidak valid pada budget #$id: $periodMonth',
        );
      }
      if (!catPeriodKeys.add('$categoryId:$periodMonth')) {
        throw BackupValidationException(
          'Budget duplikat untuk kategori $categoryId bulan $periodMonth',
        );
      }

      result.add(
        Budget(
          id: id,
          categoryId: categoryId,
          periodMonth: periodMonth,
          limitAmount: _requirePositiveInt(map['limit_amount'], 'budget.limit_amount'),
          createdAt: _requireInt(map['created_at'], 'budget.created_at'),
          updatedAt: _requireInt(map['updated_at'], 'budget.updated_at'),
        ),
      );
    }
    return result;
  }

  List<Debt> _parseDebts(List<dynamic> rawList) {
    const allowedDirections = {'payable', 'receivable'};
    final ids = <int>{};
    final result = <Debt>[];

    for (final item in rawList) {
      final map = _requireMap(item, 'debt');
      final id = _requirePositiveInt(map['id'], 'debt.id');
      if (!ids.add(id)) {
        throw BackupValidationException('ID utang/piutang duplikat: $id');
      }
      final direction = _requireNonEmptyString(
        map['direction'],
        'debt.direction',
      );
      if (!allowedDirections.contains(direction)) {
        throw BackupValidationException('Arah utang tidak valid: $direction');
      }
      final partyName = _requireNonEmptyString(
        map['party_name'],
        'debt.party_name',
      ).trim();
      final totalAmount = _requirePositiveInt(
        map['total_amount'],
        'debt.total_amount',
      );
      final installmentCount = _optionalInt(
        map['installment_count'],
        'debt.installment_count',
      );
      if (installmentCount != null && installmentCount < 1) {
        throw BackupValidationException(
          'Jumlah cicilan debt #$id harus >= 1',
        );
      }
      final paymentCountsAsExpense = _requireBool(
        map['payment_counts_as_expense'],
        'debt.payment_counts_as_expense',
      );
      if (direction == 'receivable' && paymentCountsAsExpense) {
        throw BackupValidationException(
          'Piutang #$id tidak boleh memiliki payment_counts_as_expense = true',
        );
      }
      final note = _optionalString(map['note'], 'debt.note');

      result.add(
        Debt(
          id: id,
          direction: direction,
          partyName: partyName,
          totalAmount: totalAmount,
          installmentCount: installmentCount,
          dueDate: _optionalInt(map['due_date'], 'debt.due_date'),
          paymentCountsAsExpense: paymentCountsAsExpense,
          note: note,
          closedAt: _optionalInt(map['closed_at'], 'debt.closed_at'),
          isArchived: _requireBool(map['is_archived'], 'debt.is_archived'),
          createdAt: _requireInt(map['created_at'], 'debt.created_at'),
          updatedAt: _requireInt(map['updated_at'], 'debt.updated_at'),
        ),
      );
    }
    return result;
  }

  List<Transaction> _parseTransactions(
    List<dynamic> rawList, {
    required Set<int> walletIds,
    required Map<int, Category> categoriesById,
    required Map<int, Debt> debtsById,
    required int backupFormatVersion,
  }) {
    final allowedTxTypes = backupFormatVersion == 1
        ? const {'income', 'expense', 'transfer'}
        : const {'income', 'expense', 'transfer', 'debt_in', 'debt_out'};
    const allowedDebtKinds = {'disbursement', 'payment'};
    final byId = <int, Transaction>{};
    final result = <Transaction>[];

    for (final item in rawList) {
      final map = _requireMap(item, 'transaction');
      final id = _requirePositiveInt(map['id'], 'transaction.id');
      if (byId.containsKey(id)) {
        throw BackupValidationException('ID transaksi duplikat: $id');
      }
      final type = _requireNonEmptyString(map['type'], 'transaction.type');
      if (!allowedTxTypes.contains(type)) {
        throw BackupValidationException('Tipe transaksi tidak valid: $type');
      }
      final amount = _requirePositiveInt(map['amount'], 'transaction.amount');
      final walletId = _requirePositiveInt(map['wallet_id'], 'transaction.wallet_id');
      if (!walletIds.contains(walletId)) {
        throw BackupValidationException(
          'Transaksi #$id merujuk dompet yatim ($walletId)',
        );
      }

      final destWalletId = _optionalInt(
        map['destination_wallet_id'],
        'transaction.destination_wallet_id',
      );
      final categoryId = _optionalInt(
        map['category_id'],
        'transaction.category_id',
      );
      final parentTransferId = _optionalInt(
        map['parent_transfer_id'],
        'transaction.parent_transfer_id',
      );
      final debtId = _optionalInt(map['debt_id'], 'transaction.debt_id');
      final debtEntryKind = _optionalString(
        map['debt_entry_kind'],
        'transaction.debt_entry_kind',
      );

      if (backupFormatVersion == 1 &&
          (debtId != null || debtEntryKind != null)) {
        throw BackupValidationException(
          'Backup versi 1 tidak mendukung field debt pada transaksi #$id',
        );
      }
      if (debtEntryKind != null && !allowedDebtKinds.contains(debtEntryKind)) {
        throw BackupValidationException(
          'debt_entry_kind tidak valid pada transaksi #$id: $debtEntryKind',
        );
      }
      if (debtId != null && !debtsById.containsKey(debtId)) {
        throw BackupValidationException(
          'Transaksi #$id merujuk debt_id yatim ($debtId)',
        );
      }

      if (type == 'transfer') {
        if (destWalletId == null || !walletIds.contains(destWalletId)) {
          throw BackupValidationException(
            'Transfer #$id memiliki destination_wallet_id tidak valid',
          );
        }
        if (destWalletId == walletId) {
          throw BackupValidationException(
            'Transfer #$id memiliki dompet asal dan tujuan yang sama',
          );
        }
        if (categoryId != null ||
            parentTransferId != null ||
            debtId != null ||
            debtEntryKind != null) {
          throw BackupValidationException(
            'Transfer #$id tidak boleh memiliki category_id, parent_transfer_id, atau relasi debt',
          );
        }
      } else if (type == 'debt_in' || type == 'debt_out') {
        if (destWalletId != null ||
            categoryId != null ||
            parentTransferId != null) {
          throw BackupValidationException(
            'Transaksi utang #$id ($type) tidak boleh memiliki destination_wallet_id, category_id, atau parent_transfer_id',
          );
        }
        if (debtId == null || debtEntryKind == null) {
          throw BackupValidationException(
            'Transaksi utang #$id ($type) wajib memiliki debt_id dan debt_entry_kind',
          );
        }
        final debt = debtsById[debtId]!;
        if (debtEntryKind == 'disbursement') {
          if (debt.paymentCountsAsExpense) {
            throw BackupValidationException(
              'Transaksi pencairan #$id tidak valid untuk debt #$debtId yang mencatat pembayaran sebagai beban',
            );
          }
          final expectedType = debt.direction == 'payable' ? 'debt_in' : 'debt_out';
          if (type != expectedType) {
            throw BackupValidationException(
              'Tipe transaksi pencairan #$id ($type) tidak sesuai arah debt #$debtId (${debt.direction})',
            );
          }
        } else {
          if (debt.paymentCountsAsExpense) {
            throw BackupValidationException(
              'Pembayaran debt #$debtId dengan payment_counts_as_expense harus bertipe expense, bukan $type (transaksi #$id)',
            );
          }
          final expectedType = debt.direction == 'payable' ? 'debt_out' : 'debt_in';
          if (type != expectedType) {
            throw BackupValidationException(
              'Tipe transaksi pembayaran #$id ($type) tidak sesuai arah debt #$debtId (${debt.direction})',
            );
          }
        }
      } else {
        if (destWalletId != null) {
          throw BackupValidationException(
            'Transaksi #$id ($type) tidak boleh memiliki destination_wallet_id',
          );
        }
        if (categoryId == null || !categoriesById.containsKey(categoryId)) {
          throw BackupValidationException(
            'Transaksi #$id merujuk kategori yatim ($categoryId)',
          );
        }
        if (categoriesById[categoryId]!.type != type) {
          throw BackupValidationException(
            'Transaksi #$id bertipe $type tidak cocok dengan kategori ${categoriesById[categoryId]!.type}',
          );
        }
        if (parentTransferId != null &&
            (type != 'expense' || debtId != null || debtEntryKind != null)) {
          throw BackupValidationException(
            'Transaksi anak #$id harus bertipe expense tanpa relasi debt',
          );
        }
        if (type == 'income' && (debtId != null || debtEntryKind != null)) {
          throw BackupValidationException(
            'Transaksi income #$id tidak boleh memiliki relasi debt',
          );
        }
        if (type == 'expense') {
          final isNormalExpense = debtId == null && debtEntryKind == null;
          final isDebtPaymentExpense =
              debtId != null && debtEntryKind == 'payment';
          if (!isNormalExpense && !isDebtPaymentExpense) {
            throw BackupValidationException(
              'Kombinasi debt_id dan debt_entry_kind tidak valid pada transaksi expense #$id',
            );
          }
          if (isDebtPaymentExpense) {
            final debt = debtsById[debtId]!;
            if (debt.direction != 'payable' || !debt.paymentCountsAsExpense) {
              throw BackupValidationException(
                'Transaksi expense #$id tidak valid sebagai pembayaran debt #$debtId (${debt.direction}, payment_counts_as_expense=${debt.paymentCountsAsExpense})',
              );
            }
          }
        }
      }

      final note = _optionalString(map['note'], 'transaction.note');

      final tx = Transaction(
        id: id,
        type: type,
        amount: amount,
        walletId: walletId,
        destinationWalletId: destWalletId,
        categoryId: categoryId,
        parentTransferId: parentTransferId,
        debtId: debtId,
        debtEntryKind: debtEntryKind,
        transactionDate: _requireInt(
          map['transaction_date'],
          'transaction.transaction_date',
        ),
        note: note,
        createdAt: _requireInt(map['created_at'], 'transaction.created_at'),
        updatedAt: _requireInt(map['updated_at'], 'transaction.updated_at'),
      );
      byId[id] = tx;
      result.add(tx);
    }

    for (final tx in result) {
      final parentId = tx.parentTransferId;
      if (parentId != null) {
        final parent = byId[parentId];
        if (parent == null || parent.id == tx.id || parent.type != 'transfer') {
          throw BackupValidationException(
            'Transaksi #${tx.id} merujuk parent_transfer_id yatim atau bukan transfer ($parentId)',
          );
        }
      }
    }

    return result;
  }

  List<RecurringRule> _parseRecurringRules(
    List<dynamic> rawList, {
    required Set<int> walletIds,
    required Map<int, Category> categoriesById,
  }) {
    const allowedTypes = {'income', 'expense'};
    final ids = <int>{};
    final result = <RecurringRule>[];

    for (final item in rawList) {
      final map = _requireMap(item, 'recurring_rule');
      final id = _requirePositiveInt(map['id'], 'recurring_rule.id');
      if (!ids.add(id)) {
        throw BackupValidationException('ID transaksi rutin duplikat: $id');
      }
      final title = _requireNonEmptyString(
        map['title'],
        'recurring_rule.title',
      ).trim();
      final type = _requireNonEmptyString(map['type'], 'recurring_rule.type');
      if (!allowedTypes.contains(type)) {
        throw BackupValidationException(
          'Tipe transaksi rutin tidak valid: $type',
        );
      }
      final amount = _requirePositiveInt(
        map['amount'],
        'recurring_rule.amount',
      );
      final walletId = _requirePositiveInt(
        map['wallet_id'],
        'recurring_rule.wallet_id',
      );
      if (!walletIds.contains(walletId)) {
        throw BackupValidationException(
          'Aturan rutin #$id merujuk dompet yatim ($walletId)',
        );
      }
      final targetWalletId = _optionalInt(
        map['target_wallet_id'],
        'recurring_rule.target_wallet_id',
      );
      if (targetWalletId != null && !walletIds.contains(targetWalletId)) {
        throw BackupValidationException(
          'Aturan rutin #$id merujuk dompet tujuan yatim ($targetWalletId)',
        );
      }
      final categoryId = _optionalInt(
        map['category_id'],
        'recurring_rule.category_id',
      );
      if (categoryId != null) {
        final category = categoriesById[categoryId];
        if (category == null) {
          throw BackupValidationException(
            'Aturan rutin #$id merujuk kategori yatim ($categoryId)',
          );
        }
        if (category.type != type) {
          throw BackupValidationException(
            'Aturan rutin #$id bertipe $type tidak cocok dengan kategori ${category.type}',
          );
        }
      }
      final dayOfMonth = _requirePositiveInt(
        map['day_of_month'],
        'recurring_rule.day_of_month',
      );
      if (dayOfMonth > 31) {
        throw BackupValidationException(
          'day_of_month aturan rutin #$id harus antara 1..31',
        );
      }
      final lastPeriod = _optionalString(
        map['last_triggered_period'],
        'recurring_rule.last_triggered_period',
      );
      if (lastPeriod != null) {
        try {
          MonthPeriod.fromKey(lastPeriod);
        } on FormatException {
          throw BackupValidationException(
            'Format last_triggered_period tidak valid pada aturan rutin #$id: $lastPeriod',
          );
        }
      }
      result.add(
        RecurringRule(
          id: id,
          title: title,
          type: type,
          amount: amount,
          walletId: walletId,
          targetWalletId: targetWalletId,
          categoryId: categoryId,
          dayOfMonth: dayOfMonth,
          isActive: _requireBool(map['is_active'], 'recurring_rule.is_active'),
          autoPost: _requireBool(map['auto_post'], 'recurring_rule.auto_post'),
          lastTriggeredPeriod: lastPeriod,
          createdAt: _requireInt(
            map['created_at'],
            'recurring_rule.created_at',
          ),
          updatedAt: _requireInt(
            map['updated_at'],
            'recurring_rule.updated_at',
          ),
        ),
      );
    }
    return result;
  }

  List<PendingTransaction> _parsePendingTransactions(
    List<dynamic> rawList, {
    required Set<int> walletIds,
    required Map<int, Category> categoriesById,
    required Set<int> recurringRuleIds,
  }) {
    const allowedSources = {'recurring', 'notification'};
    const allowedTypes = {'income', 'expense', 'transfer'};
    const allowedStatuses = {'pending', 'approved', 'dismissed'};
    final ids = <int>{};
    final dedupKeys = <String>{};
    final result = <PendingTransaction>[];

    for (final item in rawList) {
      final map = _requireMap(item, 'pending_transaction');
      final id = _requirePositiveInt(map['id'], 'pending_transaction.id');
      if (!ids.add(id)) {
        throw BackupValidationException('ID pending transaksi duplikat: $id');
      }
      final source = _requireNonEmptyString(
        map['source'],
        'pending_transaction.source',
      );
      if (!allowedSources.contains(source)) {
        throw BackupValidationException(
          'Sumber pending transaksi tidak valid: $source',
        );
      }
      final sourceRuleId = _optionalInt(
        map['source_rule_id'],
        'pending_transaction.source_rule_id',
      );
      if (sourceRuleId != null && !recurringRuleIds.contains(sourceRuleId)) {
        throw BackupValidationException(
          'Pending transaksi #$id merujuk aturan rutin yatim ($sourceRuleId)',
        );
      }
      final dedupKey = _requireNonEmptyString(
        map['dedup_key'],
        'pending_transaction.dedup_key',
      );
      if (!dedupKeys.add(dedupKey)) {
        throw BackupValidationException(
          'dedup_key pending transaksi duplikat: $dedupKey',
        );
      }
      final type = _requireNonEmptyString(
        map['type'],
        'pending_transaction.type',
      );
      if (!allowedTypes.contains(type)) {
        throw BackupValidationException(
          'Tipe pending transaksi tidak valid: $type',
        );
      }
      final amount = _requirePositiveInt(
        map['amount'],
        'pending_transaction.amount',
      );
      final suggestedWalletId = _optionalInt(
        map['suggested_wallet_id'],
        'pending_transaction.suggested_wallet_id',
      );
      if (suggestedWalletId != null && !walletIds.contains(suggestedWalletId)) {
        throw BackupValidationException(
          'Pending transaksi #$id merujuk dompet yatim ($suggestedWalletId)',
        );
      }
      final suggestedCategoryId = _optionalInt(
        map['suggested_category_id'],
        'pending_transaction.suggested_category_id',
      );
      if (suggestedCategoryId != null &&
          !categoriesById.containsKey(suggestedCategoryId)) {
        throw BackupValidationException(
          'Pending transaksi #$id merujuk kategori yatim ($suggestedCategoryId)',
        );
      }
      final status = map['status'] == null
          ? 'pending'
          : _requireNonEmptyString(map['status'], 'pending_transaction.status');
      if (!allowedStatuses.contains(status)) {
        throw BackupValidationException(
          'Status pending transaksi tidak valid: $status',
        );
      }

      result.add(
        PendingTransaction(
          id: id,
          source: source,
          sourceAppPackage: _optionalString(
            map['source_app_package'],
            'pending_transaction.source_app_package',
          ),
          sourceRuleId: sourceRuleId,
          dedupKey: dedupKey,
          rawText: _optionalString(
            map['raw_text'],
            'pending_transaction.raw_text',
          ),
          type: type,
          amount: amount,
          suggestedWalletId: suggestedWalletId,
          suggestedCategoryId: suggestedCategoryId,
          note: _optionalString(map['note'], 'pending_transaction.note') ?? '',
          occurredAt: _requireInt(
            map['occurred_at'],
            'pending_transaction.occurred_at',
          ),
          status: status,
          createdAt: _requireInt(
            map['created_at'],
            'pending_transaction.created_at',
          ),
        ),
      );
    }
    return result;
  }

  List<AiMonthlyInsight> _parseAiMonthlyInsights(List<dynamic> rawList) {
    final ids = <int>{};
    final periods = <String>{};
    final result = <AiMonthlyInsight>[];

    for (final item in rawList) {
      final map = _requireMap(item, 'ai_monthly_insight');
      final id = _requirePositiveInt(map['id'], 'ai_monthly_insight.id');
      if (!ids.add(id)) {
        throw BackupValidationException('ID insight bulanan duplikat: $id');
      }
      final periodMonth = _requireNonEmptyString(
        map['period_month'],
        'ai_monthly_insight.period_month',
      );
      try {
        MonthPeriod.fromKey(periodMonth);
      } on FormatException {
        throw BackupValidationException(
          'Format period_month tidak valid pada insight #$id: $periodMonth',
        );
      }
      if (!periods.add(periodMonth)) {
        throw BackupValidationException(
          'Insight bulanan duplikat untuk periode $periodMonth',
        );
      }
      result.add(
        AiMonthlyInsight(
          id: id,
          periodMonth: periodMonth,
          summaryText: _requireNonEmptyString(
            map['summary_text'],
            'ai_monthly_insight.summary_text',
          ),
          dataFingerprint: _requireNonEmptyString(
            map['data_fingerprint'],
            'ai_monthly_insight.data_fingerprint',
          ),
          providerLabel: _requireNonEmptyString(
            map['provider_label'],
            'ai_monthly_insight.provider_label',
          ),
          generatedAt: _requireInt(
            map['generated_at'],
            'ai_monthly_insight.generated_at',
          ),
        ),
      );
    }
    return result;
  }

  List<AiChatSession> _parseAiChatSessions(List<dynamic> rawList) {
    final ids = <int>{};
    final result = <AiChatSession>[];

    for (final item in rawList) {
      final map = _requireMap(item, 'ai_chat_session');
      final id = _requirePositiveInt(map['id'], 'ai_chat_session.id');
      if (!ids.add(id)) {
        throw BackupValidationException('ID sesi chat AI duplikat: $id');
      }
      result.add(
        AiChatSession(
          id: id,
          title: _requireNonEmptyString(map['title'], 'ai_chat_session.title'),
          createdAt: _requireInt(
            map['created_at'],
            'ai_chat_session.created_at',
          ),
          updatedAt: _requireInt(
            map['updated_at'],
            'ai_chat_session.updated_at',
          ),
        ),
      );
    }
    return result;
  }

  List<AiChatMessage> _parseAiChatMessages(
    List<dynamic> rawList, {
    required Set<int> sessionIds,
  }) {
    const allowedRoles = {'user', 'assistant'};
    const allowedStatuses = {'pending', 'executed', 'cancelled', 'failed'};
    final ids = <int>{};
    final result = <AiChatMessage>[];

    for (final item in rawList) {
      final map = _requireMap(item, 'ai_chat_message');
      final id = _requirePositiveInt(map['id'], 'ai_chat_message.id');
      if (!ids.add(id)) {
        throw BackupValidationException('ID pesan chat AI duplikat: $id');
      }
      final sessionId = _requirePositiveInt(
        map['session_id'],
        'ai_chat_message.session_id',
      );
      if (!sessionIds.contains(sessionId)) {
        throw BackupValidationException(
          'Pesan chat AI #$id merujuk sesi yatim ($sessionId)',
        );
      }
      final role = _requireNonEmptyString(map['role'], 'ai_chat_message.role');
      if (!allowedRoles.contains(role)) {
        throw BackupValidationException('Role pesan chat AI tidak valid: $role');
      }
      final rawContent = map['content'];
      if (rawContent is! String) {
        throw const BackupValidationException(
          'Field "ai_chat_message.content" harus berupa teks',
        );
      }
      final proposalStatus = _optionalString(
        map['proposal_status'],
        'ai_chat_message.proposal_status',
      );
      if (proposalStatus != null && !allowedStatuses.contains(proposalStatus)) {
        throw BackupValidationException(
          'Status proposal AI tidak valid pada pesan #$id: $proposalStatus',
        );
      }
      result.add(
        AiChatMessage(
          id: id,
          sessionId: sessionId,
          role: role,
          content: rawContent,
          proposalJson: _optionalString(
            map['proposal_json'],
            'ai_chat_message.proposal_json',
          ),
          proposalStatus: proposalStatus,
          executionResult: _optionalString(
            map['execution_result'],
            'ai_chat_message.execution_result',
          ),
          createdAt: _requireInt(
            map['created_at'],
            'ai_chat_message.created_at',
          ),
        ),
      );
    }
    return result;
  }

  Map<String, dynamic> _requireMap(Object? value, String label) {
    if (value is Map<String, dynamic>) {
      return value;
    }
    throw BackupValidationException('Entri $label tidak valid');
  }

  List<dynamic> _requireList(Object? value, String field) {
    if (value is List<dynamic>) {
      return value;
    }
    throw BackupValidationException('Field "$field" harus berupa daftar');
  }

  int _requireInt(Object? value, String field) {
    if (value is int) {
      return value;
    }
    throw BackupValidationException('Field "$field" harus berupa angka bulat');
  }

  int _requirePositiveInt(Object? value, String field) {
    final parsed = _requireInt(value, field);
    if (parsed <= 0) {
      throw BackupValidationException('Field "$field" harus > 0');
    }
    return parsed;
  }

  int? _optionalInt(Object? value, String field) {
    if (value == null) {
      return null;
    }
    return _requireInt(value, field);
  }

  String? _optionalString(Object? value, String field) {
    if (value == null) {
      return null;
    }
    if (value is String) {
      return value;
    }
    throw BackupValidationException('Field "$field" harus String atau null');
  }

  String _requireNonEmptyString(Object? value, String field) {
    if (value is String && value.trim().isNotEmpty) {
      return value;
    }
    throw BackupValidationException('Field "$field" wajib berisi teks');
  }

  bool _requireBool(Object? value, String field) {
    if (value is bool) {
      return value;
    }
    throw BackupValidationException('Field "$field" harus berupa boolean');
  }
}
