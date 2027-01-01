import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsense/models/recurring_plan.dart';
import 'package:spendsense/providers/planner_provider.dart';
import 'package:spendsense/providers/transaction_provider.dart';
import 'package:spendsense/services/transaction_cache_service.dart';
import 'package:spendsense/services/ledger_encryption_service.dart';
import 'package:spendsense/services/sms_service.dart';
import 'fluid_benchmark_test.dart' show CountingStore;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final plan = RecurringPlan.create(
      id: 'x',
      title: 'Power',
      category: 'Electricity',
      amountMinor: 4000,
      frequency: PlanFrequency.monthly,
      nextDue: DateTime(2026, 1, 31));
  test('legacy, category edits, blank, explicit removal and recurrence', () {
    expect(RecurringPlan.fromJson(plan.toJson()).identifier, isNull);
    expect(plan.copyWith(identifier: '  ').identifier, isNull);
    final edited = plan
        .copyWith(identifier: '001-A')
        .copyWith(category: 'Water')
        .advanced();
    expect(edited.identifier, '001-A');
    expect(edited.nextDue, DateTime(2026, 2, 28));
    expect(edited.copyWith(clearIdentifier: true).toJson(),
        isNot(contains('identifier')));
    expect(() => plan.copyWith(identifier: '1' * 16), throwsFormatException);
  });
  test(
      'encrypted planner is portable and failed authentication preserves existing data',
      () async {
    const password = 'synthetic test phrase';
    SharedPreferences.setMockInitialValues({});
    final one = LedgerEncryptionService(keyStore: CountingStore());
    await one.createKeyIfMissing();
    final p = PlannerProvider(encryption: one);
    await p.addPlan(plan.copyWith(identifier: '001-A'));
    await p.setCategoryBudget('Food', 700);
    await p.setThresholds([80]);
    await p.hideAutoBill('hidden');
    final backup = await p.exportPlanner(password);
    expect(backup, isNot(contains('001-A')));
    SharedPreferences.setMockInitialValues({});
    final two = LedgerEncryptionService(keyStore: CountingStore());
    await two.createKeyIfMissing();
    final q = PlannerProvider(encryption: two);
    await q.addPlan(plan.copyWith(title: 'Existing'));
    await expectLater(
        q.restorePlanner(backup, 'wrong passphrase'), throwsA(anything));
    expect(q.plans.single.title, 'Existing');
    await expectLater(
        q.restorePlanner(
            '${backup.substring(0, backup.length - 8)}AAAAAAAA', password),
        throwsA(anything));
    expect(q.plans.single.title, 'Existing');
    await q.restorePlanner(backup, password);
    final restarted = PlannerProvider(encryption: two);
    await restarted.ready;
    expect(restarted.thresholds, [80]);
    expect(restarted.hiddenBillKeys, {'hidden'});
    expect(restarted.categoryBudgets, {'Food': 700});
    expect(restarted.plans.single.identifier, '001-A');
    expect(restarted.plannedMonthlyCommitmentMinor, 4000);
    await restarted.markPlanPaid('x');
    expect(restarted.plans.single.identifier, '001-A');
    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys()) {
      expect(prefs.get(k).toString(), isNot(contains('001-A')));
    }
    await restarted.removePlan('x');
    expect(restarted.plans, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 3)));
  test('legacy unknown and safe export provenance survive a successful rescan',
      () async {
    SharedPreferences.setMockInitialValues(
        {'sms_scan_start_date': DateTime(2026).toIso8601String()});
    final db = TransactionCacheService();
    await db.init();
    await db.importFromJsonString(jsonEncode([
      for (final origin in ['Manual', 'Email-Gmail', 'Unknown'])
        {
          'id': origin,
          'amount': 30,
          'merchant': 'Test',
          'date': '2026-02-02',
          'type': 'expense',
          if (origin != 'Unknown') 'source': origin
        }
    ]));
    final safe = await db.exportToJsonString();
    await db.importFromJsonString(safe, replace: true);
    final p = TransactionProvider(
        resyncFetcher: () async => [
              SmsMessageModel(
                  id: 'new',
                  body: 'Rs 450 debited from A/c XX1234 to Zomato on 12-10-26',
                  date: DateTime(2026, 10, 12))
            ]);
    await p.ready;
    expect(await p.resyncFromSms(), isTrue);
    expect(p.transactions.map((t) => t.source),
        containsAll(['Manual', 'Email-Gmail', 'Imported']));
    expect(p.transactions.length, 4);
  });

  test(
      'interrupted planner recovery replays authenticated snapshot before ready',
      () async {
    SharedPreferences.setMockInitialValues({});
    final store = CountingStore();
    final enc = LedgerEncryptionService(keyStore: store);
    await enc.createKeyIfMissing();
    final prefs = await SharedPreferences.getInstance();
    const pending = 'planner.restore.pending.v1';
    final raw = jsonEncode({
      'plans': {
        'schemaVersion': 1,
        'currency': 'INR',
        'plans': [plan.copyWith(identifier: 'ABC-001').toJson()]
      },
      'budgets': {
        'schemaVersion': 1,
        'currency': 'INR',
        'budgets': {'Travel': 500}
      },
      'thresholds': [50, 100],
      'hidden': {
        'schemaVersion': 1,
        'keys': ['synthetic']
      }
    });
    await prefs.setString(
        pending, await enc.encryptText(raw, recordId: pending));
    final restored = PlannerProvider(encryption: enc);
    await restored.ready;
    expect(restored.hasLoadError, isFalse);
    expect(restored.plans.single.identifier, 'ABC-001');
    expect(restored.categoryBudgets['Travel'], 500);
    expect(restored.thresholds, [50, 100]);
    expect(prefs.containsKey(pending), isFalse);
    await prefs.setString(pending, 'damaged');
    final locked = PlannerProvider(encryption: enc);
    await locked.ready;
    expect(locked.hasLoadError, isTrue);
    await expectLater(locked.removePlan('x'), throwsStateError);
    expect(prefs.getString(pending), 'damaged');
  });
}
