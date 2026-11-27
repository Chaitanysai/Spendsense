/// Minimal contact data returned by the on-demand contact lookup.
///
/// A phone number is NOT a UPI ID. Nothing here derives, guesses or stores a
/// VPA; resolving a payee's UPI identity is a separate, explicit user step.
library;

/// Hard caps applied on both the Kotlin and Dart sides.
const int maxContactResults = 10;
const int maxPhonesPerContact = 5;
const int maxContactQueryLength = 50;

/// One phone number of a contact. [number] is normalized by
/// [normalizePhoneNumber]; [label] is a coarse type such as "mobile".
class ContactPhone {
  const ContactPhone({required this.number, required this.label});

  final String number;
  final String label;

  /// Last four digits, for lists that should not show the full number.
  String get lastFour =>
      number.length <= 4 ? number : number.substring(number.length - 4);

  /// The only form of this number that any UI surface may display.
  /// The full [number] stays in memory for the existing workflow.
  String get masked => '•••• $lastFour';
}

/// A contact the user can pick. [id] is the Android contact row id: local to
/// this device, only meaningful for the current lookup, never synced.
class ContactMatch {
  const ContactMatch({
    required this.id,
    required this.displayName,
    required this.phones,
  });

  final String id;
  final String displayName;
  final List<ContactPhone> phones;
}

enum ContactLookupStatus {
  found,
  noMatch,
  permissionDenied,
  permissionPermanentlyDenied,
  cancelled,
  invalidQuery,
  unavailable,
  error,
}

class ContactLookupResult {
  const ContactLookupResult(
    this.status, {
    this.contacts = const [],
    this.skippedCount = 0,
  });

  final ContactLookupStatus status;
  final List<ContactMatch> contacts;

  /// Entries dropped because they were malformed (no id, name or valid phone).
  final int skippedCount;
}

/// Caller-controlled cancellation for an in-flight lookup. A cancelled lookup
/// discards any contacts that arrive afterwards.
class ContactLookupCancelToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

/// Normalizes a raw phone string, or returns null if it is not a plausible
/// phone number.
///
/// - Separators (space, `-`, `.`, `(`, `)`) are removed.
/// - A leading `00` becomes `+`.
/// - Numbers with `+` keep it (`+` followed by 8 to 15 digits).
/// - Indian forms (`9876543210`, `09876543210`, `919876543210`) become
///   `+919876543210`.
/// - Any other bare digit string of 7 to 15 digits is returned digits-only,
///   without guessing a country code.
/// - Letters, extensions, `#`, `*`, pauses and anything else give null.
String? normalizePhoneNumber(String raw) {
  var s = raw.trim().replaceAll(RegExp(r'[\s\-.()]'), '');
  if (s.isEmpty) return null;
  if (s.startsWith('00')) s = '+${s.substring(2)}';
  final plus = s.startsWith('+');
  final digits = plus ? s.substring(1) : s;
  if (digits.isEmpty || !RegExp(r'^\d+$').hasMatch(digits)) return null;
  if (plus) {
    return digits.length >= 8 && digits.length <= 15 ? '+$digits' : null;
  }
  final indian = RegExp(r'^[6-9]\d{9}$');
  if (indian.hasMatch(digits)) return '+91$digits';
  if (digits.length == 11 &&
      digits.startsWith('0') &&
      indian.hasMatch(digits.substring(1))) {
    return '+91${digits.substring(1)}';
  }
  if (digits.length == 12 &&
      digits.startsWith('91') &&
      indian.hasMatch(digits.substring(2))) {
    return '+$digits';
  }
  return digits.length >= 7 && digits.length <= 15 ? digits : null;
}
