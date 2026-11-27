/// What a UPI app handed back after we launched it.
///
/// Fields mirror the raw Activity result so classification stays in Dart and
/// is unit-testable. Apps differ: some return `response`, some return
/// separate extras, some return nothing.
class UpiLaunchOutcome {
  const UpiLaunchOutcome({
    required this.launched,
    this.resultCode,
    this.response,
    this.status,
    this.txnRef,
    this.responseCode,
  });

  /// False when no app could be started (none installed, activity missing).
  final bool launched;

  /// Android `Activity.RESULT_OK` is -1, `RESULT_CANCELED` is 0.
  final int? resultCode;
  final String? response;
  final String? status;
  final String? txnRef;
  final String? responseCode;
}

enum UpiPaymentStatus { success, failure, cancelled, pending, unknown }

class UpiClassification {
  const UpiClassification(this.status, this.reason,
      {this.maybeCompleted = false});

  final UpiPaymentStatus status;

  /// Short, user-safe explanation.
  final String reason;

  /// True when the money may have moved even though the app said otherwise
  /// (for example back navigation after paying). The caller must keep
  /// watching for the bank SMS and must not offer an automatic retry.
  final bool maybeCompleted;

  /// An Activity result is never proof of payment. Only the bank SMS
  /// reconciler may mark a payment verified.
  bool get verified => false;
}

class UpiResultClassifier {
  const UpiResultClassifier();

  static const int resultOk = -1;
  static const int resultCanceled = 0;

  UpiClassification classify(UpiLaunchOutcome outcome,
      {required String expectedRef}) {
    if (!outcome.launched) {
      return const UpiClassification(UpiPaymentStatus.failure,
          'No UPI app could be opened. No payment was started.');
    }

    final fields = _parseResponse(outcome.response);
    final status =
        (outcome.status ?? fields['status'])?.trim().toLowerCase();
    final code = (outcome.responseCode ?? fields['responsecode'])?.trim();
    final ref = (outcome.txnRef ?? fields['txnref'])?.trim();

    if (ref != null && ref.isNotEmpty && ref != expectedRef) {
      return const UpiClassification(UpiPaymentStatus.unknown,
          'The app returned a different payment reference.',
          maybeCompleted: true);
    }

    if (status == null || status.isEmpty) {
      if (outcome.resultCode == resultCanceled) {
        return const UpiClassification(UpiPaymentStatus.cancelled,
            'The UPI app was closed without a result.',
            maybeCompleted: true);
      }
      return const UpiClassification(UpiPaymentStatus.unknown,
          'The UPI app did not report a result.', maybeCompleted: true);
    }

    switch (status) {
      case 'success':
        if (outcome.resultCode == resultCanceled) {
          // The app closed as cancelled yet claims success. Trust neither.
          return const UpiClassification(UpiPaymentStatus.unknown,
              'The app reported conflicting results.', maybeCompleted: true);
        }
        if (code != null && code.isNotEmpty && code != '00') {
          return const UpiClassification(UpiPaymentStatus.unknown,
              'The app reported conflicting results.', maybeCompleted: true);
        }
        return const UpiClassification(UpiPaymentStatus.success,
            'The UPI app reported success. Awaiting bank confirmation.');
      case 'failure':
      case 'failed':
        if (code == '00') {
          return const UpiClassification(UpiPaymentStatus.unknown,
              'The app reported conflicting results.', maybeCompleted: true);
        }
        // A reported failure can still settle later (deferred debit, timeout),
        // so keep watching for the bank SMS and never auto-retry.
        return const UpiClassification(UpiPaymentStatus.failure,
            'The UPI app reported a failure. Check your bank before retrying.',
            maybeCompleted: true);
      case 'submitted':
      case 'pending':
        return const UpiClassification(UpiPaymentStatus.pending,
            'The payment is pending with the bank.', maybeCompleted: true);
      case 'cancelled':
      case 'canceled':
        return const UpiClassification(
            UpiPaymentStatus.cancelled, 'The payment was cancelled.',
            maybeCompleted: true);
      default:
        return const UpiClassification(UpiPaymentStatus.unknown,
            'The UPI app returned an unrecognized result.',
            maybeCompleted: true);
    }
  }

  /// Parses `key=value&key=value` with lower-cased keys.
  Map<String, String> _parseResponse(String? raw) {
    final out = <String, String>{};
    if (raw == null || raw.isEmpty) return out;
    for (final part in raw.split('&')) {
      final i = part.indexOf('=');
      if (i <= 0) continue;
      out[part.substring(0, i).trim().toLowerCase()] =
          part.substring(i + 1).trim();
    }
    return out;
  }
}
