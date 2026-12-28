import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
