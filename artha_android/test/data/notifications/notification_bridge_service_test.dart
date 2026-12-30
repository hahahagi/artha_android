import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/data/notifications/notification_bridge_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(NotificationBridgeService.channelName);
  late NotificationBridgeService service;

  setUp(() {
    service = const NotificationBridgeService(channel: channel);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('isPermissionGranted mengembalikan false dan true sesuai mock', () async {
    var granted = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'isPermissionGranted') return granted;
          return null;
        });

    expect(await service.isPermissionGranted(), isFalse);
    granted = true;
    expect(await service.isPermissionGranted(), isTrue);
  });

  test(
    'drainBufferedEvents mengonversi map valid dan melewati entri korup',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'drainBufferedEvents') {
              return [
                {
                  'packageName': 'id.co.seabank.android',
                  'title': 'Transfer Masuk',
                  'text': 'Dana masuk Rp 250.000 dari BUDI',
                  'postedAtMillis': 1735390000000,
                },
                'bukan-map',
                {
                  'packageName': '',
                  'title': 'Kosong',
                  'text': 'Tidak valid',
                  'postedAtMillis': 1735390001000,
                },
                {
                  'packageName': 'com.gojek.app',
                  'title': '',
                  'text': '',
                  'postedAtMillis': 1735390002000,
                },
                {
                  'packageName': 'id.dana',
                  'title': 'Pembayaran QRIS',
                  'text': 'Rp 15.000',
                  'postedAtMillis': 'korup',
                },
                {
                  'packageName': 'com.bca',
                  'title': 'm-Transfer',
                  'text': 'Berhasil dikirim Rp50.000',
                  'postedAtMillis': 1735390003000,
                },
              ];
            }
            return null;
          });

      final events = await service.drainBufferedEvents();
      expect(events, hasLength(2));
      expect(events[0].packageName, 'id.co.seabank.android');
      expect(events[0].title, 'Transfer Masuk');
      expect(events[0].text, 'Dana masuk Rp 250.000 dari BUDI');
      expect(events[0].postedAtMillis, 1735390000000);
      expect(events[1].packageName, 'com.bca');
      expect(events[1].postedAtMillis, 1735390003000);
    },
  );

  test('isPostNotificationGranted dan requestPostNotificationPermission memanggil MethodChannel', () async {
    var postGranted = false;
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          switch (call.method) {
            case 'isPostNotificationGranted':
              return postGranted;
            case 'requestPostNotificationPermission':
              postGranted = true;
              return true;
            default:
              return null;
          }
        });

    expect(await service.isPostNotificationGranted(), isFalse);
    expect(await service.requestPostNotificationPermission(), isTrue);
    expect(await service.isPostNotificationGranted(), isTrue);
    expect(calls, [
      'isPostNotificationGranted',
      'requestPostNotificationPermission',
      'isPostNotificationGranted',
    ]);
  });

  test('syncRecurringAlarms mengirim hanya aturan aktif ke MethodChannel', () async {
    List<Object?>? sentRules;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'syncRecurringAlarms') {
            final args = call.arguments as Map?;
            sentRules = args?['rules'] as List<Object?>?;
            return true;
          }
          return null;
        });

    final now = DateTime.now().millisecondsSinceEpoch;
    final rules = [
      RecurringRule(
        id: 1,
        title: 'Gaji',
        type: 'income',
        amount: 5000000,
        walletId: 1,
        categoryId: null,
        dayOfMonth: 25,
        isActive: true,
        autoPost: false,
        lastTriggeredPeriod: null,
        createdAt: now,
        updatedAt: now,
      ),
      RecurringRule(
        id: 2,
        title: 'Netflix Nonaktif',
        type: 'expense',
        amount: 186000,
        walletId: 1,
        categoryId: null,
        dayOfMonth: 5,
        isActive: false,
        autoPost: true,
        lastTriggeredPeriod: null,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    expect(await service.syncRecurringAlarms(rules), isTrue);
    expect(sentRules, isNotNull);
    expect(sentRules, hasLength(1));
    final first = sentRules!.first as Map;
    expect(first['id'], 1);
    expect(first['title'], 'Gaji');
    expect(first['amount'], 5000000);
    expect(first['dayOfMonth'], 25);
    expect(first['autoPost'], isFalse);
  });

  test('consumeOpenPendingInboxFlag membaca lalu mengembalikan status boolean', () async {
    var flag = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'consumeOpenPendingInboxFlag') {
            final current = flag;
            flag = false;
            return current;
          }
          return null;
        });

    expect(await service.consumeOpenPendingInboxFlag(), isTrue);
    expect(await service.consumeOpenPendingInboxFlag(), isFalse);
  });

  test('drainBufferedEvents mem-parse eventId opsional dan tetap kompatibel mundur', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'drainBufferedEvents') {
            return [
              {
                'eventId': 'evt-123',
                'packageName': 'com.jago.digitalBanking',
                'title': 'Uang Masuk',
                'text': 'Kamu menerima Rp10.000',
                'postedAtMillis': 1735390004000,
              },
              {
                'packageName': 'id.dana',
                'title': 'Pembayaran',
                'text': 'Bayar Rp15.000',
                'postedAtMillis': 1735390005000,
              },
              {
                'eventId': '   ',
                'packageName': 'com.bca',
                'title': 'm-Transfer',
                'text': 'Transfer ke ANDI Rp50.000',
                'postedAtMillis': 1735390006000,
              },
              {
                'eventId': 999,
                'packageName': 'ovo.id',
                'title': 'Top Up',
                'text': 'Top up berhasil Rp20.000',
                'postedAtMillis': 1735390007000,
              },
            ];
          }
          return null;
        });

    final events = await service.drainBufferedEvents();
    expect(events, hasLength(4));
    expect(events[0].eventId, 'evt-123');
    expect(events[1].eventId, isNull);
    expect(events[2].eventId, isNull);
    expect(events[3].eventId, isNull);
  });

  test('clearPendingCaptureNotifications memanggil MethodChannel dan aman saat MissingPluginException', () async {
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          if (call.method == 'clearPendingCaptureNotifications') {
            return true;
          }
          return null;
        });

    expect(await service.clearPendingCaptureNotifications(), isTrue);
    expect(calls, ['clearPendingCaptureNotifications']);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    expect(await service.clearPendingCaptureNotifications(), isFalse);
  });

  test('hybrid notification methods memanggil MethodChannel dengan benar', () async {
    final savedCustom = <String>[];
    var filterPromo = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'getInstalledLauncherApps':
              return [
                {'packageName': 'id.co.alpha', 'appName': 'Alpha Bank'},
                {'packageName': '', 'appName': 'Invalid'},
                {'packageName': 'id.co.beta', 'appName': ''},
              ];
            case 'getCustomAllowedPackages':
              return List<String>.from(savedCustom);
            case 'setCustomAllowedPackages':
              final args = call.arguments as Map?;
              savedCustom
                ..clear()
                ..addAll((args?['packages'] as List<Object?>? ?? const []).cast<String>());
              return true;
            case 'getFilterPromoEnabled':
              return filterPromo;
            case 'setFilterPromoEnabled':
              final args = call.arguments as Map?;
              filterPromo = (args?['enabled'] as bool?) ?? true;
              return true;
            default:
              return null;
          }
        });

    final apps = await service.getInstalledLauncherApps();
    expect(apps, hasLength(2));
    expect(apps[0].packageName, 'id.co.alpha');
    expect(apps[0].appName, 'Alpha Bank');
    expect(apps[1].packageName, 'id.co.beta');
    expect(apps[1].appName, 'id.co.beta');

    expect(await service.setCustomAllowedPackages(['id.co.alpha']), isTrue);
    expect(await service.getCustomAllowedPackages(), ['id.co.alpha']);

    expect(await service.getFilterPromoEnabled(), isTrue);
    expect(await service.setFilterPromoEnabled(false), isTrue);
    expect(await service.getFilterPromoEnabled(), isFalse);
  });
}
