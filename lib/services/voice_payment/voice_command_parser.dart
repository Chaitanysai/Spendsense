import '../../utils/money_parser.dart';
import 'upi_payment_request.dart';

/// Largest single amount the voice flow will prepare: INR 1,00,000, the usual
/// UPI per-transaction ceiling for person-to-person payments. Anything above
/// it is refused rather than clamped.
const int maxVoicePaymentMinor = UpiPaymentRequest.maxAmountMinor;

/// Reasons a spoken command cannot be turned into a payment request. The
/// parser never repairs or guesses; every issue means "ask the user again".
enum VoiceCommandIssue {
  notPaymentCommand,
  missingAmount,
  missingRecipient,
  ambiguousAmount,
  invalidAmount,
  amountTooLarge,
  unsupportedCurrency,
  ambiguousRecipient,
  noteTooLong,
}

/// Structured outcome of parsing one utterance.
///
/// [amountMinor] is integer paise. [recipientQuery] is a contact-name search
/// string, never a phone number or UPI ID.
class VoiceCommandResult {
  const VoiceCommandResult({
    this.amountMinor,
    this.recipientQuery,
    this.note,
    this.issues = const [],
  });

  final int? amountMinor;
  final String? recipientQuery;
  final String? note;
  final List<VoiceCommandIssue> issues;

  bool get isComplete =>
      issues.isEmpty && amountMinor != null && recipientQuery != null;
}

/// Deterministic parser for commands such as
/// "Send 500 rupees to Rahul for dinner". No network, no LLM.
class VoiceCommandParser {
  const VoiceCommandParser();

  static const int maxNoteLength = UpiPaymentRequest.maxNoteLength;

