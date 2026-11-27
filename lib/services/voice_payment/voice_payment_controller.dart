import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../utils/money_parser.dart';
import 'contact_models.dart';
import 'contacts_bridge.dart';
import 'upi_intent_bridge.dart';
import 'upi_payment_request.dart';
import 'upi_result_classifier.dart';
import 'voice_command_parser.dart';

/// Where the preparation flow currently is. Each value maps to one screen
/// state; nothing here starts, authorises or records a payment.
enum VoicePaymentPhase {
  empty,
  listening,
  parsing,
  lookingUp,
  selectContact,
  noMatch,
  permissionDenied,
  invalidCommand,
  details,
  error,
  cancelled,
  confirmed,
}

/// Source of a spoken command. The app ships no speech-to-text engine; a
/// host that has one can inject it. Returns the recognised text, or null when
/// nothing was heard or the user stopped.
abstract class VoiceInputSource {
  Future<String?> listen();
  void stop();
}

/// Whether the entered UPI ID has been confirmed by the user.
///
/// "Confirmed" only means the user checked the ID and accepted it. It is never
/// verified with a bank or UPI app, and is never derived from a phone number.
enum UpiIdStatus { none, invalidFormat, unconfirmed, confirmedByUser }

/// The recipient the user explicitly picked, or a typed name with no contact.
class PreparedRecipient {
  const PreparedRecipient({required this.displayName, this.contact});
  final String displayName;
  final ContactMatch? contact;
  bool get fromContacts => contact != null;
}

/// Everything the user confirmed. Preparation only: no UPI request exists yet.
class PreparedPayment {
  const PreparedPayment({
    required this.recipient,
    required this.upiId,
    required this.amountMinor,
    required this.note,
  });
  final PreparedRecipient recipient;
  final String upiId;
  final int amountMinor;
  final String note;
}

/// Drives the voice-payment preparation screen.
///
/// Contact data lives only in this object and is dropped on [reset],
/// [cancel] and [dispose]. Nothing is persisted or logged.
class VoicePaymentController extends ChangeNotifier {
  VoicePaymentController({
    required this.contacts,
    this.parser = const VoiceCommandParser(),
    this.voiceInput,
    this.upi,
    this.classifier = const UpiResultClassifier(),
  });

  final ContactsBridge contacts;
  final VoiceCommandParser parser;
  final VoiceInputSource? voiceInput;

  /// Null when the platform channel is not available on this build; [launchPayment]
  /// then reports a safe error instead of doing nothing.
  final UpiIntentBridge? upi;
  final UpiResultClassifier classifier;

  static final RegExp _control = RegExp(r'[\u0000-\u001f\u007f]');

  VoicePaymentPhase _phase = VoicePaymentPhase.empty;
  String _command = '';
  List<VoiceCommandIssue> _issues = const [];
  int? _amountMinor;
  String _amountText = '';
  String _note = '';
  String _recipientQuery = '';
  List<ContactMatch> _matches = const [];
  PreparedRecipient? _recipient;
  String _upiId = '';
  bool _upiConfirmed = false;
  bool _permanentlyDenied = false;
  bool _acknowledged = false;
  ContactLookupCancelToken? _token;
  int _run = 0;
  int _launchSeq = 0;
  bool _launching = false;
  UpiClassification? _launchClassification;
  String? _launchError;
  bool _launchAttempted = false;
  bool _cancellationUncertain = false;
  bool _disposed = false;

  VoicePaymentPhase get phase => _phase;
  String get command => _command;
  List<VoiceCommandIssue> get issues => _issues;
  int? get amountMinor => _amountMinor;
  String get amountText => _amountText;
  String get note => _note;
  String get recipientQuery => _recipientQuery;
  List<ContactMatch> get matches => _matches;
  PreparedRecipient? get recipient => _recipient;
  String get upiId => _upiId;
  bool get permissionPermanentlyDenied => _permanentlyDenied;
  bool get acknowledged => _acknowledged;
  bool get canListen => voiceInput != null;
  bool get isLaunching => _launching;

  /// Conservative reading of the last launch. Never proof of payment.
  UpiClassification? get launchClassification => _launchClassification;

  /// Safe text when the launch could not even be attempted or started.
  String? get launchError => _launchError;

  /// True once an intent may have been handed to a UPI app. Used to avoid
  /// claiming "nothing was sent" after an uncertain outcome.
  bool get launchAttempted => _launchAttempted;

