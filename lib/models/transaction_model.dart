import 'dart:math';

import 'package:flutter/foundation.dart';

enum TransactionType { expense, income }

/// Only actions in the editor or category/exclusion controls add these.
enum SmsEdit { amount, merchant, category, type, exclusion, bank }

class TransactionModel {
  /// Display fallback used whenever the bank could not be identified.
  static const String unknownBankLabel = 'Others';

  final String id;

  /// Canonical INR value in paise.
  final int amountMinor;

  /// Canonical amount alias for legacy call sites during migration.
  /// All calculations now receive integer paise.
  @Deprecated('Use amountMinor for clarity.')
  int get amount => amountMinor;
  final TransactionType type;
  final String merchant;
  final String category;
  final String paymentMethod;
  final DateTime date;
  final String time;
  final String originalSms;
  final bool isExcluded;

  // ── SpendSense 2.0 New Fields ──────────────────────────────────────────────
  final String? bank;
  final String? account;
  final String? reference;
  final String source; // e.g., "SMS-Parser", "SMS-AI", "Manual"
  final double confidence; // 0.0 to 1.0
  final bool needsReview;

  /// Per-field local overrides recorded only from explicit user actions.
  ///
  /// Missing in older rows written before this metadata existed: their
  /// authorship is unknown, so a rebuild preserves the whole row instead of
  /// guessing which fields were edited. An empty set positively identifies a
  /// newly parsed row with no local overrides, so parser updates remain safe.
  final Set<SmsEdit>? smsEdits;
  bool get fromSms => source == 'SMS-Parser' || source == 'SMS-AI';

  static Set<SmsEdit>? decodeSmsEdits(Object? raw) {
    if (raw == null) return null;
    if (raw is! List || raw.length > SmsEdit.values.length) {
      throw const FormatException('Invalid edit history');
    }
    final fields = <SmsEdit>{};
    for (final name in raw) {
      final field = SmsEdit.values.where((f) => f.name == name).firstOrNull;
      if (field == null || !fields.add(field)) {
        throw const FormatException('Invalid edit history');
      }
    }
    return Set.unmodifiable(fields);
  }

  List<String>? get encodedSmsEdits =>
      smsEdits?.map((field) => field.name).toList();

  /// Merge into this saved row's identity. Historical rows are deliberately
  /// kept intact: neither timestamps nor a new parse establish authorship.
  TransactionModel rebuiltFrom(TransactionModel parsed) {
    final edits = smsEdits;
    if (!fromSms || edits == null) return this;
    return parsed.copyWith(
      amountMinor: edits.contains(SmsEdit.amount) ? amountMinor : null,
      merchant: edits.contains(SmsEdit.merchant) ? merchant : null,
      type: edits.contains(SmsEdit.type) ? type : null,
      category: edits.contains(SmsEdit.category) ? category : null,
      bank: edits.contains(SmsEdit.bank) ? (bank ?? '') : null,
      isExcluded: edits.contains(SmsEdit.exclusion) ? isExcluded : null,
      needsReview: edits.isEmpty ? parsed.needsReview : needsReview,
      duplicateCandidateOf: duplicateCandidateOf,
      syncId: syncId,
      updatedAtMs: updatedAtMs,
      smsEdits: edits,
    );
  }

  /// Called only for explicit user actions, never parser/migration writes.
  TransactionModel userEdit(
      {int? amountMinor,
      String? merchant,
      String? category,
      TransactionType? type,
      bool? isExcluded,
      String? bank}) {
    final prior = smsEdits;
    return copyWith(
        amountMinor: amountMinor,
        merchant: merchant,
        category: category,
        type: type,
        isExcluded: isExcluded,
        bank: bank,
        smsEdits: !fromSms || prior == null
            ? prior
            : {
                ...prior,
                if (amountMinor != null) SmsEdit.amount,
                if (merchant != null) SmsEdit.merchant,
                if (category != null) SmsEdit.category,
                if (type != null) SmsEdit.type,
                if (isExcluded != null) SmsEdit.exclusion,
                if (bank != null) SmsEdit.bank,
              });
  }