  static final RegExp _verb = RegExp(
    r'^\s*(?:(?:please|hey|can you|could you)\s+)?(?:send|pay|transfer|give)\b(.*)$',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _to = RegExp(r'\bto\b', caseSensitive: false);
  static final RegExp _for = RegExp(r'\bfor\b', caseSensitive: false);
  static final RegExp _recipientPrefix = RegExp(
    r'^(?:the\s+)?(?:contact\s+)?(?:(?:named|called)\s+)?(?:my\s+)?',
    caseSensitive: false,
  );
  static final RegExp _recipientSeparator =
      RegExp(r'(?:^|\s)(?:to|for|and|or)(?:\s|$)', caseSensitive: false);
  static final RegExp _recipientShape =
      RegExp(r"^\p{L}[\p{L}\p{M}\s.'\-]*$", unicode: true);
  static final RegExp _digitToken = RegExp(r'^\d[\d,]*(?:\.\d+)?$');

  static const Map<String, int> _small = {
    'zero': 0,
    'one': 1,
    'two': 2,
    'three': 3,
    'four': 4,
    'five': 5,
    'six': 6,
    'seven': 7,
    'eight': 8,
    'nine': 9,
    'ten': 10,
    'eleven': 11,
    'twelve': 12,
    'thirteen': 13,
    'fourteen': 14,
    'fifteen': 15,
    'sixteen': 16,
    'seventeen': 17,
    'eighteen': 18,
    'nineteen': 19,
    'twenty': 20,
    'thirty': 30,
    'forty': 40,
    'fifty': 50,
    'sixty': 60,
    'seventy': 70,
    'eighty': 80,
    'ninety': 90,
  };
  static const Map<String, int> _multiplier = {
    'hundred': 100,
    'thousand': 1000,
    'lakh': 100000,
    'lakhs': 100000,
    'lac': 100000,
    'lacs': 100000,
    'crore': 10000000,
    'crores': 10000000,
  };
  static const Set<String> _rupeeWords = {
    'rupees',
    'rupee',
    'rs',
    'inr',
    'only',
  };
  static const Set<String> _foreignCurrency = {
    'dollar',
    'dollars',
    'usd',
    'euro',
    'euros',
    'eur',
    'pound',
    'pounds',
    'gbp',
    'cent',
    'cents',
    'paise',
    'paisa',
  };

  VoiceCommandResult parse(String utterance) {
    var text = utterance.trim().replaceAll(RegExp(r'[.!?]+\s*$'), '').trim();
    final verb = _verb.firstMatch(text);
    if (verb == null) {
      return const VoiceCommandResult(
          issues: [VoiceCommandIssue.notPaymentCommand]);
    }
    text = verb.group(1)!.trim();

    final toMatch = _to.firstMatch(text);
    final forMatch = _for.firstMatch(text);

    String amountText;
    String? recipientRaw;
    String? noteRaw;

    if (toMatch == null) {
      // No "to": the recipient is missing. Still look for an amount so the
      // user hears exactly what is missing.
      amountText = forMatch == null ? text : text.substring(0, forMatch.start);
      noteRaw = forMatch == null ? null : text.substring(forMatch.end);
    } else if (forMatch != null && forMatch.start > toMatch.start) {
      amountText = text.substring(0, toMatch.start);
      recipientRaw = text.substring(toMatch.end, forMatch.start);
      noteRaw = text.substring(forMatch.end);
    } else if (forMatch != null) {
      amountText = text.substring(0, forMatch.start);
      noteRaw = text.substring(forMatch.end, toMatch.start);
      recipientRaw = text.substring(toMatch.end);
    } else {
      amountText = text.substring(0, toMatch.start);
      recipientRaw = text.substring(toMatch.end);
    }

    final issues = <VoiceCommandIssue>[];

    final amount = _parseAmount(amountText, issues);

    String? recipient;
    if (recipientRaw == null || recipientRaw.trim().isEmpty) {
      issues.add(VoiceCommandIssue.missingRecipient);
    } else {
      recipient = _cleanRecipient(recipientRaw);
      if (recipient == null) {
        issues.add(VoiceCommandIssue.ambiguousRecipient);
      }
    }

    final note = _cleanNote(noteRaw);
    if (note != null && note.length > maxNoteLength) {
      issues.add(VoiceCommandIssue.noteTooLong);
    }

    return VoiceCommandResult(
      amountMinor: issues.isEmpty ? amount : null,
      recipientQuery: recipient,
      note: note,
      issues: List.unmodifiable(issues),
    );
  }

  String? _cleanRecipient(String raw) {
    var value = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    value = value.replaceFirst(_recipientPrefix, '');
    value = value.replaceAll(RegExp(r'\s+please$', caseSensitive: false), '');
    value = value.trim();
    if (value.isEmpty || value.length > 50) return null;
    // A second separator or a conjunction means more than one recipient (or a
    // garbled command). Refuse instead of searching for a made-up name.
    if (_recipientSeparator.hasMatch(value)) return null;
    if (!_recipientShape.hasMatch(value)) return null;
    return value;
  }

  String? _cleanNote(String? raw) {
    if (raw == null) return null;
    var value = raw.replaceAll(RegExp(r'[\u0000-\u001f\u007f]'), ' ');
    value = value.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (value.isEmpty) return null;
    // Never truncated here: the caller sees noteTooLong and asks again.
    return value;
  }

  /// Returns paise, or null after recording why in [issues].
  int? _parseAmount(String raw, List<VoiceCommandIssue> issues) {
    if (RegExp(r'[$€£]').hasMatch(raw)) {
      issues.add(VoiceCommandIssue.unsupportedCurrency);
      return null;
    }
    final prepared = raw.replaceAll('₹', ' ').replaceAllMapped(
        RegExp(r'\b(?:rs|inr)\.?\s*(?=\d)', caseSensitive: false), (_) => ' ');
    final tokens = prepared
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .map((t) => t.replaceAll(RegExp(r'[,.]+$'), ''))
        .where((t) => t.isNotEmpty)
        .toList();

    final values = <int>[];
    var invalid = false;
    var tooLarge = false;
    var ambiguous = false;

    var i = 0;
    while (i < tokens.length) {
      final t = tokens[i];
      if (_rupeeWords.contains(t)) {
        i++;
        continue;
      }
      if (_foreignCurrency.contains(t)) {
        issues.add(VoiceCommandIssue.unsupportedCurrency);
        return null;
      }
      if (_digitToken.hasMatch(t)) {
        final next = i + 1 < tokens.length ? tokens[i + 1] : null;
        final hasMult = next != null && _multiplier.containsKey(next);
        // Reject absurd digit counts before parsing so nothing can wrap.
        final intDigits = t
            .split('.')
            .first
            .replaceAll(',', '')
            .replaceFirst(RegExp(r'^0+'), '');
        if (intDigits.length > 10) {
          tooLarge = true;
          i += hasMult ? 2 : 1;
          continue;
        }
        try {
          var paise = parseRupeesToPaise(t);
          if (hasMult) {
            final m = _multiplier[next]!;
            // paise * m > max  <=>  paise > max ~/ m (integer maths, no wrap).
            if (paise > maxVoicePaymentMinor ~/ m) {
              tooLarge = true;
            } else {
              paise *= m;
            }
            i++;
          }
          values.add(paise);
        } on MoneyParseException {
          invalid = true;
        } on FormatException {
          invalid = true;
        }
        i++;
        continue;
      }
      if (RegExp(r'\d').hasMatch(t)) {
        invalid = true;
        i++;
        continue;
      }
      if (_isNumberWord(t) || (t == 'a' && _nextIsMultiplier(tokens, i))) {
        var j = i;
        final run = <String>[];
        while (j < tokens.length) {
          final w = tokens[j];
          if (_isNumberWord(w) || (w == 'a' && _nextIsMultiplier(tokens, j))) {
            run.add(w == 'a' ? 'one' : w);
            j++;
          } else if (w == 'and' &&
              j > i &&
              j + 1 < tokens.length &&
              _isNumberWord(tokens[j + 1])) {
            j++;
          } else {
            break;
          }
        }
        final words = _wordsToValue(run);
        if (words == null) {
          ambiguous = true;
        } else {
          values.add(words * 100);
        }
        i = j;
        continue;
      }
      i++;
    }

    if (invalid) {
      issues.add(VoiceCommandIssue.invalidAmount);
      return null;
    }
    if (ambiguous) {
      issues.add(VoiceCommandIssue.ambiguousAmount);
      return null;
    }
    if (tooLarge) {
      issues.add(VoiceCommandIssue.amountTooLarge);
      return null;
    }
    if (values.isEmpty) {
      issues.add(VoiceCommandIssue.missingAmount);
      return null;
    }
    if (values.length > 1) {
      issues.add(VoiceCommandIssue.ambiguousAmount);
      return null;
    }
    final paise = values.single;
    if (paise <= 0) {
      issues.add(VoiceCommandIssue.invalidAmount);
      return null;
    }
    if (paise > maxVoicePaymentMinor) {
      issues.add(VoiceCommandIssue.amountTooLarge);
      return null;
    }
    return paise;
  }

  bool _isNumberWord(String w) =>
      _small.containsKey(w) || _multiplier.containsKey(w);

  bool _nextIsMultiplier(List<String> tokens, int i) =>
      i + 1 < tokens.length && _multiplier.containsKey(tokens[i + 1]);

  /// Strict grammar for spoken amounts. Returns whole rupees, or null when
  /// the words do not form one unambiguous number ("two five hundred",
  /// "five twenty", "one thousand one lakh"). Scales must strictly descend
  /// (crore > lakh > thousand), so the result is bounded and cannot overflow.
  int? _wordsToValue(List<String> words) {
    var total = 0;
    var lastScale = 1 << 40;
    var group = 0; // value below 100 being built
    var kind = 0; // 0 none, 1 unit, 2 ten/teen, 3 tens, 4 tens+unit
    var hundreds = 0; // e.g. 500 once "five hundred" is read
    for (final w in words) {
      final small = _small[w];
      if (small != null) {
        if (small == 0) return null;
        if (small < 10) {
          if (kind == 0) {
            group = small;
            kind = 1;
          } else if (kind == 3) {
            group += small;
            kind = 4;
          } else {
            return null;
          }
        } else if (small < 20) {
          if (kind != 0) return null;
          group = small;
          kind = 2;
        } else {
          if (kind != 0) return null;
          group = small;
          kind = 3;
        }
        continue;
      }
      final mult = _multiplier[w]!;
      if (mult == 100) {
        if (hundreds != 0 || kind == 0) return null;
        hundreds = group * 100;
        group = 0;
        kind = 0;
      } else {
        final block = hundreds + group;
        if (block == 0 || mult >= lastScale) return null;
        total += block * mult;
        lastScale = mult;
        hundreds = 0;
        group = 0;
        kind = 0;
      }
    }
    return total + hundreds + group;
  }
}
