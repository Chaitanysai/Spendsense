import '../models/transaction_model.dart';
import '../utils/bank_recognizer.dart';
import 'assistant/merchant_matcher.dart';

/// Outcome of comparing an incoming SMS or Gmail transaction against the
/// existing ledger before committing.
enum ReconciliationKind {
  /// Distinct financial event — import normally.
  unique,

  /// Exact same source message id already present — skip without overwriting.
  exactDuplicate,

  /// Confirmed cross-source duplicate of the same financial event (matched by
  /// verified reference/UTR, type, date window, and amount unless user edited
  /// the saved row's amount) — skip to prevent double-counting.
  crossSourceDuplicate,

  /// Potential cross-source duplicate without a verified matching reference
  /// (never auto-merged on amount alone). Retain in ledger for review with
  /// `needsReview: true` and `isExcluded: true` so nothing is silently deleted
  /// or double-counted.
  ambiguousForReview,
}

class ReconciliationDecision {
  final ReconciliationKind kind;
  final String? matchedId;
  final String reason;

  const ReconciliationDecision({
    required this.kind,
    this.matchedId,
    required this.reason,
  });

  static const unique = ReconciliationDecision(
    kind: ReconciliationKind.unique,
    reason: 'distinct_transaction',
  );
}

/// Deterministic, edit-preserving cross-source reconciler between SMS and
/// Gmail alert imports.
///
/// Rules:
/// 1. Exact id match → [ReconciliationKind.exactDuplicate].
/// 2. Both rows have distinct valid references/UTRs (≥6 alnum chars) →
///    [ReconciliationKind.unique] (two genuinely separate payments of the same
///    amount on the same day must never be merged).
/// 3. Cross-source rows sharing a valid reference/UTR (≥6 alnum chars), same
///    [TransactionType], date within ±2 calendar days, no conflicting account
///    last-4 digits, and either matching `amountMinor` or a user-edited amount
///    on the saved row → [ReconciliationKind.crossSourceDuplicate].
/// 4. Cross-source rows without matching references, same [TransactionType],
///    exact same `amountMinor`, date within ±1 calendar day, and matching
///    merchant (or matching bank+account last-4 when merchant is generic) →
///    [ReconciliationKind.ambiguousForReview].
/// 5. Amount alone NEVER merges or excludes two transactions.
class CrossSourceReconciler {
  CrossSourceReconciler._();

  static const int minReferenceLength = 6;
  static const int referenceDateWindowDays = 2;
  static const int ambiguousDateWindowDays = 1;

  static bool isGmailSource(TransactionModel tx) =>
      tx.source == 'Email-Gmail' || tx.id.startsWith('gmail:');

  static bool isSmsSource(TransactionModel tx) =>
      !isGmailSource(tx) && tx.fromSms;

  static bool isCrossSource(TransactionModel a, TransactionModel b) =>
      (isSmsSource(a) && isGmailSource(b)) ||
      (isGmailSource(a) && isSmsSource(b));

  static String normalizeReference(String? raw) {
    if (raw == null) return '';
    final cleaned = raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    return cleaned.length >= minReferenceLength ? cleaned : '';
  }

