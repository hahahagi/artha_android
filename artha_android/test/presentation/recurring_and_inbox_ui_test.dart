import 'package:artha_android/app.dart';
import 'package:artha_android/core/theme/app_theme.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/features/automation/pending_verify_sheet.dart';
import 'package:artha_android/features/automation/recurring_rule_form_sheet.dart';
import 'package:artha_android/features/automation/recurring_rules_screen.dart';
import 'package:artha_android/providers/database_providers.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

AppDatabase _openInMemoryTestDb() {
  return AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
}

void _configureCompactViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = 1.6;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
}

void main() {
  testWidgets(
    'Dashboard menyembunyikan banner verifikasi saat antrean kosong (360x800, 1.6x, Light)',
    (tester) async {
      _configureCompactViewport(tester);
      final db = _openInMemoryTestDb();
      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [appDatabaseProvider.overrideWithValue(db)],
            child: const ArthaApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('dashboard_pending_inbox_banner')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'Banner pending di Dashboard membuka PendingInboxScreen lalu Setujui & Catat mencatat transaksi + toast tanpa overflow',
    (tester) async {
      _configureCompactViewport(tester);
      final db = _openInMemoryTestDb();
      try {
        await tester.runAsync(() async {
          final wallets = await db.walletDao
              .watchActiveWalletsWithBalance()
              .first;
          final incomeCat =
              (await db.categoryDao.watchActiveCategories(type: 'income').first)
                  .first;
          final now = DateTime.now().millisecondsSinceEpoch;

          await db.pendingInboxDao.insertIfNotDuplicate(
            PendingTransactionsCompanion.insert(
              source: 'recurring',
              dedupKey: 'recurring:1:2026-12',
              type: 'income',
              amount: 200000,
              suggestedWalletId: Value(wallets.first.wallet.id),
              suggestedCategoryId: Value(incomeCat.id),
              note: const Value('Gaji Bulanan'),
              occurredAt: now,
              status: const Value('pending'),
              createdAt: now,
            ),
          );
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [appDatabaseProvider.overrideWithValue(db)],
            child: const ArthaApp(),
          ),
        );
        await tester.pumpAndSettle();

        final banner = find.byKey(const Key('dashboard_pending_inbox_banner'));
        expect(banner, findsOneWidget);
        expect(find.text('1 transaksi perlu verifikasi'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(banner);
        await tester.pumpAndSettle();

        expect(find.text('Antrean Verifikasi'), findsOneWidget);
        expect(find.text('Gaji Bulanan'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Tinjau'));
        await tester.pumpAndSettle();

        expect(find.text('Tinjau Transaksi'), findsOneWidget);
        expect(tester.takeException(), isNull);

        final approveBtn = find.byKey(const Key('pending_approve_button'));
        await tester.ensureVisible(approveBtn);
        await tester.tap(approveBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Transaksi berhasil dicatat.'), findsOneWidget);

        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        final (txs, pendingItems) = (await tester.runAsync(() async {
          final rows = await db.select(db.transactions).get();
          final pending = await db.pendingInboxDao.watchPendingItems().first;
          return (rows, pending);
        }))!;
        expect(txs.length, 1);
        expect(txs.first.type, 'income');
        expect(txs.first.amount, 200000);
        expect(pendingItems, isEmpty);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'PendingVerifySheet mode Transfer memunculkan dompet tujuan dan memindahkan saldo atomik (360x800, 1.6x, Dark)',
    (tester) async {
      _configureCompactViewport(tester);
      final db = _openInMemoryTestDb();
      try {
        final setup = (await tester.runAsync(() async {
          final wallets = await db.walletDao
              .watchActiveWalletsWithBalance()
              .first;
          final sourceWallet = wallets[0].wallet;
          final destWallet = wallets[1].wallet;
          final sourceBefore = wallets[0].currentBalance;
          final destBefore = wallets[1].currentBalance;
          final now = DateTime.now().millisecondsSinceEpoch;

          await db.pendingInboxDao.insertIfNotDuplicate(
            PendingTransactionsCompanion.insert(
              source: 'recurring',
              dedupKey: 'recurring:99:2026-12',
              type: 'expense',
              amount: 100000,
              suggestedWalletId: Value(sourceWallet.id),
              note: const Value('Pindah Dana'),
              occurredAt: now,
              status: const Value('pending'),
              createdAt: now,
            ),
          );
          final item =
              (await db.pendingInboxDao.watchPendingItems().first).single;
          return (
            sourceWallet: sourceWallet,
            destWallet: destWallet,
            sourceBefore: sourceBefore,
            destBefore: destBefore,
            item: item,
          );
        }))!;
        final sourceWallet = setup.sourceWallet;
        final destWallet = setup.destWallet;
        final sourceBefore = setup.sourceBefore;
        final destBefore = setup.destBefore;
        final item = setup.item;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              themeModeProvider.overrideWith(
                () => ThemeModeNotifier(ThemeMode.dark),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              themeMode: ThemeMode.dark,
              home: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: FilledButton(
                      onPressed: () => showPendingVerifySheet(
                        context,
                        item: item,
                      ),
                      child: const Text('Buka Verify'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Buka Verify'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Transfer'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('pending_source_wallet_box')), findsOneWidget);
        expect(find.byKey(const Key('pending_dest_wallet_box')), findsOneWidget);
        expect(tester.takeException(), isNull);

        final approveBtn = find.byKey(const Key('pending_approve_button'));
        await tester.ensureVisible(approveBtn);
        await tester.tap(approveBtn);
        await tester.pump();
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();

        final result = (await tester.runAsync(() async {
          final afterWallets = await db.walletDao
              .watchActiveWalletsWithBalance()
              .first;
          final txs = await db.select(db.transactions).get();
          return (afterWallets: afterWallets, txs: txs);
        }))!;
        final afterWallets = result.afterWallets;
        final sourceAfter = afterWallets
            .firstWhere((w) => w.wallet.id == sourceWallet.id)
            .currentBalance;
        final destAfter = afterWallets
            .firstWhere((w) => w.wallet.id == destWallet.id)
            .currentBalance;
        expect(sourceAfter, sourceBefore - 100000);
        expect(destAfter, destBefore + 100000);

        final txs = result.txs;
        expect(txs.length, 1);
        expect(txs.first.type, 'transfer');
        expect(txs.first.destinationWalletId, destWallet.id);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'RecurringRuleFormSheet membuat aturan pemasukan bulanan tgl 20 default Verifikasi dulu tanpa overflow (360x800, 1.6x, Light & Dark)',
    (tester) async {
      _configureCompactViewport(tester);
      final db = _openInMemoryTestDb();
      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [appDatabaseProvider.overrideWithValue(db)],
            child: MaterialApp(
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              themeMode: ThemeMode.light,
              home: const RecurringRulesScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('recurring_add_button')));
        await tester.pumpAndSettle();

        expect(find.text('Verifikasi dulu'), findsOneWidget);
        expect(find.text('Catat otomatis'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Pemasukan'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('recurring_title_field')),
          'Gaji Bulanan',
        );
        await tester.enterText(
          find.byKey(const Key('recurring_amount_field')),
          '200000',
        );
        await tester.enterText(
          find.byKey(const Key('recurring_day_field')),
          '20',
        );
        await tester.pumpAndSettle();

        final saveBtn = find.byKey(const Key('recurring_save_button'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pump();
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();

        final rules = (await tester.runAsync(
          () => db.recurringDao.watchAllRules().first,
        ))!;
        expect(rules.length, 1);
        expect(rules.first.title, 'Gaji Bulanan');
        expect(rules.first.type, 'income');
        expect(rules.first.amount, 200000);
        expect(rules.first.dayOfMonth, 20);
        expect(rules.first.autoPost, isFalse);
        expect(find.text('Gaji Bulanan'), findsOneWidget);
        expect(find.text('Verifikasi'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Smoke check Dark mode on form sheet
        await tester.pumpWidget(
          ProviderScope(
            overrides: [appDatabaseProvider.overrideWithValue(db)],
            child: MaterialApp(
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              themeMode: ThemeMode.dark,
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => Center(
                    child: FilledButton(
                      onPressed: () => showRecurringRuleFormSheet(ctx),
                      child: const Text('Open Form'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open Form'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );
}
