import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/data/notifications/notification_bridge_service.dart';
import 'package:artha_android/data/notifications/notification_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(NotificationBridgeService.channelName);
  late AppDatabase db;
  late NotificationBridgeService bridge;
  late NotificationSyncService syncService;
  late List<Map<String, Object?>> bufferedEvents;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    bridge = const NotificationBridgeService(channel: channel);
    syncService = NotificationSyncService(db: db, bridge: bridge);
    bufferedEvents = [];

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'drainBufferedEvents':
              final copy = List<Map<String, Object?>>.from(bufferedEvents);
              bufferedEvents.clear();
              return copy;
            case 'setEnabledPackages':
              return true;
            case 'isPermissionGranted':
              return true;
            default:
              return null;
          }
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await db.close();
  });

  test(
    'sync memblokir duplikat 10 detik, menerima transaksi sama berjarak 2 menit, dan menolak promo',
    () async {
      final seabankId = await db.walletDao.createWallet(
        name: 'SeaBank',
        type: 'bank',
        initialBalance: 500000,
        colorHex: '#34796B',
        iconName: 'account_balance',
      );
      await bridge.saveConfig(
        NotificationCaptureConfig(
          enabledPackages: const {
            'id.co.bankbkemobile.digitalbank',
            'com.gojek.app',
          },
          packageWalletMap: {'id.co.bankbkemobile.digitalbank': seabankId},
        ),
      );

      // Base aligned to start of a 30-second bucket so +10s shares bucket while +2m differs.
      const baseMs = 1735390200000;
      bufferedEvents.addAll([
        {
          'packageName': 'id.co.bankbkemobile.digitalbank',
          'title': 'SeaBank',
          'text': 'Dana masuk Rp 150.000 dari Andi',
          'postedAtMillis': baseMs,
        },
        {
          'packageName': 'id.co.bankbkemobile.digitalbank',
          'title': 'SeaBank',
          'text': 'Dana masuk Rp 150.000 dari Andi',
          'postedAtMillis': baseMs + 10 * 1000,
        },
        {
          'packageName': 'id.co.bankbkemobile.digitalbank',
          'title': 'SeaBank',
          'text': 'Dana masuk Rp 150.000 dari Andi',
          'postedAtMillis': baseMs + 2 * 60 * 1000,
        },
        {
          'packageName': 'com.gojek.app',
          'title': 'GoPay',
          'text': 'Promo gajian! Cashback hingga Rp 50.000 pakai QRIS',
          'postedAtMillis': baseMs + 3 * 60 * 1000,
        },
      ]);

      final inserted = await syncService.syncBufferedNotifications();
      expect(inserted, 2);

      final pending = await db.pendingInboxDao.watchPendingItems().first;
      expect(pending, hasLength(2));
      for (final item in pending) {
        expect(item.source, 'notification');
        expect(item.sourceAppPackage, 'id.co.bankbkemobile.digitalbank');
        expect(item.type, 'income');
        expect(item.amount, 150000);
        expect(item.suggestedWalletId, seabankId);
        expect(item.rawText, contains('Dana masuk Rp 150.000'));
      }
      expect(pending[0].dedupKey, isNot(pending[1].dedupKey));
    },
  );

  test(
    'dompet hasil pemetaan yang sudah diarsipkan membuat suggestedWalletId null',
    () async {
      final archivedWalletId = await db.walletDao.createWallet(
        name: 'Dompet Lama',
        type: 'ewallet',
        initialBalance: 0,
        colorHex: '#EC6280',
        iconName: 'wallet',
      );
      await db.walletDao.archiveWallet(archivedWalletId);

      await bridge.saveConfig(
        NotificationCaptureConfig(
          enabledPackages: const {'id.dana'},
          packageWalletMap: {'id.dana': archivedWalletId},
        ),
      );

      bufferedEvents.add({
        'packageName': 'id.dana',
        'title': 'DANA',
        'text': 'Pembayaran QRIS Rp 20.000 berhasil',
        'postedAtMillis': 1735390200000,
      });

      final inserted = await syncService.syncBufferedNotifications();
      expect(inserted, 1);

      final pending = await db.pendingInboxDao.watchPendingItems().first;
      expect(pending, hasLength(1));
      expect(pending.first.suggestedWalletId, isNull);
    },
  );

  test(
    'saldo dompet dan tabel Transactions tidak berubah sebelum approvePendingItem',
    () async {
      final walletId = await db.walletDao.createWallet(
        name: 'GoPay',
        type: 'ewallet',
        initialBalance: 100000,
        colorHex: '#1F6E58',
        iconName: 'account_balance_wallet',
      );
      final categoryId = await db.categoryDao.createCategory(
        name: 'Makan',
        type: 'expense',
        colorHex: '#EC6280',
        iconName: 'restaurant',
      );

      await bridge.saveConfig(
        NotificationCaptureConfig(
          enabledPackages: const {'com.gojek.app'},
          packageWalletMap: {'com.gojek.app': walletId},
        ),
      );

      bufferedEvents.add({
        'packageName': 'com.gojek.app',
        'title': 'GoPay',
        'text': 'Kamu bayar Rp 25.000 di Warteg',
        'postedAtMillis': 1735390200000,
      });

      await syncService.syncBufferedNotifications();

      var wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      var txs = await db.select(db.transactions).get();
      expect(
        wallets.firstWhere((w) => w.wallet.id == walletId).currentBalance,
        100000,
      );
      expect(txs, isEmpty);

      final pending = await db.pendingInboxDao.watchPendingItems().first;
      expect(pending, hasLength(1));

      await db.pendingInboxDao.approvePendingItem(
        pending.first.id,
        type: 'expense',
        walletId: walletId,
        categoryId: categoryId,
        amount: 25000,
        note: pending.first.note,
        occurredAt: DateTime.fromMillisecondsSinceEpoch(pending.first.occurredAt),
      );

      wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      txs = await db.select(db.transactions).get();
      expect(
        wallets.firstWhere((w) => w.wallet.id == walletId).currentBalance,
        75000,
      );
      expect(txs, hasLength(1));
    },
  );

  test(
    'sync membaca filterPromo terbaru dari native: promo lolos saat false tapi OTP tetap ditolak',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case 'drainBufferedEvents':
                final copy = List<Map<String, Object?>>.from(bufferedEvents);
                bufferedEvents.clear();
                return copy;
              case 'getFilterPromoEnabled':
                return false;
              default:
                return true;
            }
          });

      bufferedEvents.addAll([
        {
          'packageName': 'id.co.custombank.app',
          'title': 'Bank Custom',
          'text': 'Cashback hingga Rp 25.000, klaim sekarang!',
          'postedAtMillis': 1735390200000,
        },
        {
          'packageName': 'id.co.custombank.app',
          'title': 'Bank Custom',
          'text': 'Kode OTP 123456 untuk transaksi Rp 25.000',
          'postedAtMillis': 1735390260000,
        },
      ]);

      final inserted = await syncService.syncBufferedNotifications();
      expect(inserted, 1);

      final pending = await db.pendingInboxDao.watchPendingItems().first;
      expect(pending, hasLength(1));
      expect(pending.first.amount, 25000);
      expect(pending.first.sourceAppPackage, 'id.co.custombank.app');
    },
  );
}