  /// True when the user cancelled after a launch may already have happened.
  bool get cancellationUncertain => _cancellationUncertain;

  UpiIdStatus get upiStatus {
    if (_upiId.isEmpty) return UpiIdStatus.none;
    if (!UpiPaymentRequest.isValidVpa(_upiId)) return UpiIdStatus.invalidFormat;
    return _upiConfirmed
        ? UpiIdStatus.confirmedByUser
        : UpiIdStatus.unconfirmed;
  }

  String? get amountError {
    if (_amountText.trim().isEmpty) return 'Enter an amount.';
    final minor = _tryAmount(_amountText);
    if (minor == null) return 'Enter an amount like 500 or 249.50.';
    if (minor <= 0) return 'The amount must be more than zero.';
    if (minor > maxVoicePaymentMinor) {
      return 'The amount is above the ₹1,00,000 limit.';
    }
    return null;
  }

  String? get noteError {
    if (_note.length > VoiceCommandParser.maxNoteLength) {
      return 'Keep the note to ${VoiceCommandParser.maxNoteLength} characters.';
    }
    if (_control.hasMatch(_note)) return 'The note has unsupported characters.';
    return null;
  }

  /// Reasons confirmation is blocked, in the order the user should fix them.
  List<String> get missingDetails => [
        if (_recipient == null) 'Choose who you are paying.',
        if (upiStatus != UpiIdStatus.confirmedByUser)
          'Enter and confirm the UPI ID.',
        if (amountError != null) amountError!,
        if (noteError != null) noteError!,
        if (!_acknowledged) 'Tick the box to confirm you checked the details.',
      ];

  bool get canConfirm =>
      _phase == VoicePaymentPhase.details && missingDetails.isEmpty;

  PreparedPayment? get prepared =>
      _phase == VoicePaymentPhase.confirmed ? _build() : null;

  int? _tryAmount(String text) {
    try {
      return parseRupeesToPaise(text);
    } on MoneyParseException {
      return null;
    }
  }

  PreparedPayment? _build() {
    final r = _recipient;
    final a = _tryAmount(_amountText);
    if (r == null || a == null) return null;
    return PreparedPayment(
      recipient: r,
      upiId: _upiId,
      amountMinor: a,
      note: _note.trim(),
    );
  }

