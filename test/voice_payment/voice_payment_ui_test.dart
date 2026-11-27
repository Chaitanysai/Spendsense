import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsense/screens/voice_payment_screen.dart';
import 'package:spendsense/widgets/app_button.dart';
import 'package:spendsense/services/voice_payment/contacts_bridge.dart';
import 'package:spendsense/services/voice_payment/contact_models.dart';
import 'package:spendsense/services/voice_payment/upi_intent_bridge.dart';
import 'package:spendsense/services/voice_payment/voice_payment_controller.dart';

class _Perms implements ContactsPermissionGateway {
  _Perms(this.initial, {ContactsPermission? afterRequest})
      : afterRequest = afterRequest ?? initial;
  final ContactsPermission initial;
  final ContactsPermission afterRequest;
  int settingsCalls = 0;
  @override
  Future<ContactsPermission> status() async => initial;
  @override
  Future<ContactsPermission> request() async => afterRequest;
  @override
  Future<void> openSettings() async => settingsCalls++;
}

class _Voice implements VoiceInputSource {
  _Voice(this.text);
  final String? text;
  @override
  Future<String?> listen() async => text;
  @override
  void stop() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(ContactsBridge.channelName);
  const upiChannel = MethodChannel(UpiIntentBridge.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  var channelCalls = 0;
  final upiCalls = <MethodCall>[];

  Map<String, Object?> contact(String id, String name, String number) => {
        'id': id,
        'name': name,
        'phones': [
          {'number': number, 'label': 'mobile'}
        ],
      };

  void mockContacts(List<Map<String, Object?>> result) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      channelCalls++;
      return result;
    });
  }

  /// Registers an answer for the UPI channel. Without this the channel has no
  /// handler, which the bridge reports as unavailable.
  void mockUpi({
    Map<String, Object?>? result,
    PlatformException? error,
    Future<void>? gate,
  }) {
    messenger.setMockMethodCallHandler(upiChannel, (call) async {
      upiCalls.add(call);
      if (gate != null) await gate;
      if (error != null) throw error;
      return result ?? <String, Object?>{'launched': true};
    });
  }

  setUp(() {
    channelCalls = 0;
    upiCalls.clear();
    // Default: the channel is not implemented on this platform. A mocked
    // handler that throws becomes a MissingPluginException on the Dart side.
    messenger.setMockMethodCallHandler(upiChannel, (call) async {
      throw MissingPluginException('no spendsense/upi channel');
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(upiChannel, null);
  });

  Future<void> open(
    WidgetTester tester, {
    ContactsPermission permission = ContactsPermission.granted,
    VoiceInputSource? voice,
  }) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: VoicePaymentScreen(
        contacts:
            ContactsBridge(channel: channel, permissions: _Perms(permission)),
        voiceInput: voice,
      ),
    ));
  }

  Future<void> say(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const Key('vp_command')), text);
    await tester.tap(find.text('Find recipient'));
    await tester.pumpAndSettle();
  }

  Future<void> pickRahul(WidgetTester tester) async {
    mockContacts([contact('1', 'Rahul Sharma', '9876543210')]);
    await say(tester, 'send 500 to Rahul for lunch');
    await tester.tap(find.byKey(const Key('vp_contact_1')));
    await tester.pumpAndSettle();
  }

  Future<void> enterUpi(WidgetTester tester, String v) async {
    await tester.enterText(find.byKey(const Key('vp_upi')), v);
    await tester.pumpAndSettle();
  }

  bool confirmEnabled(WidgetTester tester) {
    final btn = find.widgetWithText(AppPrimaryButton, 'Confirm details');
    return tester.widget<AppPrimaryButton>(btn).onPressed != null;
  }

  group('entry and parsing', () {
    testWidgets('empty state offers one next step and no mic without a source',
        (tester) async {
      await open(tester);
      expect(find.text('Say or type a payment'), findsOneWidget);
      expect(find.text('Speak instead'), findsNothing);
      expect(find.textContaining('No payment is started'), findsOneWidget);
    });

    testWidgets('mic action appears when a voice source is injected',
        (tester) async {
      mockContacts([contact('1', 'Rahul Sharma', '9876543210')]);
      await open(tester, voice: _Voice('send 200 to Rahul'));
      await tester.tap(find.text('Speak instead'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('vp_recognized')), findsOneWidget);
      expect(find.byKey(const Key('vp_contact_1')), findsOneWidget);
    });

    testWidgets('valid command shows the recognised text and a contact list',
        (tester) async {
      mockContacts([contact('1', 'Rahul Sharma', '9876543210')]);
      await open(tester);
      await say(tester, 'send 500 to Rahul for lunch');
      expect(find.text('"send 500 to Rahul for lunch"'), findsOneWidget);
      expect(find.byKey(const Key('vp_contact_1')), findsOneWidget);
      // Phone numbers are masked in the list.
      expect(find.text('•••• 3210'), findsOneWidget);
      expect(find.textContaining('9876543210'), findsNothing);
    });

    testWidgets('invalid amount is rejected without a contact lookup',
        (tester) async {
      mockContacts([]);
      await open(tester);
      await say(tester, 'send 500000 to Rahul');
      expect(find.text("That command can't be used"), findsOneWidget);
      expect(find.textContaining('limit'), findsWidgets);
      expect(channelCalls, 0);
    });

    testWidgets('missing recipient is rejected without a contact lookup',
        (tester) async {
      mockContacts([]);
      await open(tester);
      await say(tester, 'send 500');
      expect(find.text("That command can't be used"), findsOneWidget);
      expect(find.textContaining('who to pay'), findsOneWidget);
      expect(channelCalls, 0);
    });
  });

  group('contact lookup outcomes', () {
    testWidgets('multiple matches require an explicit choice', (tester) async {
      mockContacts([
        contact('1', 'Rahul Sharma', '9876543210'),
        contact('2', 'Rahul Verma', '9123456789'),
      ]);
      await open(tester);
      await say(tester, 'send 500 to Rahul');
      expect(find.byKey(const Key('vp_contact_1')), findsOneWidget);
      expect(find.byKey(const Key('vp_contact_2')), findsOneWidget);
      expect(find.textContaining('Nothing is chosen for you'), findsOneWidget);
      expect(find.byKey(const Key('vp_summary')), findsNothing);
    });

    testWidgets('a single match is still not auto-selected', (tester) async {
      mockContacts([contact('1', 'Rahul Sharma', '9876543210')]);
      await open(tester);
      await say(tester, 'send 500 to Rahul');
      expect(find.byKey(const Key('vp_summary')), findsNothing);
      expect(find.byKey(const Key('vp_contact_1')), findsOneWidget);
    });

    testWidgets('selecting a contact opens the summary with that contact',
        (tester) async {
      mockContacts([
        contact('1', 'Rahul Sharma', '9876543210'),
        contact('2', 'Rahul Verma', '9123456789'),
      ]);
      await open(tester);
      await say(tester, 'send 500 to Rahul');
      await tester.tap(find.byKey(const Key('vp_contact_2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('vp_summary')), findsOneWidget);
      expect(
          tester.widget<Text>(find.byKey(const Key('vp_recipient_name'))).data,
          'Rahul Verma');
      expect(find.text('Phone •••• 6789'), findsOneWidget);
    });

    testWidgets('no match offers the typed name or editing', (tester) async {
      mockContacts([]);
      await open(tester);
      await say(tester, 'send 500 to Zed');
      expect(find.text('No contact named "Zed"'), findsOneWidget);
      await tester.tap(find.text('Use "Zed"'));
      await tester.pumpAndSettle();
      expect(find.text('Typed name, not from your contacts'), findsOneWidget);
      expect(find.byKey(const Key('vp_upi')), findsOneWidget);
    });

    testWidgets('permission denied explains and offers a way forward',
        (tester) async {
      mockContacts([]);
      await open(tester, permission: ContactsPermission.denied);
      await say(tester, 'send 500 to Rahul');
      expect(find.text('Contacts access is off'), findsOneWidget);
      expect(find.text('Allow contacts'), findsOneWidget);
      expect(find.text('Use name only'), findsOneWidget);
      expect(channelCalls, 0);
    });

    testWidgets('permanently denied sends the user to settings',
        (tester) async {
      mockContacts([]);
      await open(tester, permission: ContactsPermission.permanentlyDenied);
      await say(tester, 'send 500 to Rahul');
      expect(find.text('Open settings'), findsOneWidget);
      expect(find.text('Allow contacts'), findsNothing);
    });
  });

  group('phone number masking', () {
    testWidgets('contact results show only the masked number', (tester) async {
      await open(tester);
      mockContacts([contact('1', 'Rahul Sharma', '9876543210')]);
      await say(tester, 'send 500 to Rahul for lunch');

      expect(find.text('•••• 3210'), findsOneWidget);
      expect(find.textContaining('9876543210'), findsNothing);
    });

    testWidgets('recipient details never show the full number', (tester) async {
      await open(tester);
      await pickRahul(tester);

      final phone =
          tester.widget<Text>(find.byKey(const Key('vp_recipient_phone')));
      expect(phone.data, 'Phone •••• 3210');
      expect(find.textContaining('9876543210'), findsNothing);
    });

    testWidgets('payment review never shows the full number', (tester) async {
      await open(tester);
      await pickRahul(tester);
      final summary = find.byKey(const Key('vp_summary'));

      expect(
        find.descendant(of: summary, matching: find.text('•••• 3210')),
        findsOneWidget,
      );
      expect(
        find.descendant(
            of: summary, matching: find.textContaining('9876543210')),
        findsNothing,
      );
    });

    testWidgets('masking holds for Indian and international formats',
        (tester) async {
      for (final raw in <String>[
        '9876543210',
        '09876543210',
        '+919876543210',
        '98765 43210',
        '+14155552671',
      ]) {
        await open(tester);
        mockContacts([contact('1', 'Rahul Sharma', raw)]);
        await say(tester, 'send 500 to Rahul for lunch');
        await tester.tap(find.byKey(const Key('vp_contact_1')));
        await tester.pumpAndSettle();

        final normalized = normalizePhoneNumber(raw)!;
        final masked = '•••• ${normalized.substring(normalized.length - 4)}';
        expect(find.text(masked), findsWidgets, reason: 'raw=$raw');
        expect(find.textContaining(normalized), findsNothing,
            reason: 'raw=$raw');
      }
    });
  });

  group('details and UPI ID', () {
    testWidgets('summary starts blocked and lists what is missing',
        (tester) async {
      await open(tester);
      await pickRahul(tester);
      expect(find.byKey(const Key('vp_upi_status_none')), findsOneWidget);
      expect(find.text('• Enter and confirm the UPI ID.'), findsOneWidget);
      expect(confirmEnabled(tester), isFalse);
    });

    testWidgets('a phone number never fills the UPI ID', (tester) async {
      await open(tester);
      await pickRahul(tester);
      final field = tester.widget<TextField>(find.byKey(const Key('vp_upi')));
      expect(field.controller!.text, isEmpty);
    });

    testWidgets('invalid UPI ID shows an error and cannot be confirmed',
        (tester) async {
      await open(tester);
      await pickRahul(tester);
      await enterUpi(tester, '9876543210');
      expect(
          find.byKey(const Key('vp_upi_status_invalidFormat')), findsOneWidget);
      expect(find.textContaining('not a valid UPI ID'), findsOneWidget);
      expect(find.text('Confirm this UPI ID is correct'), findsNothing);
    });

    testWidgets('valid UPI ID is unverified until the user confirms it',
        (tester) async {
      await open(tester);
      await pickRahul(tester);
      await enterUpi(tester, 'rahul@okbank');
      expect(
          find.byKey(const Key('vp_upi_status_unconfirmed')), findsOneWidget);
      expect(find.textContaining('Unverified'), findsWidgets);
      await tester.tap(find.text('Confirm this UPI ID is correct'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('vp_upi_status_confirmedByUser')),
          findsOneWidget);
      expect(find.textContaining('Not verified by a bank'), findsOneWidget);
    });

    testWidgets('editing a confirmed UPI ID drops the confirmation',
        (tester) async {
      await open(tester);
      await pickRahul(tester);
      await enterUpi(tester, 'rahul@okbank');
      await tester.tap(find.text('Confirm this UPI ID is correct'));
      await tester.pumpAndSettle();
      await enterUpi(tester, 'rahul@okbank2');
      expect(
          find.byKey(const Key('vp_upi_status_unconfirmed')), findsOneWidget);
    });

    testWidgets('amount and note come from the command and can be edited',
        (tester) async {
      await open(tester);
      await pickRahul(tester);
      expect(
          tester
              .widget<TextField>(find.byKey(const Key('vp_amount')))
              .controller!
              .text,
          '500');
      expect(
          tester
              .widget<TextField>(find.byKey(const Key('vp_note')))
              .controller!
              .text,
          'lunch');

      await tester.enterText(find.byKey(const Key('vp_amount')), '249.50');
      await tester.enterText(find.byKey(const Key('vp_note')), 'dinner');
      await tester.pumpAndSettle();
      expect(find.text('Amount'), findsWidgets);
      expect(find.textContaining('249.50'), findsWidgets);
      expect(find.text('dinner'), findsWidgets);
    });

    testWidgets('invalid edited amount and over-long note block confirmation',
        (tester) async {
      await open(tester);
      await pickRahul(tester);
      await tester.enterText(find.byKey(const Key('vp_amount')), '0');
      await tester.enterText(find.byKey(const Key('vp_note')), 'x' * 60);
      await tester.pumpAndSettle();
      expect(find.text('The amount must be more than zero.'), findsWidgets);
      expect(find.text('Keep the note to 50 characters.'), findsWidgets);
      expect(confirmEnabled(tester), isFalse);
    });

    testWidgets('changing the recipient does not carry over a confirmed ID',
        (tester) async {
      mockContacts([
        contact('1', 'Rahul Sharma', '9876543210'),
        contact('2', 'Rahul Verma', '9123456789'),
      ]);
      await open(tester);
      await say(tester, 'send 500 to Rahul');
      await tester.tap(find.byKey(const Key('vp_contact_1')));
      await tester.pumpAndSettle();
      await enterUpi(tester, 'rahul@okbank');
      await tester.tap(find.text('Confirm this UPI ID is correct'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Change recipient'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('vp_contact_2')));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const Key('vp_upi_status_confirmedByUser')), findsNothing);
      expect(
          find.byKey(const Key('vp_upi_status_unconfirmed')), findsOneWidget);
    });
  });

  group('confirmation and cancellation', () {
    testWidgets('incomplete details cannot be confirmed', (tester) async {
      await open(tester);
      await pickRahul(tester);
      await tester.tap(find.text('Confirm details'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Details confirmed'), findsNothing);
      // Even with a confirmed ID, the acknowledgement is still required.
      await enterUpi(tester, 'rahul@okbank');
      await tester.tap(find.text('Confirm this UPI ID is correct'));
      await tester.pumpAndSettle();
      expect(confirmEnabled(tester), isFalse);
    });

    testWidgets('complete details confirm without claiming a payment',
        (tester) async {
      await open(tester);
      await pickRahul(tester);
      await enterUpi(tester, 'rahul@okbank');
      await tester.tap(find.text('Confirm this UPI ID is correct'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('vp_ack')));
      await tester.pumpAndSettle();
      expect(confirmEnabled(tester), isTrue);
      await tester.tap(find.text('Confirm details'));
      await tester.pumpAndSettle();
      expect(find.text('Details confirmed'), findsOneWidget);
      expect(
          find.textContaining('No payment has been started'), findsOneWidget);
      expect(find.textContaining('rahul@okbank'), findsOneWidget);
      expect(
          find.textContaining(
              RegExp('payment (sent|made|successful)', caseSensitive: false)),
          findsNothing);
    });

    testWidgets('editing after acknowledging clears the acknowledgement',
        (tester) async {
      await open(tester);
      await pickRahul(tester);
      await enterUpi(tester, 'rahul@okbank');
      await tester.tap(find.text('Confirm this UPI ID is correct'));
      await tester.tap(find.byKey(const Key('vp_ack')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('vp_amount')), '600');
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<CheckboxListTile>(find.byKey(const Key('vp_ack')))
              .value,
          isFalse);
      expect(confirmEnabled(tester), isFalse);
    });

    testWidgets('cancel discards contact data and offers a fresh start',
        (tester) async {
      await open(tester);
      await pickRahul(tester);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(find.text('Cancelled'), findsOneWidget);
      expect(find.byKey(const Key('vp_summary')), findsNothing);
      expect(find.textContaining('Rahul Sharma'), findsNothing);
      await tester.tap(find.text('Start over'));
      await tester.pumpAndSettle();
      expect(find.text('Say or type a payment'), findsOneWidget);
    });
  });

  group('UPI launch', () {
    /// Everything up to, but not including, the final confirmation.
    Future<void> readyToConfirm(WidgetTester tester) async {
      await pickRahul(tester);
      await enterUpi(tester, 'rahul@okbank');
      await tester.tap(find.text('Confirm this UPI ID is correct'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('vp_ack')));
      await tester.pumpAndSettle();
    }

    Future<void> launch(WidgetTester tester) async {
      await tester.tap(find.text('Confirm details'));
      await tester.pumpAndSettle();
    }

    testWidgets('nothing is launched before the details are confirmed',
        (tester) async {
      mockUpi();
      await open(tester);
      await readyToConfirm(tester);
      expect(upiCalls, isEmpty);

      await launch(tester);
      expect(upiCalls.single.method, 'launchPayment');
    });

    testWidgets('a missing UPI ID prevents any launch', (tester) async {
      mockUpi();
      await open(tester);
      await pickRahul(tester);
      await tester.tap(find.byKey(const Key('vp_ack')));
      await tester.pumpAndSettle();
      expect(confirmEnabled(tester), isFalse);

      await tester.tap(find.text('Confirm details'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Details confirmed'), findsNothing);
      expect(upiCalls, isEmpty);
    });

    testWidgets('cancelling before confirming never launches', (tester) async {
      mockUpi();
      await open(tester);
      await readyToConfirm(tester);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();

      expect(find.text('Cancelled'), findsOneWidget);
      expect(upiCalls, isEmpty);
    });

    testWidgets('the launch carries a valid upi://pay URI from the details',
        (tester) async {
      mockUpi();
      await open(tester);
      await readyToConfirm(tester);
      await launch(tester);

      final uri = (upiCalls.single.arguments as Map)['uri'] as String;
      expect(uri, startsWith('upi://pay?'));
      expect(uri, contains('pa=rahul@okbank'));
      expect(uri, contains('pn=Rahul%20Sharma'));
      expect(uri, contains('am=500.00'));
      expect(uri, contains('cu=INR'));
      expect(uri, contains('tn=lunch'));
      final tr = RegExp(r'[?&]tr=([^&]+)').firstMatch(uri)!.group(1)!;
      expect(tr, hasLength(24));
      expect(tr, matches(RegExp(r'^[A-Za-z0-9]{8,35}$')));
      expect(
          (upiCalls.single.arguments as Map).containsKey('package'), isFalse);
    });

    testWidgets('a reported success is only awaited, never claimed as paid',
        (tester) async {
      mockUpi(result: <String, Object?>{
        'launched': true,
        'resultCode': -1,
        'status': 'success',
      });
      await open(tester);
      await readyToConfirm(tester);
      await launch(tester);

      expect(find.textContaining('Awaiting bank confirmation'), findsOneWidget);
      expect(
          find.textContaining(
              RegExp('payment (sent|made|settled)', caseSensitive: false)),
          findsNothing);
    });

    testWidgets('a closed app reads as cancelled, not as success',
        (tester) async {
      mockUpi(result: <String, Object?>{'launched': true, 'resultCode': 0});
      await open(tester);
      await readyToConfirm(tester);
      await launch(tester);

      expect(find.textContaining('closed without a result'), findsOneWidget);
      expect(find.textContaining('reported success'), findsNothing);
    });

    testWidgets('an ambiguous answer stays unknown', (tester) async {
      // Launched, but the app returned neither a result code nor a status.
      mockUpi(result: <String, Object?>{'launched': true});
      await open(tester);
      await readyToConfirm(tester);
      await launch(tester);

      expect(find.textContaining('did not report a result'), findsOneWidget);
      expect(find.textContaining('Awaiting bank confirmation'), findsNothing);
    });

    testWidgets('a launch failure is shown safely without a crash',
        (tester) async {
      mockUpi(
          error: PlatformException(code: 'no_app', message: 'raw vendor text'));
      await open(tester);
      await readyToConfirm(tester);
      await launch(tester);

      expect(find.text('Details confirmed'), findsOneWidget);
      expect(find.textContaining('No UPI app is installed'), findsOneWidget);
      expect(
          find.textContaining('No payment has been started'), findsOneWidget);
      expect(find.textContaining('raw vendor text'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a platform without the UPI channel reports unavailability',
        (tester) async {
      // The default handler in setUp throws MissingPluginException.
      await open(tester);
      await readyToConfirm(tester);
      await launch(tester);

      expect(
          find.textContaining('not available on this device'), findsOneWidget);
      expect(
          find.textContaining('No payment has been started'), findsOneWidget);
    });

    testWidgets('only the launch is called: no transaction is written',
        (tester) async {
      mockUpi();
      await open(tester);
      await readyToConfirm(tester);
      await launch(tester);

      expect(upiCalls, hasLength(1));
      expect(upiCalls.single.method, 'launchPayment');
      expect(
          upiCalls.where(
              (call) => call.method.toLowerCase().contains('transaction')),
          isEmpty);
      // The contacts channel only served the lookup.
      expect(channelCalls, 1);
    });

    test('editing after confirmation drops the confirmation and the old result',
        () async {
      mockUpi();
      final c = VoicePaymentController(
        contacts: ContactsBridge(
            channel: channel, permissions: _Perms(ContactsPermission.granted)),
        upi: UpiIntentBridge(channel: upiChannel),
      );
      addTearDown(c.dispose);
      mockContacts([contact('1', 'Rahul Sharma', '9876543210')]);
      await c.submit('send 500 to Rahul for lunch');
      c.selectContact(c.matches.single);
      c.setUpiId('rahul@okbank');
      c.confirmUpiId();
      c.setAcknowledged(true);

      expect(c.confirm(), isTrue);
      await c.launchPayment();
      expect(c.launchClassification, isNotNull);

      c.setAmountText('600');
      expect(c.phase, VoicePaymentPhase.details);
      expect(c.canConfirm, isFalse);
      expect(c.launchClassification, isNull);
      expect(c.launchError, isNull);
    });

    test('a result that arrives after cancel is not applied', () async {
      final gate = Completer<void>();
      mockUpi(gate: gate.future);
      final c = VoicePaymentController(
        contacts: ContactsBridge(
            channel: channel, permissions: _Perms(ContactsPermission.granted)),
        upi: UpiIntentBridge(channel: upiChannel),
      );
      addTearDown(c.dispose);
      mockContacts([contact('1', 'Rahul Sharma', '9876543210')]);
      await c.submit('send 500 to Rahul for lunch');
      c.selectContact(c.matches.single);
      c.setUpiId('rahul@okbank');
      c.confirmUpiId();
      c.setAcknowledged(true);
      c.confirm();

      final pending = c.launchPayment();
      expect(c.isLaunching, isTrue);
      c.cancel();
      expect(c.phase, VoicePaymentPhase.cancelled);

      gate.complete();
      await pending;
      expect(c.phase, VoicePaymentPhase.cancelled);
      expect(c.launchClassification, isNull);
      expect(c.isLaunching, isFalse);
      expect(c.cancellationUncertain, isTrue);
    });

    testWidgets('a lost result after launch stays uncertain, never "nothing sent"',
        (tester) async {
      mockUpi(
          error: PlatformException(code: 'launch_failed', message: 'raw text'));
      await open(tester);
      await readyToConfirm(tester);
      await launch(tester);

      expect(find.textContaining('Check your bank'), findsOneWidget);
      expect(find.textContaining('No payment has been started by SpendSense'),
          findsNothing);
    });

    test('a second launch mints a fresh reference', () async {
      mockUpi();
      final c = VoicePaymentController(
        contacts: ContactsBridge(
            channel: channel, permissions: _Perms(ContactsPermission.granted)),
        upi: UpiIntentBridge(channel: upiChannel),
      );
      addTearDown(c.dispose);
      mockContacts([contact('1', 'Rahul Sharma', '9876543210')]);
      await c.submit('send 500 to Rahul for lunch');
      c.selectContact(c.matches.single);
      c.setUpiId('rahul@okbank');
      c.confirmUpiId();
      c.setAcknowledged(true);
      c.confirm();

      await c.launchPayment();
      await c.launchPayment();
      expect(upiCalls, hasLength(2));
      final first = (upiCalls[0].arguments as Map)['uri'] as String;
      final second = (upiCalls[1].arguments as Map)['uri'] as String;
      expect(first, isNot(second));
    });

    test('without a bridge the launch reports a safe error', () async {
      final c = VoicePaymentController(
        contacts: ContactsBridge(
            channel: channel, permissions: _Perms(ContactsPermission.granted)),
      );
      addTearDown(c.dispose);
      mockContacts([contact('1', 'Rahul Sharma', '9876543210')]);
      await c.submit('send 500 to Rahul for lunch');
      c.selectContact(c.matches.single);
      c.setUpiId('rahul@okbank');
      c.confirmUpiId();
      c.setAcknowledged(true);
      c.confirm();

      await c.launchPayment();
      expect(c.launchError, 'UPI launch is not available on this device.');
      expect(c.isLaunching, isFalse);
      expect(upiCalls, isEmpty);
    });
  });

  testWidgets('layout survives text scale 1.3 without overflow',
      (tester) async {
    mockContacts([contact('1', 'Rahul Sharma', '9876543210')]);
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      builder: (c, child) => MediaQuery(
        data:
            MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.3)),
        child: child!,
      ),
      home: VoicePaymentScreen(
        contacts: ContactsBridge(
            channel: channel, permissions: _Perms(ContactsPermission.granted)),
      ),
    ));
    await say(tester, 'send 500 to Rahul for lunch');
    var e = tester.takeException();
    expect(e, isNull, reason: 'selection list: $e');
    await tester.ensureVisible(find.byKey(const Key('vp_contact_1')));
    await tester.tap(find.byKey(const Key('vp_contact_1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('vp_summary')), findsOneWidget);
    e = tester.takeException();
    expect(e, isNull, reason: 'summary: $e');
  });
}
