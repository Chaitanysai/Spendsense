import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsense/services/ledger_encryption_service.dart';
import 'package:spendsense/services/transaction_cache_service.dart';
import 'package:spendsense/models/transaction_model.dart';

class CountingStore implements LedgerKeyStore {
  int reads = 0;
  String? value;
  @override
  Future<void> write(String keyName, String v) async {
    value = v;
  }

  @override
  Future<String?> read(String keyName) async {
    reads++;
    return value;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final n in const [0, 100, 1000, 10000]) {
    test('encrypted local startup $n', () async {
      SharedPreferences.setMockInitialValues({});
      final store = CountingStore();
      TransactionCacheService fresh() => TransactionCacheService(
          encryption: LedgerEncryptionService(keyStore: store));
      final seed = fresh();
      await seed.init();
      if (n > 0) {
        await seed.putAll(List.generate(
            n,
            (i) => TransactionModel(
                id: 's$i',
                amount: 10,
                type: TransactionType.expense,
                merchant: 'Synthetic',
                category: 'Food',
                paymentMethod: 'Cash',
                date: DateTime(2026, 1, 1),
                time: '11:00',
                originalSms: '',
                isExcluded: false)));
      }
      for (int trial = 0; trial < 4; trial++) {
        final db = fresh();
        store.reads = 0;
        final clock = Stopwatch()..start();
        await db.init();
        final init = clock.elapsedMicroseconds;
        final reads = store.reads;
        final rows = await db.loadAll();
        final end = clock.elapsedMicroseconds;
        final sum = rows.fold<int>(0, (s, x) => s + x.amountMinor);
        final calc = clock.elapsedMicroseconds - end;
        expect(rows.length, n);
        expect(sum, n * 1000);
        // ignore: avoid_print
        print(jsonEncode({
          'rows': n,
          'trial': trial,
          'initUs': init,
          'loadUs': end - init,
          'sumUs': calc,
          'initReads': reads,
          'loadReads': store.reads - reads,
          'peakRSS': ProcessInfo.maxRss
        }));
      }
    },
        timeout: const Timeout(Duration(minutes: 5)),
        skip: n > 100 && !const bool.fromEnvironment('PROFILE_FLUID'));
  }
}
