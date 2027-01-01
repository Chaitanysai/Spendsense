import 'dart:async';
import 'package:spendsense/services/transaction_cache_service.dart';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsense/models/transaction_model.dart';
import 'package:spendsense/providers/transaction_provider.dart';
import 'package:spendsense/services/email/gmail_email_source.dart';
import 'package:spendsense/services/sms_service.dart';

class SyntheticMail extends GmailEmailSource {
  @override
  Future<List<GmailAlert>> fetchBankAlerts(
          {required Set<String> seenIds, DateTime? since}) async =>
      seenIds.contains('gmail:g')
          ? []
          : [
              GmailAlert(
                  id: 'g',
                  subject: 'Transaction alert',
                  from: 'HDFC Bank <alerts@hdfcbank.net>',
                  text: 'Rs 450 debited from A/c XX1234 to Zomato on 12-10-26',
                  date: DateTime.utc(2026, 10, 12, 10))
            ];
  @override
  Future<DateTime?> lastSyncAt() async => null;
  @override
  Future<void> markImported(DateTime newestMessageTime) async {}
  @override
  Future<void> markSyncedAt(DateTime when) async {}
}

void reset() => SharedPreferences.setMockInitialValues(
    {'sms_scan_start_date': DateTime(2026).toIso8601String()});
TransactionProvider provider() => TransactionProvider(
    resyncFetcher: () async => [
          for (final id in ['sms', 'm', 'gmail:g'])
            SmsMessageModel(
                id: id,
                body: 'Rs 990 debited from A/c XX1234 to Zomato on 12-10-26',
                date: DateTime(2026, 10, 12))
        ]);
