import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsense/models/transaction_model.dart';
import 'package:spendsense/screens/ai_settings_screen.dart';
import 'package:spendsense/services/ledger_encryption_service.dart';
import 'package:spendsense/services/secure_storage_service.dart';
import 'package:spendsense/services/transaction_cache_service.dart';

const _secureStorageChannel =
    MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
const _ledgerKeyName = 'spendsense_ledger_aes256_v1';

class _FakeSecureStore {
  final Map<String, String> data = <String, String>{};
  final Set<String> failDeleteKeys = <String>{};
  final List<String> requestedDeleteKeys = <String>[];
  int deleteAllCalls = 0;

  void install() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_secureStorageChannel, (call) async {
      final args = (call.arguments as Map?)?.cast<String, dynamic>() ?? {};
      final key = args['key'] as String?;
      switch (call.method) {
        case 'write':
          final value = args['value'] as String?;
          if (key == null || value == null) {
            throw PlatformException(code: 'bad_args');
          }
          data[key] = value;
          return null;
        case 'read':
          return key == null ? null : data[key];
        case 'delete':
          if (key != null) {
            requestedDeleteKeys.add(key);
            if (failDeleteKeys.contains(key)) {
              throw PlatformException(
                code: 'synthetic_delete_failure',
                message: 'simulated secure-storage delete failure',
              );
            }
            data.remove(key);
          }
          return null;
        case 'deleteAll':
          deleteAllCalls++;
          data.clear();
          return null;
        case 'containsKey':
          return key != null && data.containsKey(key);
        case 'readAll':
          return Map<String, String>.from(data);
        default:
          return null;
      }
    });
  }

  void dispose() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorageChannel, null);
  }
}

class _StorageBackedLedgerKeyStore implements LedgerKeyStore {
  final FlutterSecureStorage _storage;

  const _StorageBackedLedgerKeyStore(this._storage);

  @override
  Future<String?> read(String keyName) => _storage.read(key: keyName);

  @override
  Future<void> write(String keyName, String value) =>
      _storage.write(key: keyName, value: value);
}

FlutterSecureStorage _secureStorage() => const FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true),
    );

LedgerEncryptionService _ledgerEncryption() => LedgerEncryptionService(
      keyStore: _StorageBackedLedgerKeyStore(_secureStorage()),
    );

TransactionModel _syntheticTransaction(String id, int amountMinor) =>
    TransactionModel(
      id: id,
      amountMinor: amountMinor,
      type: TransactionType.expense,
      merchant: 'Synthetic Merchant',
      category: 'Food',
      paymentMethod: 'UPI',
      date: DateTime(2026, 12, 1, 10),
      time: '10:00',
      originalSms: 'synthetic-only-sms',
      isExcluded: false,
    );

