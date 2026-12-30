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
      expect(
        resolveFinancialAppName(
          'com.unknown.bank',
          customLabels: const {'com.unknown.bank': 'Bank Custom'},
        ),
        'Bank Custom',
      );
      expect(resolveFinancialAppName(null), 'Notifikasi');
    });

    test('18. Generic parser: bank custom QRIS/debit + sisa saldo ambil nominal transaksi', () {
      final qris = NotificationParserEngine.parse(
        _event(
          'Transaksi QRIS Rp 42.500 berhasil di Toko Roti. Saldo Rp 1.850.000',
          packageName: 'id.co.custombank.app',
        ),
      );
      expect(qris, isNotNull);
      expect(qris!.type, 'expense');
      expect(qris.amount, 42500);

      final debit = NotificationParserEngine.parse(
        _event(
          'Debit IDR 100,000.00 Balance IDR 2,500,000.00',
          packageName: 'id.co.custombank.app',
        ),
      );
      expect(debit, isNotNull);
      expect(debit!.type, 'expense');
      expect(debit.amount, 100000);

      final sisa = NotificationParserEngine.parse(
        _event(
          'Bayar tagihan Rp 120.000 sisa Rp 800.000',
          packageName: 'id.co.custombank.app',
        ),
      );
      expect(sisa, isNotNull);
      expect(sisa!.type, 'expense');
      expect(sisa.amount, 120000);
    });

    test('19. Generic parser: bank custom income dan expense serta default expense', () {
      final incomeRefund = NotificationParserEngine.parse(
        _event(
          'Refund berhasil Rp 55.000 ke rekening kamu',
          packageName: 'id.co.custombank.app',
        ),
      );
      expect(incomeRefund, isNotNull);
      expect(incomeRefund!.type, 'income');
      expect(incomeRefund.amount, 55000);

      final incomeTopup = NotificationParserEngine.parse(
        _event(
          'Top up berhasil Rp 100.000',
          packageName: 'id.co.custombank.app',
        ),
      );
      expect(incomeTopup, isNotNull);
      expect(incomeTopup!.type, 'income');
      expect(incomeTopup.amount, 100000);

      final incomeSaldoFirst = NotificationParserEngine.parse(
        _event(
          'Saldo masuk Rp 200.000 dari Andi',
          packageName: 'id.co.custombank.app',
        ),
      );
      expect(incomeSaldoFirst, isNotNull);
      expect(incomeSaldoFirst!.type, 'income');
      expect(incomeSaldoFirst.amount, 200000);

      final expenseTransfer = NotificationParserEngine.parse(
        _event(
          'Transfer ke BUDI Rp 75.000 berhasil',
          packageName: 'id.co.custombank.app',
        ),
      );
      expect(expenseTransfer, isNotNull);
      expect(expenseTransfer!.type, 'expense');
      expect(expenseTransfer.amount, 75000);

      final defaultExpense = NotificationParserEngine.parse(
        _event(
          'Notifikasi transaksi Rp 33.000 di Merchant ABC',
          packageName: 'id.co.custombank.app',
        ),
      );
      expect(defaultExpense, isNotNull);
      expect(defaultExpense!.type, 'expense');
      expect(defaultExpense.amount, 33000);
    });

    test('20. OTP 6 digit selalu ditolak baik filterPromo true maupun false', () {
      const otpCases = [
        'Kode OTP kamu 482910 untuk transaksi Rp 50.000',
        'Jangan bagikan kode verifikasi 123456 untuk pembayaran Rp 25.000',
        'Verification code 654321 for IDR 10,000 transaction',
        'Kode rahasia 908172 untuk Rp 75.000',
        'Masukkan PIN transaksi kamu untuk bayar Rp 100.000',
      ];
      for (final text in otpCases) {
        expect(
          NotificationParserEngine.parse(
            _event(text, packageName: 'id.co.custombank.app'),
            filterPromo: true,
          ),
          isNull,
          reason: 'Should reject OTP when filterPromo=true: $text',
        );
        expect(
          NotificationParserEngine.parse(
            _event(text, packageName: 'id.co.custombank.app'),
            filterPromo: false,
          ),
          isNull,
          reason: 'Should reject OTP when filterPromo=false: $text',
        );
      }
    });

    test('21. Promo/cashback murni ditolak saat filterPromo true dan lolos saat false', () {
      final event = _event(
        'Cashback hingga Rp 25.000, klaim sekarang!',
        packageName: 'id.co.custombank.app',
      );
      expect(
        NotificationParserEngine.parse(event, filterPromo: true),
        isNull,
      );
      final allowed = NotificationParserEngine.parse(event, filterPromo: false);
      expect(allowed, isNotNull);
      expect(allowed!.amount, 25000);
      expect(allowed.type, 'expense');
    });

    test('22. Transaksi sah ditempeli teks promo tetap lolos meski filterPromo true', () {
      final result = NotificationParserEngine.parse(
        _event(
          'Pembayaran QRIS Rp 25.000 di Kopi Kenangan berhasil! Cek promo menarik lainnya.',
          packageName: 'id.co.custombank.app',
        ),
        filterPromo: true,
      );
      expect(result, isNotNull);
      expect(result!.type, 'expense');
      expect(result.amount, 25000);
    });
  });
}