Future<void> edit(TransactionProvider p, String id, int minor) =>
    p.updateTransaction(id,
        amount: minor,
        merchant: 'Edited $id',
        category: 'Travel',
        type: TransactionType.expense,
        isExcluded: true,
        bank: 'Edited bank');
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final mode in ['safe', 'legacy', 'sensitive']) {
    test(
        'fresh restore $mode, repeated SMS rebuild, same IDs, Gmail retry and restart',
        () async {
      reset();
      final original = provider();
      await original.ready;
      await original.addTransaction(TransactionModel(
          id: 'm',
          source: 'Manual',
          amountMinor: 1200,
          type: TransactionType.expense,
          merchant: 'Synthetic',
          category: 'Food',
          paymentMethod: 'Cash',
          date: DateTime(2026, 10, 11),
          time: '11:00',
          originalSms: '',
          isExcluded: false));
      expect((await original.importFromGmail(source: SyntheticMail())).imported,
          1);
      await edit(original, 'm', 1234);
      await edit(original, 'gmail:g', 5432);
      var text = await original.exportBackupJson(
          includeSensitive: mode == 'sensitive');
      if (mode == 'legacy') {
        final raw = jsonDecode(text);
        for (final row in raw['transactions']) {
          row.remove('source');
        }
        text = jsonEncode(raw);
      }
      original.dispose();
      reset();
      final restored = provider();
      await restored.ready;
      expect(await restored.importBackupJson(text, replace: true), 2);
      void verify(TransactionProvider p, int count) {
        expect(p.transactions.length, count);
        expect(p.transactions.map((r) => r.id).toSet().length, count);
        for (final id in ['m', 'gmail:g']) {
          final row = p.transactions.singleWhere((x) => x.id == id);
          expect(
              row.source,
              mode == 'legacy'
                  ? 'Imported'
                  : id == 'm'
                      ? 'Manual'
                      : 'Email-Gmail');
          expect(row.amountMinor, id == 'm' ? 1234 : 5432);
          expect(row.merchant, 'Edited $id');
          expect(row.category, 'Travel');
          expect(row.isExcluded, true);
          if (mode == 'sensitive') expect(row.bank, 'Edited bank');
        }
      }

      verify(restored, 2);
      for (int i = 0; i < 2; i++) {
        expect(await restored.resyncFromSms(), isTrue);
        verify(restored, 3);
      }
      expect((await restored.importFromGmail(source: SyntheticMail())).imported,
          0);
      verify(restored, 3);
      restored.dispose();
      final restart = provider();
      await restart.ready;
      verify(restart, 3);
      restart.dispose();
    });
  }
  test('SMS-origin edits survive a second nonempty rebuild', () async {
    reset();
    final p = provider();
    await p.ready;
    expect(await p.resyncFromSms(), isTrue);
    await edit(p, 'sms', 3456);
    final text = await p.exportBackupJson(includeSensitive: true);
    p.dispose();
    reset();
    final q = provider();
    await q.ready;
    await q.importBackupJson(text, replace: true);
    expect(q.transactions.singleWhere((t) => t.id == 'sms').amountMinor, 3456);
    expect(await q.resyncFromSms(), isTrue);
    final row = q.transactions.singleWhere((t) => t.id == 'sms');
    expect(
        [row.category, row.isExcluded, row.bank, row.amountMinor, row.merchant],
        ['Travel', true, 'Edited bank', 3456, 'Edited sms']);
  });

  SmsMessageModel message(String id, int rupees) => SmsMessageModel(
      id: id,
      body: 'Rs $rupees debited from A/c XX1234 to Zomato on 12-10-26',
      date: DateTime(2026, 10, 12));

  test(
      'category-only override permits parser updates and identical SMS IDs count once',
      () async {
    reset();
    var amount = 450;
    final p = TransactionProvider(
        resyncFetcher: () async =>
            [message('sms', amount), message('sms', amount)]);
    await p.ready;
    expect(await p.resyncFromSms(), isTrue);
    final t = p.transactions.single;
    await p.updateTransaction(t.id,
        amount: t.amountMinor,
        merchant: t.merchant,
        type: t.type,
        category: 'Travel',
        bank: t.bank ?? '',
        isExcluded: t.isExcluded);
    amount = 990;
    expect(await p.resyncFromSms(), isTrue);
    final refreshed = p.transactions.single;
    expect(refreshed.smsEdits, {SmsEdit.category});
    expect(refreshed.syncId, t.syncId);
    expect(refreshed.amountMinor, 99000);
    expect(p.totalTrackedExpenses, 99000);
    expect(p.topTrackedCategory, 'Travel');
    await p.toggleExclude('sms');
    expect(await p.resyncFromSms(), isTrue);
    expect(p.totalTrackedExpenses, 0);
    await p.restoreExclusionStates({'sms': false});
    expect(await p.resyncFromSms(), isTrue);
    expect(p.totalTrackedExpenses, 99000);
    expect(
        p.transactions.single.smsEdits, {SmsEdit.category, SmsEdit.exclusion});
    p.dispose();
  });

  for (final sensitive in [true, false]) {
    test(
        'edited totals and category persist after restore, two scans and restart (sensitive=$sensitive)',
        () async {
      reset();
      TransactionProvider single() =>
          TransactionProvider(resyncFetcher: () async => [message('sms', 990)]);
      final p = single();
      await p.ready;
      expect(await p.resyncFromSms(), isTrue);
      await edit(p, 'sms', 3456);
      await p.setExclusionForIds({'sms'}, false);
      final data = await p.exportBackupJson(includeSensitive: sensitive);
      if (!sensitive) {
        expect(data, isNot(contains('Edited bank')));
      }
      p.dispose();
      reset();
      final q = single();
      await q.ready;
      expect(await q.importBackupJson(data, replace: true), 1);
      void check(TransactionProvider current) {
        final row = current.transactions.single;
        expect(current.totalTrackedExpenses, 3456);
        expect(current.availableBalance, -3456);
        expect(current.topTrackedCategory, 'Travel');
        expect(row.merchant, 'Edited sms');
        expect(row.isExcluded, false);
        if (sensitive) {
          expect(row.bank, 'Edited bank');
        }
      }

      check(q);
      for (var i = 0; i < 2; i++) {
        expect(await q.resyncFromSms(), isTrue);
        check(q);
      }
      q.dispose();
      final restart = single();
      await restart.ready;
      check(restart);
      restart.dispose();
    });
  }

  test(
      'legacy SMS has unknown authorship and is retained even outside scan window',
      () async {
    reset();
    final p =
        TransactionProvider(resyncFetcher: () async => [message('known', 990)]);
    await p.ready;
    final old = jsonEncode([
      for (final id in ['known', 'absent'])
        {
          'id': id,
          'source': 'SMS-Parser',
          'type': 'expense',
          'amount': 10,
          'merchant': 'Saved',
          'category': 'Health',
          'bank': 'Saved bank',
          'date': '2026-10-12'
        }
    ]);
    await p.importBackupJson(old);
    final redump = await p.exportBackupJson(includeSensitive: true);
    await p.importBackupJson(redump, replace: true);
    expect(await p.resyncFromSms(), isTrue);
    expect(p.totalTrackedExpenses, 2000);
    expect(p.transactions.length, 2);
    for (final t in p.transactions) {
      expect(t.smsEdits, isNull);
      expect(t.merchant, 'Saved');
      expect(t.bank, 'Saved bank');
    }
    p.dispose();
  });

  test('editing a legacy SMS row keeps the edit across a rebuild', () async {
    reset();
    final p =
        TransactionProvider(resyncFetcher: () async => [message('known', 990)]);
    await p.ready;
    final legacy = jsonEncode([
      {
        'id': 'known',
        'source': 'SMS-Parser',
        'type': 'expense',
        'amount': 10,
        'merchant': 'Saved',
        'category': 'Health',
        'date': '2026-10-12'
      }
    ]);
    await p.importBackupJson(legacy);
    await edit(p, 'known', 2222);
    expect(p.transactions.single.smsEdits, isNull);
    expect(await p.resyncFromSms(), isTrue);
    final row = p.transactions.single;
    expect(row.smsEdits, isNull);
    expect(row.amountMinor, 2222);
    expect(row.merchant, 'Edited known');
    expect(row.category, 'Travel');
    expect(p.totalTrackedExpenses, 0);
    p.dispose();
  });

  test('edit during inbox scan wins, including type change and clearing bank',
      () async {
    reset();
    final gate = Completer<List<SmsMessageModel>>();
    final entered = Completer<void>();
    var first = true;
    final p = TransactionProvider(resyncFetcher: () async {
      if (first) {
        first = false;
        return [message('sms', 450)];
      }
      entered.complete();
      return gate.future;
    });
    await p.ready;
    expect(await p.resyncFromSms(), isTrue);
    await edit(p, 'sms', 3456);
    final scan = p.resyncFromSms();
    await entered.future;
    await p.updateTransaction('sms',
        amount: 7654,
        merchant: 'Final',
        category: 'Income',
        type: TransactionType.income,
        isExcluded: false,
        bank: '');
    gate.complete([message('sms', 990)]);
    expect(await scan, isTrue);
    final t = p.transactions.single;
    expect(t.bank, '');
    expect(t.merchant, 'Final');
    expect(t.type, TransactionType.income);
    expect(p.totalTrackedExpenses, 0);
    expect(p.availableBalance, 7654);
    p.dispose();
  });

  test('corrupt edit metadata fails before replacing the saved ledger',
      () async {
    reset();
    final p = provider();
    await p.ready;
    expect(await p.resyncFromSms(), isTrue);
    final data = jsonDecode(await p.exportBackupJson());
    data['transactions'][0]['smsEdits'] = ['futureField'];
    await expectLater(p.importBackupJson(jsonEncode(data), replace: true),
        throwsA(isA<LedgerImportException>()));
    await p.reloadFromStore();
    expect(p.totalTrackedExpenses, 297000);
    p.dispose();
  });

  test('an open editor does not undo a newer parse of untouched fields',
      () async {
    reset();
    var amount = 450;
    final p = TransactionProvider(
        resyncFetcher: () async => [message('sms', amount)]);
    await p.ready;
    expect(await p.resyncFromSms(), isTrue);
    final opened = p.transactions.single;
    amount = 990;
    expect(await p.resyncFromSms(), isTrue);
    await p.updateTransaction('sms',
        editorBaseline: opened,
        amount: opened.amountMinor,
        merchant: 'New name',
        category: opened.category,
        type: opened.type,
        isExcluded: opened.isExcluded,
        bank: opened.bank);
    expect(p.transactions.single.smsEdits, {SmsEdit.merchant});
    expect(p.totalTrackedExpenses, 99000);
    amount = 700;
    expect(await p.resyncFromSms(), isTrue);
    expect(p.totalTrackedExpenses, 70000);
    expect(p.transactions.single.merchant, 'New name');
    p.dispose();
  });

  test(
      'edited rows survive missing SMS and category changes do not pin other fields',
      () async {
    reset();
    var id = 'original';
    final p =
        TransactionProvider(resyncFetcher: () async => [message(id, 120)]);
    await p.ready;
    expect(await p.resyncFromSms(), isTrue);
    await p.updateCategory(id, 'Travel');
    expect(p.transactions.single.smsEdits, {SmsEdit.category});
    id = 'other';
    expect(await p.resyncFromSms(), isTrue);
    expect(p.transactions.length, 2);
    expect(p.totalTrackedExpenses, 24000);
    expect(p.transactions.singleWhere((t) => t.id == 'original').category,
        'Travel');
    p.dispose();
  });
}