Future<TransactionModel> _seedEncryptedLedger(String id) async {
  final cache = TransactionCacheService(encryption: _ledgerEncryption());
  await cache.init();
  final tx = _syntheticTransaction(id, 12345);
  await cache.put(tx);
  return tx;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeSecureStore store;
  late SecureStorageService service;

  setUp(() {
    store = _FakeSecureStore()..install();
    service = SecureStorageService();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    store.dispose();
  });

  group('SS-001 Clear All Keys credential contract', () {
    test('removes only registered API credentials and preserves protected data',
        () async {
      const ledgerKey = 'synthetic-ledger-key-material-unaltered';
      store.data.addAll(<String, String>{
        'GROQ_API_KEY': 'synthetic-groq-key',
        'CEREBRAS_API_KEY': 'synthetic-cerebras-key',
        'OPENROUTER_API_KEY': 'synthetic-openrouter-key',
        'GEMINI_API_KEY': 'synthetic-gemini-key',
        _ledgerKeyName: ledgerKey,
        'unrelated_secure_entry': 'synthetic-unrelated-value',
        'theme_mode': 'dark',
      });

      final failed = await service.clearAll();

      expect(failed, isEmpty);
      expect(store.deleteAllCalls, 0);
      expect(store.requestedDeleteKeys, isNot(contains(_ledgerKeyName)));
      for (final apiKey in SecureStorageService.apiKeyNames) {
        expect(store.data[apiKey], isNull, reason: '$apiKey must be cleared');
      }
      expect(store.data[_ledgerKeyName], ledgerKey);
      expect(store.data['unrelated_secure_entry'], 'synthetic-unrelated-value');
      expect(store.data['theme_mode'], 'dark');
    });

    test('encrypted ledger remains readable after clearAll and an app restart',
        () async {
      final tx = await _seedEncryptedLedger('ss001-synthetic-record');
      final prefs = await SharedPreferences.getInstance();
      final ledgerKeyBefore = store.data[_ledgerKeyName];
      final ciphertextBefore = prefs.getString('txe_${tx.id}');

      expect(ledgerKeyBefore, isNotNull);
      expect(ciphertextBefore, isNotNull);
      store.data['GROQ_API_KEY'] = 'synthetic-groq-key';
      store.data['GEMINI_API_KEY'] = 'synthetic-gemini-key';

      await service.clearAll();

      expect(store.data[_ledgerKeyName], ledgerKeyBefore,
          reason: 'ledger key must remain byte-for-byte unchanged');
      expect(prefs.getString('txe_${tx.id}'), ciphertextBefore,
          reason: 'encrypted financial records must remain intact');

      // Simulate a fresh application start: new service, new encryption
      // service, new cache instance over the same persisted stores.
      final restartedStorage = SecureStorageService();
      expect(await restartedStorage.getGroqKey(), isNull);
      expect(await restartedStorage.getGeminiKey(), isNull);
      final restartedEncryption = _ledgerEncryption();
      await restartedEncryption.requireExistingKey();
      final decrypted = await restartedEncryption.decryptText(
        ciphertextBefore!,
        expectedRecordId: tx.id,
      );
      expect(jsonDecode(decrypted)['id'], tx.id);
      expect(jsonDecode(decrypted)['amountMinor'], tx.amountMinor);

      final restartedCache =
          TransactionCacheService(encryption: restartedEncryption);
      await restartedCache.init();
      final records = await restartedCache.loadAll();
      expect(records, hasLength(1));
      expect(records.single.id, tx.id);
      expect(records.single.amountMinor, tx.amountMinor);
      expect(records.single.merchant, 'Synthetic Merchant');
    });

    test('missing credentials and repeated calls are safe', () async {
      const ledgerKey = 'synthetic-ledger-key-missing-creds';
      store.data[_ledgerKeyName] = ledgerKey;
      store.data['unrelated_secure_entry'] = 'keep';

      final first = await service.clearAll();
      final second = await service.clearAll();
      final third = await service.clearAll();

      expect(first, isEmpty);
      expect(second, isEmpty);
      expect(third, isEmpty);
      expect(store.data[_ledgerKeyName], ledgerKey);
      expect(store.data['unrelated_secure_entry'], 'keep');
    });

    test(
        'partial deletion failures are reported and protected keys stay intact',
        () async {
      const ledgerKey = 'synthetic-ledger-key-partial-failure';
      store.data.addAll(<String, String>{
        'GROQ_API_KEY': 'synthetic-groq-key',
        'CEREBRAS_API_KEY': 'synthetic-cerebras-key',
        'OPENROUTER_API_KEY': 'synthetic-openrouter-key',
        'GEMINI_API_KEY': 'synthetic-gemini-key',
        _ledgerKeyName: ledgerKey,
        'unrelated_secure_entry': 'keep',
      });
      store.failDeleteKeys.addAll(<String>[
        'CEREBRAS_API_KEY',
        'OPENROUTER_API_KEY',
      ]);

      final failed = await service.clearAll();

      expect(failed, ['CEREBRAS_API_KEY', 'OPENROUTER_API_KEY']);
      expect(store.deleteAllCalls, 0);
      expect(store.requestedDeleteKeys, isNot(contains(_ledgerKeyName)));
      expect(store.data['GROQ_API_KEY'], isNull);
      expect(store.data['GEMINI_API_KEY'], isNull);
      expect(store.data['CEREBRAS_API_KEY'], 'synthetic-cerebras-key');
      expect(store.data['OPENROUTER_API_KEY'], 'synthetic-openrouter-key');
      expect(store.data[_ledgerKeyName], ledgerKey);
      expect(store.data['unrelated_secure_entry'], 'keep');

      // Retrying after the transient failure completes the clear safely.
      store.failDeleteKeys.clear();
      final retryFailures = await service.clearAll();
      expect(retryFailures, isEmpty);
      expect(store.data['CEREBRAS_API_KEY'], isNull);
      expect(store.data['OPENROUTER_API_KEY'], isNull);
      expect(store.data[_ledgerKeyName], ledgerKey);
    });

    test('backup export and restore still round-trip after clearAll', () async {
      final tx = await _seedEncryptedLedger('ss001-backup-record');
      final ledgerKeyBefore = store.data[_ledgerKeyName];
      store.data['GROQ_API_KEY'] = 'synthetic-groq-key';
      final sourceCache =
          TransactionCacheService(encryption: _ledgerEncryption());
      await sourceCache.init();
      final backup = await sourceCache.exportToJsonString();

      await service.clearAll();

      final restoredCache =
          TransactionCacheService(encryption: _ledgerEncryption());
      await restoredCache.init();
      final imported =
          await restoredCache.importFromJsonString(backup, replace: true);
      final restored = await restoredCache.loadAll();

      expect(imported, 1);
      expect(restored, hasLength(1));
      expect(restored.single.id, tx.id);
      expect(restored.single.amountMinor, tx.amountMinor);
      expect(store.data[_ledgerKeyName], ledgerKeyBefore);
    });

    test('account-deletion local ledger clear still wipes every record',
        () async {
      final tx = await _seedEncryptedLedger('ss001-account-deletion-record');
      final ledgerKeyBefore = store.data[_ledgerKeyName];
      final cache = TransactionCacheService(encryption: _ledgerEncryption());
      await cache.init();
      expect((await cache.loadAll()).single.id, tx.id);

      // This is the existing account-deletion local wipe path. SS-001 must
      // not change its intentional full-ledger deletion semantics.
      await cache.clearAll();

      final prefs = await SharedPreferences.getInstance();
      expect(await cache.loadAll(), isEmpty);
      expect(
        prefs.getKeys().where((k) => k.startsWith('txe_')),
        isEmpty,
      );
      expect(store.data[_ledgerKeyName], ledgerKeyBefore);
    });

    test('provider key allowlist covers every declared credential constant',
        () {
      final source =
          File('lib/services/secure_storage_service.dart').readAsStringSync();
      final declared = RegExp(r"static const String (_key\w+) = '([^']+)';")
          .allMatches(source)
          .map((m) => m.group(2)!)
          .toList();

      expect(declared, isNotEmpty);
      expect(
        SecureStorageService.apiKeyNames,
        unorderedEquals(declared),
        reason:
            'Every provider credential key constant must be explicitly added '
            'to providerApiKeyNames so Clear All Keys cannot silently skip it.',
      );
      expect(
        SecureStorageService.apiKeyNames,
        unorderedEquals(<String>[
          SecureStorageService.groqKeyName,
          SecureStorageService.cerebrasKeyName,
          SecureStorageService.openRouterKeyName,
          SecureStorageService.geminiKeyName,
        ]),
      );
      expect(SecureStorageService.apiKeyNames, isNot(contains(_ledgerKeyName)));
    });
  });

  testWidgets('AI Settings Clear All Keys reports a partial failure accurately',
      (tester) async {
    const ledgerKey = 'synthetic-ledger-key-widget-test';
    store.data.addAll(<String, String>{
      'GROQ_API_KEY': 'synthetic-groq-key',
      'CEREBRAS_API_KEY': 'synthetic-cerebras-key',
      _ledgerKeyName: ledgerKey,
      'unrelated_secure_entry': 'keep',
    });
    store.failDeleteKeys.add('GROQ_API_KEY');

    await tester.pumpWidget(const MaterialApp(home: AISettingsScreen()));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Clear All Keys'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Clear All Keys'));
    await tester.pumpAndSettle();
    expect(find.text('Clear All Keys?'), findsOneWidget);

    await tester.tap(find.text('Clear All'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not clear: Groq'), findsOneWidget);
    expect(store.data['GROQ_API_KEY'], 'synthetic-groq-key');
    expect(store.data['CEREBRAS_API_KEY'], isNull);
    expect(store.data[_ledgerKeyName], ledgerKey);
    expect(store.data['unrelated_secure_entry'], 'keep');
    expect(store.deleteAllCalls, 0);
  });
}
