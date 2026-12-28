import 'dart:async';

import 'package:artha_android/core/theme/app_theme.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/data/database/daos/wallet_dao.dart';
import 'package:artha_android/data/export/statement_export_models.dart';
import 'package:artha_android/features/export/statement_export_sheet.dart';
import 'package:artha_android/providers/dashboard_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sampleWallets = [
    WalletWithBalance(
      wallet: Wallet(
        id: 1,
        name: 'BCA Utama',
        type: 'bank',
        initialBalance: 2500000,
        colorHex: '#1F6E58',
        iconName: 'account_balance',
        isArchived: false,
        excludeFromOperationalBalance: false,
        createdAt: DateTime(2026, 1, 1).millisecondsSinceEpoch,
      ),
      currentBalance: 2500000,
    ),
    WalletWithBalance(
      wallet: Wallet(
        id: 2,
        name: 'GoPay Operasional Panjang',
        type: 'ewallet',
        initialBalance: 350000,
        colorHex: '#2B617A',
        iconName: 'account_balance_wallet',
        isArchived: false,
        excludeFromOperationalBalance: false,
        createdAt: DateTime(2026, 1, 2).millisecondsSinceEpoch,
      ),
      currentBalance: 350000,
    ),
  ];

  Widget buildHarness({
    required ThemeData theme,
    required StatementExportCallback onExport,
    DateTime? initialMonth,
    double textScale = 1.0,
  }) {
    return ProviderScope(
      overrides: [
        activeWalletsProvider.overrideWith(
          (ref) => Stream.value(sampleWallets),
        ),
      ],
      child: MaterialApp(
        theme: theme,
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(360, 800),
            textScaler: TextScaler.linear(textScale),
          ),
          child: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  key: const Key('open_sheet_btn'),
                  onPressed: () {
                    showModalBottomSheet<void>(
                      context: context,
                      useRootNavigator: true,
                      useSafeArea: true,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => StatementExportSheet(
                        initialMonth: initialMonth ?? DateTime(2026, 12, 1),
                        onExport: onExport,
                      ),
                    );
                  },
                  child: const Text('Buka'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  for (final entry in <String, ThemeData>{
    'Warm Retro (Light)': AppTheme.light(),
    'Pine Night (Dark)': AppTheme.dark(),
  }.entries) {
    testWidgets(
      'renders all controls without overflow at 360x800 1.6x in ${entry.key}',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = errors.add;
        addTearDown(() => FlutterError.onError = prevOnError);

        await tester.pumpWidget(
          buildHarness(
            theme: entry.value,
            textScale: 1.6,
            onExport: (_, _) async => true,
          ),
        );
        await tester.tap(find.byKey(const Key('open_sheet_btn')));
        await tester.pumpAndSettle();

        expect(find.text('Ekspor Mutasi'), findsOneWidget);
        expect(find.text('Bulan Ini'), findsOneWidget);
        expect(find.text('Bulan Lalu'), findsOneWidget);
        expect(find.text('3 Bulan'), findsOneWidget);
        expect(find.text('Pilih Tanggal'), findsOneWidget);
        expect(find.text('Semua'), findsOneWidget);
        expect(find.text('BCA Utama'), findsOneWidget);
        expect(find.text('PDF'), findsOneWidget);
        expect(find.text('Excel'), findsOneWidget);
        expect(find.text('CSV'), findsOneWidget);
        expect(find.text('Ekspor PDF'), findsOneWidget);

        await tester.tap(find.byKey(const Key('export_format_xlsx')));
        await tester.pumpAndSettle();
        expect(find.text('Ekspor Excel'), findsOneWidget);

        expect(
          errors.where((e) => e.exceptionAsString().contains('overflowed')),
          isEmpty,
        );
      },
    );
  }

  testWidgets(
    'forwards selected preset period, wallet filter, and format to handler',
    (tester) async {
      StatementFilter? capturedFilter;
      StatementExportFormat? capturedFormat;

      await tester.pumpWidget(
        buildHarness(
          theme: AppTheme.light(),
          initialMonth: DateTime(2026, 12, 1),
          onExport: (filter, format) async {
            capturedFilter = filter;
            capturedFormat = format;
            return true;
          },
        ),
      );
      await tester.tap(find.byKey(const Key('open_sheet_btn')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('export_preset_last_month')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('export_wallet_1')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('export_format_xlsx')));
      await tester.pumpAndSettle();
      expect(find.text('Ekspor Excel'), findsOneWidget);

      await tester.tap(find.byKey(const Key('export_format_csv')));
      await tester.pumpAndSettle();

      expect(find.text('Ekspor CSV'), findsOneWidget);

      await tester.tap(find.byKey(const Key('export_submit_button')));
      await tester.pumpAndSettle();

      expect(capturedFormat, StatementExportFormat.csv);
      expect(
        capturedFilter,
        StatementFilter(
          startDate: DateTime(2026, 11, 1),
          endDate: DateTime(2026, 11, 30),
          walletIds: const {1},
        ),
      );
    },
  );

  testWidgets('anti double-tap guard invokes export handler only once', (
    tester,
  ) async {
    final completer = Completer<bool>();
    var callCount = 0;

    await tester.pumpWidget(
      buildHarness(
        theme: AppTheme.light(),
        onExport: (_, _) {
          callCount += 1;
          return completer.future;
        },
      ),
    );
    await tester.tap(find.byKey(const Key('open_sheet_btn')));
    await tester.pumpAndSettle();

    final submitBtn = find.byKey(const Key('export_submit_button'));
    await tester.tap(submitBtn);
    await tester.pump();
    await tester.tap(submitBtn, warnIfMissed: false);
    await tester.pump();

    expect(callCount, 1);
    expect(find.text('Mengekspor...'), findsOneWidget);

    completer.complete(true);
    await tester.pumpAndSettle();
  });
}