  /// Non-sensitive bill metadata derived while the SMS text was available.
  ///
  /// The raw body is intentionally not stored for new records, so the parser
  /// records only the classification enum name (`none`, `utility`, `mobile`,
  /// `loan`, …) and whether the message was reminder-only. No amount, account,
  /// reference, merchant text or message body is duplicated here.
  final String? billKindHint;
  final bool billReminderHint;

  /// When set, this row was retained as an ambiguous cross-source duplicate
  /// candidate for user review (kept with `needsReview: true` and
  /// `isExcluded: true` so it cannot silently double-count or delete data).
  final String? duplicateCandidateOf;

  /// Globally unique sync identity, 32 lowercase hex chars (16 random bytes).
  /// Assigned once at creation and never changed by edits, so the sync layer
  /// can track a row across renames of its local `id`.
  final String syncId;

  /// Last local modification time in epoch milliseconds (client clock).
  /// 0 means "unknown / legacy record" and is treated as the oldest possible
  /// value by the sync layer. Always moved forward monotonically per record.
  final int updatedAtMs;

  /// 16 cryptographically random bytes as 32 lowercase hex chars.
  static String newSyncId() {
    final rng = Random.secure();
    const hex = '0123456789abcdef';
    final sb = StringBuffer();
    for (var i = 0; i < 16; i++) {
      final b = rng.nextInt(256);
      sb.write(hex[b >> 4]);
      sb.write(hex[b & 0x0f]);
    }
    return sb.toString();
  }

  TransactionModel({
    required this.id,
    @Deprecated('Use amountMinor for new code.') int? amount,
    int? amountMinor,
    required this.type,
    required this.merchant,
    required this.category,
    required this.paymentMethod,
    required this.date,
    required this.time,
    required this.originalSms,
    required this.isExcluded,
    this.bank,
    this.account,
    this.reference,
    this.source = 'SMS-Parser',
    this.confidence = 1.0,
    this.needsReview = false,
    Set<SmsEdit>? smsEdits = const {},
    this.billKindHint,
    this.billReminderHint = false,
    this.duplicateCandidateOf,
    String? syncId,
    this.updatedAtMs = 0,
  })  : assert((amount == null) != (amountMinor == null)),
        amountMinor = amountMinor ?? amount! * 100,
        syncId = syncId ?? '',
        smsEdits = smsEdits == null ? null : Set.unmodifiable(smsEdits);

  /// Bank name for display. Falls back to [unknownBankLabel] when no bank was
  /// identified, so every caller renders the same value for the same state.
  ///
  /// [bank] stays the stored, nullable field; this getter never mutates it and
  /// keeps 'Others' out of the persisted data.
  String get bankName {
    final value = bank?.trim();
    if (value == null ||
        value.isEmpty ||
        value.toLowerCase() == unknownBankLabel.toLowerCase()) {
      return unknownBankLabel;
    }
    return value;
  }

  // ─── SERIALISATION ─────────────────────────────────────────────────────────

  Map<String, dynamic> toJson() => {
        'schemaVersion': 2,
        'currency': 'INR',
        'amountMinor': amountMinor,
        'id': id,
        'type': type == TransactionType.income ? 'income' : 'expense',
        'merchant': merchant,
        'category': category,
        'paymentMethod': paymentMethod,
        'date': date.toIso8601String(),
        'time': time,
        'originalSms': originalSms,
        'isExcluded': isExcluded,
        'bank': bank,
        'account': account,
        'reference': reference,
        'source': source,
        if (fromSms && smsEdits != null) 'smsEdits': encodedSmsEdits,
        'confidence': confidence,
        'needsReview': needsReview,
        if (billKindHint != null) 'billKindHint': billKindHint,
        if (billReminderHint) 'billReminderHint': true,
        if (duplicateCandidateOf != null)
          'duplicateCandidateOf': duplicateCandidateOf,
        'syncId': syncId,
        'updatedAtMs': updatedAtMs,
      };

