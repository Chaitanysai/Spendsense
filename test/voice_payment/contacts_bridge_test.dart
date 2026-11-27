import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsense/services/voice_payment/contact_models.dart';
import 'package:spendsense/services/voice_payment/contacts_bridge.dart';

class FakePermissions implements ContactsPermissionGateway {
  FakePermissions(this.initial, {ContactsPermission? afterRequest})
      : afterRequest = afterRequest ?? initial;

  final ContactsPermission initial;
  final ContactsPermission afterRequest;
  int requestCalls = 0;
  int settingsCalls = 0;

  @override
  Future<ContactsPermission> status() async => initial;

  @override
  Future<ContactsPermission> request() async {
    requestCalls++;
    return afterRequest;
  }

  @override
  Future<void> openSettings() async => settingsCalls++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(ContactsBridge.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  final calls = <MethodCall>[];

  void mockChannel(Future<Object?> Function(MethodCall) handler) {
    messenger.setMockMethodCallHandler(channel, (call) {
      calls.add(call);
      return handler(call);
    });
  }

  setUp(calls.clear);
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  ContactsBridge bridge(FakePermissions p) =>
      ContactsBridge(channel: channel, permissions: p);

  Map<String, Object?> contact(String id, String name, List<String> numbers) =>
      {
        'id': id,
        'name': name,
        'phones': [
          for (final n in numbers) {'number': n, 'label': 'mobile'}
        ],
      };

  group('permission', () {
    test('already granted: no prompt, channel is queried', () async {
      final perms = FakePermissions(ContactsPermission.granted);
      mockChannel((_) async => [
            contact('1', 'Rahul Sharma', ['98765 43210'])
          ]);
      final r = await bridge(perms).search('Rahul');
      expect(r.status, ContactLookupStatus.found);
      expect(perms.requestCalls, 0);
      expect(calls, hasLength(1));
    });

    test('denied then granted at the prompt', () async {
      final perms = FakePermissions(ContactsPermission.denied,
          afterRequest: ContactsPermission.granted);
      mockChannel((_) async => [
            contact('1', 'Rahul', ['9876543210'])
          ]);
      final r = await bridge(perms).search('Rahul');
      expect(perms.requestCalls, 1);
      expect(r.status, ContactLookupStatus.found);
    });

    test('denied at the prompt: channel is never called', () async {
      final perms = FakePermissions(ContactsPermission.denied);
      mockChannel((_) async => []);
      final r = await bridge(perms).search('Rahul');
      expect(perms.requestCalls, 1);
      expect(r.status, ContactLookupStatus.permissionDenied);
      expect(calls, isEmpty);
    });

    test('permanently denied: no prompt, no channel call', () async {
      final perms = FakePermissions(ContactsPermission.permanentlyDenied);
      mockChannel((_) async => []);
      final r = await bridge(perms).search('Rahul');
      expect(r.status, ContactLookupStatus.permissionPermanentlyDenied);
      expect(perms.requestCalls, 0);
      expect(calls, isEmpty);
    });

    test('becomes permanently denied at the prompt', () async {
      final perms = FakePermissions(ContactsPermission.denied,
          afterRequest: ContactsPermission.permanentlyDenied);
      final r = await bridge(perms).search('Rahul');
      expect(r.status, ContactLookupStatus.permissionPermanentlyDenied);
    });

    test('openSettings is only forwarded on request', () async {
      final perms = FakePermissions(ContactsPermission.permanentlyDenied);
      final b = bridge(perms);
      await b.search('Rahul');
      expect(perms.settingsCalls, 0);
      await b.openSettings();
      expect(perms.settingsCalls, 1);
    });

    test('native permission_denied (revoked mid-flight) maps to denied',
        () async {
      mockChannel((_) async =>
          throw PlatformException(code: 'permission_denied', message: 'x'));
      final r = await bridge(FakePermissions(ContactsPermission.granted))
          .search('Rahul');
      expect(r.status, ContactLookupStatus.permissionDenied);
    });
  });

  group('results', () {
    final granted = FakePermissions(ContactsPermission.granted);

    test('no contacts', () async {
      mockChannel((_) async => <Object?>[]);
      final r = await bridge(granted).search('Nobody');
      expect(r.status, ContactLookupStatus.noMatch);
      expect(r.contacts, isEmpty);
    });

    test('one contact, number normalized', () async {
      mockChannel((_) async => [
            contact('7', '  Rahul   Sharma ', ['098765-43210'])
          ]);
      final r = await bridge(granted).search('Rahul');
      expect(r.contacts, hasLength(1));
      expect(r.contacts.single.id, '7');
      expect(r.contacts.single.displayName, 'Rahul Sharma');
      expect(r.contacts.single.phones.single.number, '+919876543210');
      expect(r.contacts.single.phones.single.lastFour, '3210');
    });

    test('multiple matching contacts keep their order and ids', () async {
      mockChannel((_) async => [
            contact('1', 'Rahul Sharma', ['9876543210']),
            contact('2', 'Rahul Verma', ['9123456789']),
            contact('3', 'Rahul', ['+14155550123']),
          ]);
      final r = await bridge(granted).search('Rahul');
      expect(r.status, ContactLookupStatus.found);
      expect(r.contacts.map((c) => c.id), ['1', '2', '3']);
      expect(r.contacts.map((c) => c.displayName),
          ['Rahul Sharma', 'Rahul Verma', 'Rahul']);
    });

    test('multiple numbers per contact: deduplicated by normalized form',
        () async {
      mockChannel((_) async => [
            contact('1', 'Mom', [
              '9876543210',
              '+91 98765 43210', // same number, different format
              '011-2345-6789',
            ])
          ]);
      final r = await bridge(granted).search('Mom');
      expect(r.contacts.single.phones.map((p) => p.number),
          ['+919876543210', '01123456789']);
    });

    test('phones per contact and contacts are capped on the Dart side too',
        () async {
      mockChannel((_) async => [
            contact('1', 'Many', [
              for (var i = 0; i < 9; i++) '98765432${10 + i}'
            ]),
            for (var i = 2; i < 30; i++) contact('$i', 'Rahul $i', ['9123456789'])
          ]);
      final r = await bridge(granted).search('R');
      expect(r.contacts, hasLength(maxContactResults));
      expect(r.contacts.first.phones, hasLength(maxPhonesPerContact));
    });

    test('malformed entries are skipped, valid ones survive', () async {
      mockChannel((_) async => [
            null,
            'not a map',
            {'id': '', 'name': 'No Id', 'phones': []},
            {'id': '1', 'name': '', 'phones': []},
            {'id': '2', 'name': 'No Phones'},
            {'id': '3', 'name': 'Bad Phones', 'phones': ['x', {'number': 5}]},
            contact('4', 'Letters', ['call me']),
            contact('5', 'Good One', ['9876543210', 'abc', '12']),
            {'id': 6, 'name': 'Int Id', 'phones': []},
          ]);
      final r = await bridge(granted).search('o');
      expect(r.status, ContactLookupStatus.found);
      expect(r.contacts.single.displayName, 'Good One');
      expect(r.contacts.single.phones.single.number, '+919876543210');
      expect(r.skippedCount, 8);
    });

    test('only malformed entries means no match, not an error', () async {
      mockChannel((_) async => [
            {'id': '1', 'name': 'X', 'phones': []}
          ]);
      final r = await bridge(granted).search('X');
      expect(r.status, ContactLookupStatus.noMatch);
      expect(r.skippedCount, 1);
    });

    test('a non-list payload is an error', () async {
      mockChannel((_) async => {'oops': true});
      expect((await bridge(granted).search('Rahul')).status,
          ContactLookupStatus.error);
      mockChannel((_) async => null);
      expect((await bridge(granted).search('Rahul')).status,
          ContactLookupStatus.error);
    });

    test('a UPI-looking value is never produced from a phone number',
        () async {
      mockChannel((_) async => [
            contact('1', 'Rahul', ['9876543210'])
          ]);
      final r = await bridge(granted).search('Rahul');
      final text = [
        r.contacts.single.id,
        r.contacts.single.displayName,
        for (final p in r.contacts.single.phones) ...[p.number, p.label],
      ].join(' ');
      expect(text, isNot(contains('@')));
    });
  });

  group('request sent to Android', () {
    final granted = FakePermissions(ContactsPermission.granted);

    test('carries only the cleaned name and the caps', () async {
      mockChannel((_) async => <Object?>[]);
      await bridge(granted).search('  Rahul   Sharma ');
      expect(calls.single.method, 'searchContacts');
      expect(calls.single.arguments, {
        'query': 'Rahul Sharma',
        'maxResults': maxContactResults,
        'maxPhones': maxPhonesPerContact,
      });
    });

    test('unsafe or empty queries never reach the permission or the channel',
        () async {
      final perms = FakePermissions(ContactsPermission.denied);
      mockChannel((_) async => <Object?>[]);
      for (final q in [
        '',
        '   ',
        '9876543210',
        'Rahul 2',
        '%',
        'a_b',
        "x' OR 1=1 --;",
        'R' * 51,
      ]) {
        final r = await bridge(perms).search(q);
        expect(r.status, ContactLookupStatus.invalidQuery, reason: q);
      }
      expect(perms.requestCalls, 0);
      expect(calls, isEmpty);
    });

    test('non-Latin names are allowed', () async {
      mockChannel((_) async => <Object?>[]);
      final r = await bridge(granted).search('राहुल');
      expect(r.status, ContactLookupStatus.noMatch);
      expect(calls.single.arguments['query'], 'राहुल');
    });
  });

  group('cancellation', () {
    test('cancelled before starting: no permission prompt, no query',
        () async {
      final perms = FakePermissions(ContactsPermission.denied);
      mockChannel((_) async => <Object?>[]);
      final token = ContactLookupCancelToken()..cancel();
      final r = await bridge(perms).search('Rahul', cancel: token);
      expect(r.status, ContactLookupStatus.cancelled);
      expect(perms.requestCalls, 0);
      expect(calls, isEmpty);
    });

    test('cancelled while the query is in flight: results are discarded',
        () async {
      final token = ContactLookupCancelToken();
      mockChannel((_) async {
        token.cancel();
        return [
          contact('1', 'Rahul', ['9876543210'])
        ];
      });
      final r = await bridge(FakePermissions(ContactsPermission.granted))
          .search('Rahul', cancel: token);
      expect(r.status, ContactLookupStatus.cancelled);
      expect(r.contacts, isEmpty);
    });

    test('user cancels the permission dialog flow before the query', () async {
      final token = ContactLookupCancelToken();
      final perms = _CancellingPermissions(token);
      mockChannel((_) async => <Object?>[]);
      final r = await bridge(perms).search('Rahul', cancel: token);
      expect(r.status, ContactLookupStatus.cancelled);
      expect(calls, isEmpty);
    });

    test('native "cancelled" error maps to cancelled', () async {
      mockChannel((_) async => throw PlatformException(code: 'cancelled'));
      final r = await bridge(FakePermissions(ContactsPermission.granted))
          .search('Rahul');
      expect(r.status, ContactLookupStatus.cancelled);
    });
  });

  group('channel errors', () {
    final granted = FakePermissions(ContactsPermission.granted);

    test('query_failed becomes error without leaking the message', () async {
      mockChannel((_) async => throw PlatformException(
          code: 'query_failed', message: 'row for 9876543210 broke'));
      final r = await bridge(granted).search('Rahul');
      expect(r.status, ContactLookupStatus.error);
      expect(r.contacts, isEmpty);
    });

    test('unknown platform error becomes error', () async {
      mockChannel((_) async => throw PlatformException(code: 'weird'));
      expect((await bridge(granted).search('Rahul')).status,
          ContactLookupStatus.error);
    });

    test('missing native handler is unavailable (e.g. not on Android)',
        () async {
      // No mock handler registered: the call raises MissingPluginException.
      final r = await bridge(granted).search('Rahul');
      expect(r.status, ContactLookupStatus.unavailable);
    });

    test('unexpected exceptions never escape', () async {
      mockChannel((_) async => throw StateError('boom'));
      final r = await bridge(granted).search('Rahul');
      expect(r.status, ContactLookupStatus.error);
    });
  });

  group('normalizePhoneNumber', () {
    test('Indian forms', () {
      for (final s in [
        '9876543210',
        '09876543210',
        '919876543210',
        '+91 98765 43210',
        '+91-98765-43210',
        '(98765) 43210',
        '0091 9876543210',
      ]) {
        expect(normalizePhoneNumber(s), '+919876543210', reason: s);
      }
    });

    test('international and local forms are kept without guessing', () {
      expect(normalizePhoneNumber('+1 (415) 555-0123'), '+14155550123');
      expect(normalizePhoneNumber('011 2345 6789'), '01123456789');
      expect(normalizePhoneNumber('2345678'), '2345678');
    });

    test('rejects anything that is not a plain phone number', () {
      for (final s in [
        '',
        '   ',
        'abc',
        '98765x3210',
        '9876543210@ybl',
        '123',
        '+12',
        '+',
        '1234567890123456',
        '9876543210,5',
        '9876543210;ext=1',
        '*123#',
        '+91+9876543210',
      ]) {
        expect(normalizePhoneNumber(s), isNull, reason: s);
      }
    });
  });
}

class _CancellingPermissions extends FakePermissions {
  _CancellingPermissions(this.token) : super(ContactsPermission.denied);
  final ContactLookupCancelToken token;

  @override
  Future<ContactsPermission> request() async {
    token.cancel(); // user backs out while the dialog is showing
    return ContactsPermission.granted;
  }
}