  static String _lastFourDigits(String? account) {
    if (account == null) return '';
    final digits = account.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 4) return '';
    return digits.substring(digits.length - 4);
  }

  static int _calendarDayDelta(DateTime a, DateTime b) {
    final da =
        DateTime.utc(a.toLocal().year, a.toLocal().month, a.toLocal().day);
    final db =
        DateTime.utc(b.toLocal().year, b.toLocal().month, b.toLocal().day);
    return da.difference(db).inDays.abs();
  }

  static bool _accountsConflict(TransactionModel a, TransactionModel b) {
    final la = _lastFourDigits(a.account);
    final lb = _lastFourDigits(b.account);
    return la.isNotEmpty && lb.isNotEmpty && la != lb;
  }

  static bool _merchantsLookSimilar(TransactionModel a, TransactionModel b) {
    final ma = MerchantMatcher.normalize(a.merchant);
    final mb = MerchantMatcher.normalize(b.merchant);
    if (ma.isEmpty || mb.isEmpty) return false;
    const generic = {
      'unknown',
      'merchant',
      'payment',
      'upi',
      'transfer',
      'other'
    };
    if (generic.contains(ma) || generic.contains(mb)) return false;
    if (ma == mb) return true;
    return (ma.length >= 4 && mb.contains(ma)) ||
        (mb.length >= 4 && ma.contains(mb));
  }

  static bool _sameKnownBankAndAccount(TransactionModel a, TransactionModel b) {
    final ba = a.bank?.trim() ?? '';
    final bb = b.bank?.trim() ?? '';
    if (!BankRecognizer.isKnown(ba) || !BankRecognizer.isKnown(bb)) {
      return false;
    }
    if (ba.toLowerCase() != bb.toLowerCase()) return false;
    final la = _lastFourDigits(a.account);
    final lb = _lastFourDigits(b.account);
    return la.isNotEmpty && lb.isNotEmpty && la == lb;
  }

  /// Compares [incoming] against all rows in [existing].
  ///
  /// Prioritizes [ReconciliationKind.exactDuplicate], then
  /// [ReconciliationKind.crossSourceDuplicate], then
  /// [ReconciliationKind.ambiguousForReview].
  static ReconciliationDecision evaluate(
    TransactionModel incoming,
    Iterable<TransactionModel> existing,
  ) {
    final incomingRef = normalizeReference(incoming.reference);
    ReconciliationDecision? ambiguous;

    for (final row in existing) {
      if (row.id == incoming.id) {
        return ReconciliationDecision(
          kind: ReconciliationKind.exactDuplicate,
          matchedId: row.id,
          reason: 'exact_id',
        );
      }

      if (!isCrossSource(incoming, row)) continue;
      if (row.type != incoming.type) continue;
      if (_accountsConflict(incoming, row)) continue;

      final existingRef = normalizeReference(row.reference);
      final dayDelta = _calendarDayDelta(incoming.date, row.date);

      // Two valid, distinct UTR/reference numbers are two distinct payments.
      if (incomingRef.isNotEmpty &&
          existingRef.isNotEmpty &&
          incomingRef != existingRef) {
        continue;
      }

      // Definite cross-source match on verified UTR/reference.
      if (incomingRef.isNotEmpty &&
          existingRef.isNotEmpty &&
          incomingRef == existingRef &&
          dayDelta <= referenceDateWindowDays) {
        final amountMatches = row.amountMinor == incoming.amountMinor;
        final amountEditedByUser =
            row.smsEdits?.contains(SmsEdit.amount) == true;
        if (amountMatches || amountEditedByUser) {
          return ReconciliationDecision(
            kind: ReconciliationKind.crossSourceDuplicate,
            matchedId: row.id,
            reason: amountMatches
                ? 'matching_reference_and_amount'
                : 'matching_reference_edited_amount',
          );
        }
        // Same reference, unexpected amount difference (not user-edited):
        // retain for review instead of silently discarding or double-counting.
        ambiguous ??= ReconciliationDecision(
          kind: ReconciliationKind.ambiguousForReview,
          matchedId: row.id,
          reason: 'matching_reference_amount_mismatch',
        );
        continue;
      }

      // No verified matching reference: flag only when strong contextual cues
      // agree (NEVER on amount alone).
      if (row.amountMinor == incoming.amountMinor &&
          dayDelta <= ambiguousDateWindowDays) {
        if (_merchantsLookSimilar(incoming, row)) {
          ambiguous ??= ReconciliationDecision(
            kind: ReconciliationKind.ambiguousForReview,
            matchedId: row.id,
            reason: 'same_amount_day_and_merchant_no_reference',
          );
        } else if (_sameKnownBankAndAccount(incoming, row)) {
          ambiguous ??= ReconciliationDecision(
            kind: ReconciliationKind.ambiguousForReview,
            matchedId: row.id,
            reason: 'same_amount_day_bank_account_no_reference',
          );
        }
      }
    }

    return ambiguous ?? ReconciliationDecision.unique;
  }

  /// Prepares an ambiguous cross-source candidate for safe retention: keeps
  /// the record visible for review while excluding it from spending totals so
  /// it cannot silently double-count.
  static TransactionModel markAmbiguousForReview(
    TransactionModel incoming, {
    required String matchedId,
  }) =>
      incoming.copyWith(
        needsReview: true,
        isExcluded: true,
        duplicateCandidateOf: matchedId,
      );
}
