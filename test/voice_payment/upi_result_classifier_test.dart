import 'package:flutter_test/flutter_test.dart';
import 'package:spendsense/services/voice_payment/upi_result_classifier.dart';

void main() {
  const c = UpiResultClassifier();
  const ref = 'SS1234567890';

  UpiClassification run(UpiLaunchOutcome o) => c.classify(o, expectedRef: ref);

  test('launch failure is a failure and is not marked maybe-completed', () {
    final r = run(const UpiLaunchOutcome(launched: false));
    expect(r.status, UpiPaymentStatus.failure);
    expect(r.maybeCompleted, isFalse);
  });

  test('reported success is never verified', () {
    final r = run(const UpiLaunchOutcome(
      launched: true,
      resultCode: -1,
      response: 'txnId=A1&responseCode=00&Status=SUCCESS&txnRef=$ref',
    ));
    expect(r.status, UpiPaymentStatus.success);
    expect(r.verified, isFalse);
  });

  test('status casing varies by app', () {
    for (final s in ['SUCCESS', 'Success', 'success']) {
      expect(
          run(UpiLaunchOutcome(launched: true, status: s)).status,
          UpiPaymentStatus.success,
          reason: s);
    }
  });

  test('failure', () {
    final r = run(const UpiLaunchOutcome(
        launched: true, response: 'Status=FAILURE&responseCode=U30'));
    expect(r.status, UpiPaymentStatus.failure);
  });

  test('submitted and pending map to pending', () {
    for (final s in ['SUBMITTED', 'PENDING']) {
      final r = run(UpiLaunchOutcome(launched: true, status: s));
      expect(r.status, UpiPaymentStatus.pending, reason: s);
      expect(r.maybeCompleted, isTrue);
    }
  });

  test('back navigation is cancelled but may have completed', () {
    final r = run(const UpiLaunchOutcome(launched: true, resultCode: 0));
    expect(r.status, UpiPaymentStatus.cancelled);
    expect(r.maybeCompleted, isTrue);
  });

  test('RESULT_OK with no status is unknown', () {
    final r = run(const UpiLaunchOutcome(launched: true, resultCode: -1));
    expect(r.status, UpiPaymentStatus.unknown);
    expect(r.maybeCompleted, isTrue);
  });

  test('conflicting status and response code is unknown', () {
    expect(
        run(const UpiLaunchOutcome(
                launched: true, response: 'Status=SUCCESS&responseCode=U16'))
            .status,
        UpiPaymentStatus.unknown);
    expect(
        run(const UpiLaunchOutcome(
                launched: true, response: 'Status=FAILURE&responseCode=00'))
            .status,
        UpiPaymentStatus.unknown);
  });

  test('mismatched reference is unknown', () {
    final r = run(const UpiLaunchOutcome(
        launched: true, response: 'Status=SUCCESS&txnRef=OTHER1234567'));
    expect(r.status, UpiPaymentStatus.unknown);
  });

  test('unrecognized status is unknown', () {
    expect(run(const UpiLaunchOutcome(launched: true, status: 'WEIRD')).status,
        UpiPaymentStatus.unknown);
  });

  test('RESULT_CANCELED with a success status is a conflict, not success', () {
    final r = run(const UpiLaunchOutcome(
        launched: true, resultCode: 0, response: 'Status=SUCCESS&responseCode=00'));
    expect(r.status, UpiPaymentStatus.unknown);
    expect(r.maybeCompleted, isTrue);
  });

  test('RESULT_CANCELED with a status field "success" is also a conflict', () {
    final r = run(const UpiLaunchOutcome(
        launched: true, resultCode: 0, status: 'SUCCESS'));
    expect(r.status, UpiPaymentStatus.unknown);
    expect(r.maybeCompleted, isTrue);
  });

  test('app-reported failure may still have settled', () {
    for (final s in ['FAILURE', 'FAILED']) {
      final r = run(UpiLaunchOutcome(launched: true, status: s));
      expect(r.status, UpiPaymentStatus.failure, reason: s);
      expect(r.maybeCompleted, isTrue, reason: s);
      expect(r.verified, isFalse, reason: s);
    }
  });
}
