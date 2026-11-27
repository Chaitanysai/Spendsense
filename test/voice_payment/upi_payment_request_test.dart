import 'package:flutter_test/flutter_test.dart';
import 'package:spendsense/services/voice_payment/upi_payment_request.dart';

UpiPaymentRequest build({
  String vpa = 'rahul@okaxis',
  String name = 'Rahul Sharma',
  int amountMinor = 50000,
  String ref = 'SS1234567890',
  String? note = 'Dinner',
}) =>
    UpiPaymentRequest(
      vpa: vpa,
      payeeName: name,
      amountMinor: amountMinor,
      transactionRef: ref,
      note: note,
    );

void main() {
  group('URI construction', () {
    test('full URI with encoding', () {
      expect(
        build(note: 'Dinner & drinks').toUri(),
        'upi://pay?pa=rahul@okaxis&pn=Rahul%20Sharma&am=500.00&cu=INR'
        '&tn=Dinner%20%26%20drinks&tr=SS1234567890',
      );
    });

    test('omits tn when there is no note', () {
      expect(build(note: null).toUri(), isNot(contains('tn=')));
      expect(build(note: '   ').toUri(), isNot(contains('tn=')));
    });

    test('amount is formatted from paise without floats', () {
      expect(build(amountMinor: 5).amountString, '0.05');
      expect(build(amountMinor: 50050).amountString, '500.50');
      expect(build(amountMinor: 10000000).amountString, '100000.00');
    });

    test('non-ASCII names are percent-encoded', () {
      final uri = build(name: 'राहुल').toUri();
      expect(uri, contains('pn=%E0%A4%B0'));
      expect(uri, isNot(contains('राहुल')));
    });
  });

  group('validation', () {
    test('accepts typical VPAs', () {
      for (final v in ['rahul@okaxis', '9876543210@ybl', 'a.b-c_d@oksbi']) {
        expect(UpiPaymentRequest.isValidVpa(v), isTrue, reason: v);
      }
    });

    test('rejects malformed or injected VPAs', () {
      for (final v in [
        'rahul',
        'rahul@',
        '@okaxis',
        'a b@okaxis',
        'x@ok&am=1',
        'x@ok?pa=evil@bank',
        '9876543210',
      ]) {
        expect(() => build(vpa: v), throwsA(isA<UpiValidationException>()),
            reason: v);
      }
    });

    test('rejects bad amounts', () {
      expect(() => build(amountMinor: 0),
          throwsA(isA<UpiValidationException>()));
      expect(() => build(amountMinor: -100),
          throwsA(isA<UpiValidationException>()));
      expect(() => build(amountMinor: 10000001),
          throwsA(isA<UpiValidationException>()));
    });

    test('rejects bad name, note and reference', () {
      expect(() => build(name: '  '), throwsA(isA<UpiValidationException>()));
      expect(() => build(note: 'x' * 51),
          throwsA(isA<UpiValidationException>()));
      expect(() => build(ref: 'short'),
          throwsA(isA<UpiValidationException>()));
      expect(() => build(ref: 'has space 1234'),
          throwsA(isA<UpiValidationException>()));
    });
  });
}
