import 'package:flutter_test/flutter_test.dart';
import 'package:spendsense/services/voice_payment/upi_payment_request.dart';
import 'package:spendsense/services/voice_payment/voice_command_parser.dart';

void main() {
  const parser = VoiceCommandParser();

  VoiceCommandResult p(String s) => parser.parse(s);

  group('complete commands', () {
    test('send 500 rupees to Rahul for dinner', () {
      final r = p('Send 500 rupees to Rahul for dinner.');
      expect(r.isComplete, isTrue);
      expect(r.amountMinor, 50000);
      expect(r.recipientQuery, 'Rahul');
      expect(r.note, 'dinner');
    });

    test('send 500 to Rahul, no note', () {
      final r = p('Send 500 to Rahul.');
      expect(r.amountMinor, 50000);
      expect(r.recipientQuery, 'Rahul');
      expect(r.note, isNull);
    });

    test('pay 1200 rupees to Mom', () {
      final r = p('Pay 1200 rupees to Mom.');
      expect(r.amountMinor, 120000);
      expect(r.recipientQuery, 'Mom');
    });

    test('transfer 250 to Kiran for lunch', () {
      final r = p('Transfer 250 to Kiran for lunch.');
      expect(r.amountMinor, 25000);
      expect(r.recipientQuery, 'Kiran');
      expect(r.note, 'lunch');
    });

    test('the contact named Suresh', () {
      final r = p('Send 1000 rupees to the contact named Suresh.');
      expect(r.amountMinor, 100000);
      expect(r.recipientQuery, 'Suresh');
    });

    test('note before recipient', () {
      final r = p('send 500 for dinner to rahul');
      expect(r.amountMinor, 50000);
      expect(r.recipientQuery, 'rahul');
      expect(r.note, 'dinner');
    });

    test('multi-word recipient', () {
      expect(p('send 100 to Rahul Sharma').recipientQuery, 'Rahul Sharma');
    });
  });

  group('amount formats', () {
    test('rupee symbol and Rs prefix', () {
      expect(p('send ₹500 to Rahul').amountMinor, 50000);
      expect(p('send Rs.500 to Rahul').amountMinor, 50000);
      expect(p('send rs 500 to Rahul').amountMinor, 50000);
    });

    test('Indian grouping and decimals', () {
      expect(p('send 1,20,000 to Rahul').issues,
          contains(VoiceCommandIssue.amountTooLarge));
      expect(p('send 85,000 to Rahul').amountMinor, 8500000);
      expect(p('send 1,200 to Rahul').amountMinor, 120000);
      expect(p('send 500.50 to Rahul').amountMinor, 50050);
      expect(p('send 500.5 to Rahul').amountMinor, 50050);
    });

    test('spoken numbers', () {
      expect(p('send five hundred to Rahul').amountMinor, 50000);
      expect(p('send twelve hundred to Rahul').amountMinor, 120000);
      expect(p('send fifteen hundred rupees to Rahul').amountMinor, 150000);
      expect(p('send two thousand five hundred to Rahul').amountMinor, 250000);
      expect(p('send twenty five to Rahul').amountMinor, 2500);
      expect(p('send a hundred to Rahul').amountMinor, 10000);
      expect(p('send one lakh to Rahul').amountMinor, 10000000);
    });

    test('digit with multiplier', () {
      expect(p('send 5 hundred to Rahul').amountMinor, 50000);
      expect(p('send 2 thousand to Rahul').amountMinor, 200000);
      expect(p('send 1.5 thousand to Rahul').amountMinor, 150000);
    });
  });

  group('never guess', () {
    test('missing amount', () {
      final r = p('send to Rahul');
      expect(r.issues, contains(VoiceCommandIssue.missingAmount));
      expect(r.amountMinor, isNull);
      expect(r.isComplete, isFalse);
    });

    test('missing recipient', () {
      expect(p('send 500 rupees').issues,
          contains(VoiceCommandIssue.missingRecipient));
      expect(p('send 500 to').issues,
          contains(VoiceCommandIssue.missingRecipient));
    });

    test('both missing', () {
      final r = p('send money');
      expect(r.issues, containsAll([
        VoiceCommandIssue.missingAmount,
        VoiceCommandIssue.missingRecipient,
      ]));
    });

    test('two amounts are ambiguous', () {
      expect(p('send 500 or 600 to Rahul').issues,
          contains(VoiceCommandIssue.ambiguousAmount));
    });

    test('zero and over-precise amounts are invalid', () {
      expect(p('send 0 to Rahul').issues,
          contains(VoiceCommandIssue.invalidAmount));
      expect(p('send 500.555 to Rahul').issues,
          contains(VoiceCommandIssue.invalidAmount));
      expect(p('send 5x to Rahul').issues,
          contains(VoiceCommandIssue.invalidAmount));
    });

    test('amount above the single-payment ceiling is refused', () {
      expect(p('send 5 lakh to Rahul').issues,
          contains(VoiceCommandIssue.amountTooLarge));
      expect(p('send 100001 to Rahul').issues,
          contains(VoiceCommandIssue.amountTooLarge));
      expect(p('send 100000 to Rahul').amountMinor, 10000000);
    });

    test('foreign currency is not treated as rupees', () {
      expect(p('send 100 dollars to Rahul').issues,
          contains(VoiceCommandIssue.unsupportedCurrency));
      expect(p(r'send $100 to Rahul').issues,
          contains(VoiceCommandIssue.unsupportedCurrency));
    });

    test('digits in the recipient are ambiguous', () {
      final r = p('send 500 to Rahul 2');
      expect(r.issues, contains(VoiceCommandIssue.ambiguousRecipient));
      expect(r.isComplete, isFalse);
    });

    test('not a payment command', () {
      expect(p('what is my balance').issues,
          [VoiceCommandIssue.notPaymentCommand]);
      expect(p('').issues, [VoiceCommandIssue.notPaymentCommand]);
    });
  });

  group('overflow is rejected before the limit check', () {
    test('digit with multiplier that would wrap int64', () {
      // 28999941890838049 crore x 100 paise wraps to 2560 paise in 64-bit.
      final r = p('send 28999941890838049 crore to Rahul');
      expect(r.issues, contains(VoiceCommandIssue.amountTooLarge));
      expect(r.amountMinor, isNull);
      expect(r.isComplete, isFalse);
    });

    test('huge plain digit strings do not throw', () {
      for (final s in [
        'send 99999999999999999999999 to Rahul',
        'send 99999999999999999999999 crore to Rahul',
        'send 9,99,99,99,99,99,99,99,999 to Rahul',
      ]) {
        final r = p(s);
        expect(r.isComplete, isFalse, reason: s);
        expect(r.amountMinor, isNull, reason: s);
        expect(r.issues, isNotEmpty, reason: s);
      }
    });

    test('repeated multiplier words cannot overflow', () {
      final r = p('send one ${'crore ' * 40}to Rahul');
      expect(r.isComplete, isFalse);
      expect(r.amountMinor, isNull);
    });
  });

  group('ambiguous spoken number sequences', () {
    test('are rejected rather than summed', () {
      for (final s in [
        'send two five hundred to Rahul',
        'send five twenty to Rahul',
        'send twenty thirty to Rahul',
        'send twenty ten to Rahul',
        'send hundred hundred to Rahul',
        'send one thousand one lakh to Rahul',
        'send one thousand thousand to Rahul',
        'send zero five to Rahul',
      ]) {
        final r = p(s);
        expect(r.issues, contains(VoiceCommandIssue.ambiguousAmount),
            reason: s);
        expect(r.amountMinor, isNull, reason: s);
      }
    });

    test('well-formed spoken amounts still parse', () {
      expect(p('send one hundred and fifty to Rahul').amountMinor, 15000);
      expect(p('send two thousand five hundred to Rahul').amountMinor, 250000);
      expect(p('send twenty five to Rahul').amountMinor, 2500);
      expect(p('send ninety nine thousand to Rahul').amountMinor, 9900000);
      expect(p('send a thousand to Rahul').amountMinor, 100000);
    });
  });

  group('multiple separators', () {
    test('a second "to" makes the recipient ambiguous', () {
      final r = p('send 500 to Rahul to Priya');
      expect(r.issues, contains(VoiceCommandIssue.ambiguousRecipient));
      expect(r.isComplete, isFalse);
    });

    test('two recipients joined by and/or are ambiguous', () {
      for (final s in [
        'send 500 to Rahul and Priya',
        'send 500 to Rahul or Priya',
      ]) {
        expect(p(s).issues, contains(VoiceCommandIssue.ambiguousRecipient),
            reason: s);
      }
    });

    test('a repeated "for" leaves the recipient ambiguous', () {
      final r = p('send 500 for dinner to Rahul for lunch');
      expect(r.issues, contains(VoiceCommandIssue.ambiguousRecipient));
    });
  });

  group('note length', () {
    test('a note of exactly 50 characters is kept', () {
      final r = p('send 500 to Rahul for ${'a' * 50}');
      expect(r.isComplete, isTrue);
      expect(r.note!.length, 50);
    });

    test('a longer note is refused, never silently truncated', () {
      final r = p('send 500 to Rahul for ${'a' * 80}');
      expect(r.issues, contains(VoiceCommandIssue.noteTooLong));
      expect(r.isComplete, isFalse);
    });

    test('parser and request agree on the limit', () {
      expect(VoiceCommandParser.maxNoteLength, UpiPaymentRequest.maxNoteLength);
      expect(maxVoicePaymentMinor, UpiPaymentRequest.maxAmountMinor);
    });
  });
}
