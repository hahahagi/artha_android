import 'package:artha_android/app.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/features/debts/debt_form_sheet.dart';
import 'package:artha_android/features/debts/debt_payment_sheet.dart';
import 'package:artha_android/features/transactions/transaction_form_sheet.dart';
import 'package:artha_android/providers/database_providers.dart';
import 'package:drift/drift.dart' hide isNull;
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

void main() {
  testWidgets(
    'pemilih dompet di TransactionFormSheet, DebtPaymentSheet, dan DebtFormSheet menampilkan saldo terformat (tnum) dan bebas overflow 360x800 skala 1.6x',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      });

      final db = _openInMemoryTestDb();
      late int debtId;
      await tester.runAsync(() async {
        await db.walletDao.createWallet(
          name: 'Rekening Operasional Utama',
          type: 'bank',
          initialBalance: 81000,
          colorHex: '#2B617A',
          iconName: 'account_balance',
        );
        debtId = await db.debtDao.createDebt(
          direction: 'payable',
          partyName: 'Kredit Uji',
          totalAmount: 200000,
          installmentCount: 2,
          affectWalletNow: false,
        );
      });

      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [appDatabaseProvider.overrideWithValue(db)],
            child: const ArthaApp(),
          ),
        );
        await tester.pumpAndSettle();

        final ctx = tester.element(find.byType(Navigator).first);

        // 1. TransactionFormSheet
        showModalBottomSheet<void>(
          context: ctx,
          useRootNavigator: true,
          useSafeArea: true,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => const TransactionFormSheet(),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final txSheet = find.byType(TransactionFormSheet);
        final txBalanceFinder = find.descendant(
          of: txSheet,
          matching: find.textContaining('81.000'),
        );
        expect(txBalanceFinder, findsOneWidget);
        final txBalanceText = tester.widget<Text>(txBalanceFinder);
        expect(
          txBalanceText.style?.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );
        expect(
          find.descendant(
            of: txSheet,
            matching: find.textContaining('Rekening Operasional Utama'),
          ),
          findsOneWidget,
        );
        Navigator.of(ctx, rootNavigator: true).pop();
        await tester.pumpAndSettle();

        // 2. DebtPaymentSheet
        final debtWithProgress = await tester.runAsync(
          () => db.debtDao.watchDebtById(debtId).first,
        );
        showModalBottomSheet<void>(
          context: ctx,
          useRootNavigator: true,
          useSafeArea: true,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => DebtPaymentSheet(item: debtWithProgress!),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final paySheet = find.byType(DebtPaymentSheet);
        final payBalanceFinder = find.descendant(
          of: paySheet,
          matching: find.textContaining('81.000'),
        );
        expect(payBalanceFinder, findsOneWidget);
        final payBalanceText = tester.widget<Text>(payBalanceFinder);
        expect(
          payBalanceText.style?.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );
        Navigator.of(ctx, rootNavigator: true).pop();
        await tester.pumpAndSettle();

        // 3. DebtFormSheet (pencairan dompet aktif)
        showDebtFormSheet(ctx);
        await tester.pumpAndSettle();
        final affectSwitch = find.byKey(const Key('debt_affect_wallet_switch'));
        await tester.ensureVisible(affectSwitch);
        await tester.tap(affectSwitch);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final formSheet = find.byType(DebtFormSheet);
        final formBalanceFinder = find.descendant(
          of: formSheet,
          matching: find.textContaining('81.000'),
        );
        expect(formBalanceFinder, findsOneWidget);
        final formBalanceText = tester.widget<Text>(formBalanceFinder);
        expect(
          formBalanceText.style?.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );
}
