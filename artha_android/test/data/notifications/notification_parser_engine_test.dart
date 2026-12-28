import 'package:flutter_test/flutter_test.dart';

import 'package:artha_android/data/notifications/notification_models.dart';
import 'package:artha_android/data/notifications/notification_parser_engine.dart';

RawNotificationEvent _event(
  String text, {
  String packageName = 'id.co.bankbkemobile.digitalbank',
  String title = '',
  int postedAtMillis = 1735390000000,
}) {
  return RawNotificationEvent(
    packageName: packageName,
    title: title,
    text: text,
    postedAtMillis: postedAtMillis,
  );
}

void main() {
  group('NotificationParserEngine', () {
    test('1. Pembayaran QRIS dengan desimal ,00', () {
      final result = NotificationParserEngine.parse(
        _event('Pembayaran QRIS sebesar Rp15.000,00 ke Warteg Jaya berhasil'),
      );
      expect(result, isNotNull);
      expect(result!.type, 'expense');
      expect(result.amount, 15000);
    });

    test('2. Dana masuk dengan spasi setelah Rp', () {
      final result = NotificationParserEngine.parse(
        _event('Dana masuk Rp 250.000 dari BUDI SANTOSO'),
      );
      expect(result, isNotNull);
      expect(result!.type, 'income');
      expect(result.amount, 250000);
    });

    test('3. Transfer masuk prioritas frasa mengalahkan kata transfer', () {
      final result = NotificationParserEngine.parse(
        _event('Transfer masuk Rp500.000 dari Andi'),
      );
      expect(result, isNotNull);
      expect(result!.type, 'income');
      expect(result.amount, 500000);
    });

    test('4. Nominal ganda dengan Sisa saldo mengisolasi nominal pertama', () {
      final result = NotificationParserEngine.parse(
        _event('Pembayaran QRIS Rp25.000 berhasil. Sisa saldo Rp1.450.000'),
      );
      expect(result, isNotNull);
      expect(result!.type, 'expense');
      expect(result.amount, 25000);
    });

    test('5. Nominal tanpa pemisah ribuan', () {
      final result = NotificationParserEngine.parse(
        _event('Kamu bayar Rp8500 di Indomaret'),
      );
      expect(result, isNotNull);
      expect(result!.type, 'expense');
      expect(result.amount, 8500);
    });

    test('6. Bahasa Inggris IDR koma ribuan dan .00', () {
      final result = NotificationParserEngine.parse(
        _event('You paid IDR 120,500.00 at Coffee Shop'),
      );
      expect(result, isNotNull);
      expect(result!.type, 'expense');
      expect(result.amount, 120500);
    });

    test('7. Bahasa Inggris Received IDR', () {
      final result = NotificationParserEngine.parse(
        _event('Received IDR 75,000 from John'),
      );
      expect(result, isNotNull);
      expect(result!.type, 'income');
      expect(result.amount, 75000);
    });

    test('8. Promo cashback ditolak', () {
      final result = NotificationParserEngine.parse(
        _event('Promo gajian! Cashback hingga Rp 50.000 pakai QRIS'),
      );
      expect(result, isNull);
    });

    test('9. Voucher diskon ditolak', () {
      final result = NotificationParserEngine.parse(
        _event('Klaim voucher diskon Rp25.000 sebelum jam 12'),
      );
      expect(result, isNull);
    });

    test('10. OTP ditolak', () {
      final result = NotificationParserEngine.parse(
        _event('Jangan berikan kode OTP 482910 kepada siapapun'),
      );
      expect(result, isNull);
    });

    test('11. Tagihan jatuh tempo dan pembayaran gagal ditolak', () {
      expect(
        NotificationParserEngine.parse(
          _event('Tagihan listrik Rp150.000 jatuh tempo besok'),
        ),
        isNull,
      );
      expect(
        NotificationParserEngine.parse(
          _event('Pembayaran Rp50.000 gagal'),
        ),
        isNull,
      );
    });

    test('12. buildDedupKey identik dalam 10 detik dan beda jika 2 menit', () {
      // Align to start of a 30-second bucket so +10 seconds stays in same bucket.
      const base = 1735390200000; // divisible by 30000 (30 sec)
      final keyA = NotificationParserEngine.buildDedupKey(
        packageName: 'id.dana',
        type: 'expense',
        amount: 25000,
        postedAtMillis: base,
      );
      final keyB = NotificationParserEngine.buildDedupKey(
        packageName: 'id.dana',
        type: 'expense',
        amount: 25000,
        postedAtMillis: base + 10 * 1000,
      );
      final keyC = NotificationParserEngine.buildDedupKey(
        packageName: 'id.dana',
        type: 'expense',
        amount: 25000,
        postedAtMillis: base + 2 * 60 * 1000,
      );

      expect(keyA, keyB);
      expect(keyA, isNot(keyC));
    });

    test('13. Teks > 160 karakter dipotong di note, rawText tetap utuh', () {
      final longText =
          'Pembayaran QRIS sebesar Rp42.000 berhasil di ${'Warung Kopi Nusantara Jaya Abadi ' * 6}terima kasih telah bertransaksi hari ini';
      expect(longText.length, greaterThan(160));

      final result = NotificationParserEngine.parse(_event(longText));
      expect(result, isNotNull);
      expect(result!.note.length, lessThanOrEqualTo(160));
      expect(result.rawText, longText);
    });

    test('14. Bank Jago pengirim eksternal "has sent Rp50.000 to you" adalah income', () {
      final result = NotificationParserEngine.parse(
        _event(
          'HAGI SUGARA PUTRA has sent Rp50.000 to you. Need help? Contact Tanya Jago at 1500 746.',
          packageName: 'com.jago.digitalBanking',
        ),
      );
      expect(result, isNotNull);
      expect(result!.type, 'income');
      expect(result.amount, 50000);
    });

    test('15. Pengeluaran "You sent Rp50.000 to BUDI" tetap expense', () {
      final result = NotificationParserEngine.parse(
        _event(
          'You sent Rp50.000 to BUDI',
          packageName: 'com.jago.digitalBanking',
        ),
      );
      expect(result, isNotNull);
      expect(result!.type, 'expense');
      expect(result.amount, 50000);
    });

    test('16. Pola "transferred ... to you" dan "kirim ... ke anda/kamu/rekeningmu" adalah income', () {
      final r1 = NotificationParserEngine.parse(
        _event('ANDI transferred Rp75.000 to you'),
      );
      final r2 = NotificationParserEngine.parse(
        _event('BUDI kirim Rp25.000 ke rekeningmu'),
      );
      expect(r1?.type, 'income');
      expect(r1?.amount, 75000);
      expect(r2?.type, 'income');
      expect(r2?.amount, 25000);
    });

    test('17. resolveFinancialAppName memetakan package terdaftar dan fallback ke package ID', () {
      expect(resolveFinancialAppName('com.jago.digitalBanking'), 'Bank Jago');
      expect(resolveFinancialAppName('id.co.bankbkemobile.digitalbank'), 'SeaBank');
      expect(resolveFinancialAppName('com.gojek.app'), 'GoPay / Gojek');
      expect(resolveFinancialAppName('com.unknown.bank'), 'com.unknown.bank');
      expect(resolveFinancialAppName(null), 'Notifikasi');
    });
  });
}
