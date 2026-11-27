import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsense/services/voice_payment/upi_intent_bridge.dart';
import 'package:spendsense/services/voice_payment/upi_result_classifier.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(UpiIntentBridge.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  Object? Function(MethodCall call) responder =
      (call) => <String, Object?>{'launched': true};

  setUp(() {
    calls.clear();
    responder = (call) => <String, Object?>{'launched': true};
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return responder(call);
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  group('listUpiApps', () {
    test('parses package and label, skipping unusable entries', () async {
      responder = (call) => <Object?>[
            {'package': 'com.one.upi', 'label': 'One UPI'},
            {'package': 'com.two.upi'},
            {'label': 'No package'},
            'junk',
            {'package': '   ', 'label': 'Blank'},
          ];
      final apps = await UpiIntentBridge(channel: channel).listUpiApps();
      expect(calls.single.method, 'listUpiApps');
      expect(apps.map((a) => a.package), ['com.one.upi', 'com.two.upi']);
      expect(apps.first.label, 'One UPI');
      // The label falls back to the package when it is missing.
      expect(apps.last.label, 'com.two.upi');
    });

    test('returns an empty list rather than throwing', () async {
      responder = (call) => throw PlatformException(code: 'boom', message: 'x');
      expect(await UpiIntentBridge(channel: channel).listUpiApps(), isEmpty);
    });
  });

  group('launchPayment', () {
    test('passes the uri and chosen package', () async {
      await UpiIntentBridge(channel: channel).launchPayment(
          uri: 'upi://pay?pa=a@b&am=1.00', package: 'com.one.upi');
      final args = calls.single.arguments as Map;
      expect(calls.single.method, 'launchPayment');
      expect(args['uri'], 'upi://pay?pa=a@b&am=1.00');
      expect(args['package'], 'com.one.upi');
    });

    test('omits the package when none is given', () async {
      await UpiIntentBridge(channel: channel)
          .launchPayment(uri: 'upi://pay?pa=a@b');
      final args = calls.single.arguments as Map;
      expect(args.containsKey('package'), isFalse);
    });

    test('maps a full success result without inventing fields', () async {
      responder = (call) => <String, Object?>{
            'launched': true,
            'resultCode': -1,
            'response': 'txnRef=SS12345678&Status=SUCCESS',
            'status': 'SUCCESS',
            'txnRef': 'SS12345678',
            'responseCode': '00',
          };
      final result = await UpiIntentBridge(channel: channel)
          .launchPayment(uri: 'upi://pay?pa=a@b');

      expect(result.launched, isTrue);
      expect(result.errorCode, isNull);
      expect(result.failed, isFalse);
      expect(result.resultCode, -1);
      expect(result.status, 'SUCCESS');
      expect(result.txnRef, 'SS12345678');
      expect(result.responseCode, '00');
      expect(result.response, contains('Status=SUCCESS'));
    });

    test('tolerates a bare launched flag', () async {
      final result = await UpiIntentBridge(channel: channel)
          .launchPayment(uri: 'upi://pay?pa=a@b');
      expect(result.launched, isTrue);
      expect(result.resultCode, isNull);
      expect(result.status, isNull);
      expect(result.txnRef, isNull);
    });

    for (final code in <String>[
      'invalid_uri',
      'no_app',
      'package_not_allowed',
      'launch_failed',
    ]) {
      test('passes through the $code error code', () async {
        responder = (call) =>
            throw PlatformException(code: code, message: 'raw $code $call');
        final result = await UpiIntentBridge(channel: channel)
            .launchPayment(uri: 'upi://pay?pa=a@b');

        expect(result.launched, isFalse);
        expect(result.failed, isTrue);
        expect(result.errorCode, code);
        expect(result.errorText, isNotEmpty);
        // The raw platform message is never used as the UI text.
        expect(result.errorText, isNot(contains('raw')));
      });
    }

    test('maps an unknown error code to launch_failed', () async {
      responder = (call) => throw PlatformException(code: 'vendor_thing');
      final result = await UpiIntentBridge(channel: channel)
          .launchPayment(uri: 'upi://pay?pa=a@b');
      expect(result.errorCode, 'launch_failed');
    });

    test('treats a missing platform implementation as unavailable', () async {
      messenger.setMockMethodCallHandler(channel, null);
      final result = await UpiIntentBridge(channel: channel)
          .launchPayment(uri: 'upi://pay?pa=a@b');
      expect(result.launched, isFalse);
      expect(result.errorCode, 'unavailable');
    });

    test('treats a non-map answer as a failure', () async {
      responder = (call) => 'nonsense';
      final result = await UpiIntentBridge(channel: channel)
          .launchPayment(uri: 'upi://pay?pa=a@b');
      expect(result.launched, isFalse);
      expect(result.errorCode, 'launch_failed');
    });
  });

  group('toOutcome', () {
    test('carries every raw field to the classifier', () {
      const result = UpiLaunchResult(
        launched: true,
        resultCode: 0,
        response: 'Status=SUCCESS',
        status: 'SUCCESS',
        txnRef: 'SS1',
        responseCode: '00',
      );
      final outcome = result.toOutcome();
      expect(outcome.launched, isTrue);
      expect(outcome.resultCode, 0);
      expect(outcome.response, 'Status=SUCCESS');
      expect(outcome.status, 'SUCCESS');
      expect(outcome.txnRef, 'SS1');
      expect(outcome.responseCode, '00');
    });

    test('a failure outcome classifies as not launched', () {
      const result = UpiLaunchResult(launched: false, errorCode: 'no_app');
      final classification = const UpiResultClassifier()
          .classify(result.toOutcome(), expectedRef: 'SS12345678');
      expect(classification.status, UpiPaymentStatus.failure);
      expect(classification.reason, contains('No UPI app could be opened'));
    });
  });
}