  factory TransactionModel.fromJson(Map<String, dynamic> json) {
    final schema = json['schemaVersion'];
    final minor = json['amountMinor'];
    final int amountMinor;
    if (schema == 2 && json['currency'] == 'INR' && minor is int) {
      amountMinor = minor;
    } else if (schema == null && json['amount'] is int) {
      final legacy = json['amount'] as int;
      if (legacy < 0) throw const FormatException('Negative legacy amount');
      amountMinor = legacy * 100;
    } else {
      throw const FormatException('Unsupported or ambiguous money schema');
    }
    if (amountMinor < 0) throw const FormatException('Negative amount');

    return TransactionModel(
      id: json['id'] as String? ?? UniqueKey().toString(),
      amountMinor: amountMinor,
      type: json['type'] == 'income'
          ? TransactionType.income
          : TransactionType.expense,
      merchant: json['merchant'] as String? ?? 'Unknown',
      category: json['category'] as String? ?? 'Other',
      paymentMethod: json['paymentMethod'] as String? ?? 'SMS',
      date: json['date'] != null
          ? DateTime.tryParse(json['date'] as String) ?? DateTime.now()
          : DateTime.now(),
      time: json['time'] as String? ?? '00:00',
      originalSms: json['originalSms'] as String? ?? '',
      isExcluded: json['isExcluded'] as bool? ?? false,
      bank: json['bank'] as String?,
      account: json['account'] as String?,
      reference: json['reference'] as String?,
      source: json['source'] as String? ?? 'SMS-Parser',
      smsEdits: decodeSmsEdits(json['smsEdits']),
      confidence: (json['confidence'] as num?)?.toDouble() ?? 1.0,
      needsReview: json['needsReview'] as bool? ?? false,
      billKindHint: json['billKindHint'] is String
          ? json['billKindHint'] as String
          : null,
      billReminderHint: json['billReminderHint'] == true,
      duplicateCandidateOf: json['duplicateCandidateOf'] is String &&
              (json['duplicateCandidateOf'] as String).isNotEmpty
          ? json['duplicateCandidateOf'] as String
          : null,
      // A legacy record without a syncId gets a fresh one here; the cache
      // migration then persists it so it stays stable across reads.
      syncId: json['syncId'] is String && (json['syncId'] as String).isNotEmpty
          ? json['syncId'] as String
          : TransactionModel.newSyncId(),
      updatedAtMs: json['updatedAtMs'] is int ? json['updatedAtMs'] as int : 0,
    );
  }

  // ─── COPY WITH ─────────────────────────────────────────────────────────────

  TransactionModel copyWith({
    String? id,
    @Deprecated('Use amountMinor for new code.') int? amount,
    int? amountMinor,
    TransactionType? type,
    String? merchant,
    String? category,
    String? paymentMethod,
    DateTime? date,
    String? time,
    String? originalSms,
    bool? isExcluded,
    String? bank,
    String? account,
    String? reference,
    String? source,
    double? confidence,
    bool? needsReview,
    Set<SmsEdit>? smsEdits,
    String? billKindHint,
    bool? billReminderHint,
    String? duplicateCandidateOf,
    String? syncId,
    int? updatedAtMs,
  }) {
    return TransactionModel(
      id: id ?? this.id,
      amountMinor:
          amountMinor ?? (amount == null ? this.amountMinor : amount * 100),
      type: type ?? this.type,
      merchant: merchant ?? this.merchant,
      category: category ?? this.category,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      date: date ?? this.date,
      time: time ?? this.time,
      originalSms: originalSms ?? this.originalSms,
      isExcluded: isExcluded ?? this.isExcluded,
      bank: bank ?? this.bank,
      account: account ?? this.account,
      reference: reference ?? this.reference,
      source: source ?? this.source,
      confidence: confidence ?? this.confidence,
      needsReview: needsReview ?? this.needsReview,
      smsEdits: smsEdits ?? this.smsEdits,
      billKindHint: billKindHint ?? this.billKindHint,
      billReminderHint: billReminderHint ?? this.billReminderHint,
      duplicateCandidateOf: duplicateCandidateOf ?? this.duplicateCandidateOf,
      syncId: syncId ?? this.syncId,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }
}
