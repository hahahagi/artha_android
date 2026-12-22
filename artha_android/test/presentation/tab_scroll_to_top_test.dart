import 'package:artha_android/app.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/providers/database_providers.dart';
import 'package:artha_android/providers/navigation_providers.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  test('triggerScrollToTopSafely aman saat ScrollController belum punya client', () {
    final controller = ScrollController();
    addTearDown(controller.dispose);

    expect(() => triggerScrollToTopSafely(controller), returnsNormally);
  });

  testWidgets(
    'ketuk ulang tab Transaksi yang aktif menggulir daftar kembali ke offset 0 dan memicu haptic',
    (tester) async {
      final db = _openInMemoryTestDb();
      final hapticCalls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          hapticCalls.add('${call.arguments}');
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await tester.runAsync(() async {
        final wallets =
            await db.walletDao.watchActiveWalletsWithBalance().first;
        final categories =
            await db.categoryDao.watchActiveCategories(type: 'expense').first;
        final now = DateTime.now();
        final baseDate = DateTime(now.year, now.month, 15, 12);
        for (var i = 0; i < 20; i++) {
          await db.transactionDao.recordSingleTransaction(
            type: 'expense',
            amount: 10000 + (i * 500),
            walletId: wallets.first.wallet.id,
            categoryId: categories.first.id,
            transactionDate:
                baseDate.subtract(Duration(minutes: i * 10)).millisecondsSinceEpoch,
            note: 'Transaksi uji #$i',
          );
        }
      });

      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [appDatabaseProvider.overrideWithValue(db)],
            child: const ArthaApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Pindah ke tab Transaksi
        await tester.tap(find.text('Transaksi').last);
        await tester.pumpAndSettle();
        expect(hapticCalls, contains('HapticFeedbackType.selectionClick'));
        hapticCalls.clear();

        final scrollable = find.byType(Scrollable).first;
        await tester.drag(scrollable, const Offset(0, -500));
        await tester.pumpAndSettle();

        final position = tester.state<ScrollableState>(scrollable).position;
        expect(position.pixels, greaterThan(200));

        // Ketuk ulang tab aktif Transaksi -> scroll kembali ke 0.0
        await tester.tap(find.text('Transaksi').last);
        await tester.pumpAndSettle();

        expect(position.pixels, equals(0.0));
        expect(hapticCalls, contains('HapticFeedbackType.selectionClick'));
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(db.close);
      }
    },
  );
}