  void _set(VoicePaymentPhase p) {
    _phase = p;
    if (!_disposed) notifyListeners();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Drops everything a previous launch left behind and, if the user had
  /// already confirmed, sends them back to the details step so they confirm
  /// the edited values again.
  ///
  /// Bumping [_launchSeq] also makes an in-flight result stale: it can no
  /// longer land on the new state.
  void _invalidateLaunch() {
    _launchSeq++;
    _launching = false;
    _launchClassification = null;
    _launchError = null;
    if (_phase == VoicePaymentPhase.confirmed) {
      _phase = VoicePaymentPhase.details;
    }
    _notify();
  }

  // ── Input ──────────────────────────────────────────────────────────────

  /// Starts the injected speech source. The recognised text then goes through
  /// the same path as a typed command.
  Future<void> listen() async {
    final source = voiceInput;
    if (source == null) return;
    final run = ++_run;
    _set(VoicePaymentPhase.listening);
    String? heard;
    try {
      heard = await source.listen();
    } catch (_) {
      if (run != _run) return;
      _set(VoicePaymentPhase.error);
      return;
    }
    if (run != _run) return;
    if (heard == null || heard.trim().isEmpty) {
      _set(VoicePaymentPhase.empty);
      return;
    }
    await submit(heard);
  }

  /// Parses [text] and, when it is a complete command, looks up the recipient.
  Future<void> submit(String text) async {
    final run = ++_run;
    _token?.cancel();
    _clearRecipientState();
    _command = text.trim();
    _set(VoicePaymentPhase.parsing);

    final result = parser.parse(_command);
    if (run != _run) return;
    _issues = result.issues;
    _note = result.note ?? '';
    _amountMinor = result.amountMinor;
    _amountText =
        result.amountMinor == null ? '' : _rupeesText(result.amountMinor!);
    _recipientQuery = result.recipientQuery ?? '';

    if (!result.isComplete) {
      _set(VoicePaymentPhase.invalidCommand);
      return;
    }
    await _lookup(run);
  }

  Future<void> retryLookup() async {
    if (_recipientQuery.isEmpty) return;
    final run = ++_run;
    _token?.cancel();
    await _lookup(run);
  }

  Future<void> _lookup(int run) async {
    final token = _token = ContactLookupCancelToken();
    _set(VoicePaymentPhase.lookingUp);
    final result = await contacts.search(_recipientQuery, cancel: token);
    if (run != _run || token.isCancelled) return;
    switch (result.status) {
      case ContactLookupStatus.found:
        _matches = result.contacts;
        _set(VoicePaymentPhase.selectContact);
      case ContactLookupStatus.noMatch:
        _set(VoicePaymentPhase.noMatch);
      case ContactLookupStatus.permissionDenied:
        _permanentlyDenied = false;
        _set(VoicePaymentPhase.permissionDenied);
      case ContactLookupStatus.permissionPermanentlyDenied:
        _permanentlyDenied = true;
        _set(VoicePaymentPhase.permissionDenied);
      case ContactLookupStatus.cancelled:
        return;
      case ContactLookupStatus.invalidQuery:
        _issues = const [VoiceCommandIssue.missingRecipient];
        _set(VoicePaymentPhase.invalidCommand);
      case ContactLookupStatus.unavailable:
      case ContactLookupStatus.error:
        _set(VoicePaymentPhase.error);
    }
  }

  Future<void> openSettings() => contacts.openSettings();

  // ── Recipient ──────────────────────────────────────────────────────────

  /// The only way a contact becomes the recipient: an explicit user choice.
  void selectContact(ContactMatch match) {
    if (_phase != VoicePaymentPhase.selectContact &&
        _phase != VoicePaymentPhase.details) {
      return;
    }
    _replaceRecipient(
        PreparedRecipient(displayName: match.displayName, contact: match));
  }

  /// Continue without a contact, using the spoken name as a label only.
  void useTypedRecipient() {
    final name = _recipientQuery.trim();
    if (name.isEmpty) return;
    _replaceRecipient(PreparedRecipient(displayName: name));
  }

  void _replaceRecipient(PreparedRecipient next) {
    final changed = _recipient?.contact?.id != next.contact?.id ||
        _recipient?.displayName != next.displayName;
    _recipient = next;
    if (changed) {
      // A UPI ID confirmed for someone else must not carry over.
      _upiConfirmed = false;
      _acknowledged = false;
    }
    _invalidateLaunch();
    _set(VoicePaymentPhase.details);
  }

  /// Back from the summary to choosing the recipient again.
  void changeRecipient() {
    _invalidateLaunch();
    _acknowledged = false;
    if (_matches.isNotEmpty) {
      _set(VoicePaymentPhase.selectContact);
    } else {
      _set(VoicePaymentPhase.noMatch);
    }
  }

  // ── Details ────────────────────────────────────────────────────────────

  void setAmountText(String text) {
    _amountText = text;
    _acknowledged = false;
    _invalidateLaunch();
  }

  void setNote(String text) {
    _note = text;
    _acknowledged = false;
    _invalidateLaunch();
  }

  /// Any edit to the ID drops the user's confirmation.
  void setUpiId(String text) {
    final clean = text.trim();
    if (clean == _upiId) {
      _notify();
      return;
    }
    _upiConfirmed = false;
    _acknowledged = false;
    _upiId = clean;
    _invalidateLaunch();
  }

  /// The user states the ID is correct. Only valid-format IDs can be confirmed.
  void confirmUpiId() {
    if (upiStatus != UpiIdStatus.unconfirmed) return;
    _upiConfirmed = true;
    _notify();
  }

  void setAcknowledged(bool value) {
    if (value == _acknowledged) return;
    _acknowledged = value;
    _invalidateLaunch();
  }

  /// Final explicit confirmation. Does not start a payment.
  bool confirm() {
    if (!canConfirm) return false;
    _set(VoicePaymentPhase.confirmed);
    return true;
  }

  // ── Launch ─────────────────────────────────────────────────────────────

  static final Random _random = Random.secure();

  /// `SS` + `yyyyMMddHHmmss` (UTC) + 8 hex chars: 24 chars, inside the
  /// `^[A-Za-z0-9]{8,35}$` the request validates.
  ///
  /// Minted once per launch, so a second launch for the same details gets a new
  /// reference. The reference is a matching aid only; it proves nothing.
  static String _mintRef() {
    final now = DateTime.now().toUtc();
    final out = StringBuffer('SS')
      ..write(now.year.toString().padLeft(4, '0'))
      ..write(now.month.toString().padLeft(2, '0'))
      ..write(now.day.toString().padLeft(2, '0'))
      ..write(now.hour.toString().padLeft(2, '0'))
      ..write(now.minute.toString().padLeft(2, '0'))
      ..write(now.second.toString().padLeft(2, '0'));
    for (var i = 0; i < 8; i++) {
      out.write(_random.nextInt(16).toRadixString(16));
    }
    return out.toString();
  }

  /// Builds the request from the confirmed details and opens the UPI app.
  ///
  /// Never records a transaction, never retries and never marks anything
  /// verified: only the returned [UpiClassification] is kept, and even that is
  /// a conservative reading.
  Future<void> launchPayment() async {
    if (_launching || _phase != VoicePaymentPhase.confirmed) return;
    final prepared = this.prepared;
    if (prepared == null) return;

    final bridge = upi;
    final seq = ++_launchSeq;
    _launching = true;
    _launchClassification = null;
    _launchError = null;
    _notify();

    if (bridge == null) {
      _finishLaunch(seq, error: 'UPI launch is not available on this device.');
      return;
    }

    // Captured locally: the state may change while the app is in front.
    final ref = _mintRef();
    final UpiPaymentRequest request;
    try {
      request = UpiPaymentRequest(
        vpa: prepared.upiId,
        payeeName: prepared.recipient.displayName,
        amountMinor: prepared.amountMinor,
        note: prepared.note.isEmpty ? null : prepared.note,
        transactionRef: ref,
      );
    } on UpiValidationException catch (e) {
      _finishLaunch(seq, error: e.message);
      return;
    }

    // From here on an external app may have been opened; never claim "nothing
    // was sent" even if the call later fails or is cancelled.
    _launchAttempted = true;
    final result = await bridge.launchPayment(uri: request.toUri());
    if (seq != _launchSeq) return;

    if (result.failed &&
        _launchAttempted &&
        result.errorCode == 'launch_failed') {
      // The intent may already be in another app. Treat it as ambiguous.
      _launchClassification = const UpiClassification(
        UpiPaymentStatus.unknown,
        'The payment result was lost. Check your bank before trying again.',
        maybeCompleted: true,
      );
      _launchError = null;
    } else {
      _launchClassification =
          classifier.classify(result.toOutcome(), expectedRef: ref);
      _launchError = result.errorCode == null ? null : result.errorText;
    }
    _finishLaunch(seq);
  }

  /// Applies the end of a launch only when it still belongs to the current
  /// sequence; a cancel or an edit meanwhile wins.
  void _finishLaunch(int seq, {String? error}) {
    if (seq != _launchSeq) return;
    if (error != null) _launchError = error;
    _launching = false;
    _notify();
  }

  // ── Cancel / reset ─────────────────────────────────────────────────────

  void cancel() {
    _run++;
    _launchSeq++;
    _launching = false;
    _cancellationUncertain = _launchAttempted;
    _token?.cancel();
    voiceInput?.stop();
    _clearRecipientState();
    _set(VoicePaymentPhase.cancelled);
  }

  void reset() {
    _run++;
    _launchSeq++;
    _launching = false;
    _launchAttempted = false;
    _cancellationUncertain = false;
    _token?.cancel();
    voiceInput?.stop();
    _clearRecipientState();
    _command = '';
    _set(VoicePaymentPhase.empty);
  }

  void _clearRecipientState() {
    _matches = const [];
    _recipient = null;
    _upiId = '';
    _upiConfirmed = false;
    _acknowledged = false;
    _permanentlyDenied = false;
    _issues = const [];
    _amountMinor = null;
    _amountText = '';
    _note = '';
    _recipientQuery = '';
  }

  static String _rupeesText(int minor) {
    final whole = minor ~/ 100;
    final paise = minor % 100;
    return paise == 0 ? '$whole' : '$whole.${paise.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _disposed = true;
    _run++;
    _launchSeq++;
    _launching = false;
    _launchClassification = null;
    _launchError = null;
    _token?.cancel();
    voiceInput?.stop();
    _matches = const [];
    _recipient = null;
    super.dispose();
  }
}
