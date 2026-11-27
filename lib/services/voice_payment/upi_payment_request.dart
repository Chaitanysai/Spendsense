/// Raised when a payment request fails validation. The message is safe to
/// show to the user; it never contains a PIN or credential (SpendSense never
/// handles either).
class UpiValidationException implements Exception {
  const UpiValidationException(this.message);
  final String message;

  @override
  String toString() => 'UpiValidationException: $message';
}

/// A fully validated request to open a UPI app on its payment screen.
///
/// Constructing one validates every field. The user still authorizes the
/// payment inside the UPI app; nothing here can complete a payment.
class UpiPaymentRequest {
  UpiPaymentRequest._(this.vpa, this.payeeName, this.amountMinor, this.note,
      this.transactionRef);

  final String vpa;
  final String payeeName;
  final int amountMinor;
  final String? note;

  /// Our own unique reference (`tr`). Used to match a returned response and
  /// later bank SMS to this request. Never reused for a second request.
  final String transactionRef;

  static const int maxAmountMinor = 10000000;
  static const int maxNoteLength = 50;
  static const int maxNameLength = 50;

  static final RegExp _vpa = RegExp(
      r'^[A-Za-z0-9][A-Za-z0-9._\-]{1,255}@[A-Za-z][A-Za-z0-9.\-]{1,63}$');
  static final RegExp _ref = RegExp(r'^[A-Za-z0-9]{8,35}$');
  static final RegExp _control = RegExp(r'[\u0000-\u001f\u007f]');

  static bool isValidVpa(String value) => _vpa.hasMatch(value);

  factory UpiPaymentRequest({
    required String vpa,
    required String payeeName,
    required int amountMinor,
    required String transactionRef,
    String? note,
  }) {
    final cleanVpa = vpa.trim();
    if (!_vpa.hasMatch(cleanVpa)) {
      throw const UpiValidationException('The UPI ID is not valid.');
    }
    if (amountMinor <= 0) {
      throw const UpiValidationException('The amount must be above zero.');
    }
    if (amountMinor > maxAmountMinor) {
      throw const UpiValidationException(
          'The amount is above the single-payment limit.');
    }
    final name = payeeName.replaceAll(_control, ' ').trim();
    if (name.isEmpty || name.length > maxNameLength) {
      throw const UpiValidationException('The recipient name is not valid.');
    }
    if (!_ref.hasMatch(transactionRef)) {
      throw const UpiValidationException('The payment reference is not valid.');
    }
    String? cleanNote;
    if (note != null) {
      final n = note.replaceAll(_control, ' ').trim();
      if (n.length > maxNoteLength) {
        throw const UpiValidationException('The note is too long.');
      }
      cleanNote = n.isEmpty ? null : n;
    }
    return UpiPaymentRequest._(
        cleanVpa, name, amountMinor, cleanNote, transactionRef);
  }

  /// Rupee amount with exactly two decimals, built with integer maths only.
  String get amountString {
    final rupees = amountMinor ~/ 100;
    final paise = amountMinor % 100;
    return '$rupees.${paise.toString().padLeft(2, '0')}';
  }

  /// `upi://pay` URI. The VPA is validated to a character set that needs no
  /// escaping; every free-text value is percent-encoded (spaces as `%20`).
  String toUri() {
    final params = <String>[
      'pa=$vpa',
      'pn=${Uri.encodeComponent(payeeName)}',
      'am=$amountString',
      'cu=INR',
      if (note != null) 'tn=${Uri.encodeComponent(note!)}',
      'tr=$transactionRef',
    ];
    return 'upi://pay?${params.join('&')}';
  }
}
