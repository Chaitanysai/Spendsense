import 'dart:convert';
import 'dart:io';

import 'package:flutter_sms_inbox/flutter_sms_inbox.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:spendsense/models/transaction_model.dart';
import 'package:spendsense/providers/auto_sync_controller.dart';
import 'package:spendsense/providers/transaction_provider.dart';
import 'package:spendsense/services/auto_sync_settings.dart';
import 'package:spendsense/services/cross_source_reconciler.dart';
import 'package:spendsense/services/email/gmail_email_source.dart';
import 'package:spendsense/services/ledger_lock.dart';
import 'package:spendsense/services/sms_service.dart';
import 'package:spendsense/services/transaction_cache_service.dart';
import 'package:spendsense/services/work_manager_bridge.dart';

class _RecordingWorkScheduler implements BackgroundWorkScheduler {
  final List<(AutoSyncConfig, bool replace)> syncCalls = [];
  final List<String> cancelledSources = [];
  int cancelAllCalls = 0;
  DateTime? fakeNextSms;
  DateTime? fakeNextGmail;

  @override
  Future<void> syncSchedule(AutoSyncConfig config,
      {bool replace = false}) async {
    syncCalls.add((config, replace));
  }

  @override
  Future<void> cancelSource(String source) async {
    cancelledSources.add(source);
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
  }

  @override
  Future<DateTime?> nextApproximateRun(String source) async =>
      source == 'sms' ? fakeNextSms : fakeNextGmail;
}

class _FakeTimerScheduler implements AutoSyncScheduler {
  Duration? interval;
  Future<void> Function()? callback;

  @override
  void schedule(Duration interval, Future<void> Function() onTick) {
    this.interval = interval;
    callback = onTick;
  }

  @override
  void cancel() {
    interval = null;
    callback = null;
  }

  @override
  void dispose() => cancel();
}

class _SyntheticGmail extends GmailEmailSource {
  _SyntheticGmail({
    this.alerts = const [],
  });

  List<GmailAlert> alerts;
  Object? error;
  bool consent = true;
  int fetchCalls = 0;
  DateTime? cursor;

  @override
  Future<bool> hasConsent() async => consent;

  @override
  Future<List<GmailAlert>> fetchBankAlerts({
    required Set<String> seenIds,
    DateTime? since,
  }) async {
    fetchCalls++;
    if (error != null) throw error!;
    return [
      for (final a in alerts)
        if (!seenIds.contains('gmail:${a.id}')) a,
    ];
  }

  @override
  Future<DateTime?> lastSyncAt() async => cursor;

  @override
  Future<void> markImported(DateTime newestMessageTime) async {
    cursor = newestMessageTime;
  }

  @override
  Future<void> markSyncedAt(DateTime when) async {}
}

TransactionModel _tx({
  required String id,
  required int amountMinor,
  required String merchant,
  required String source,
  required DateTime date,
  String? reference,
  String? bank,
  String? account,
  TransactionType type = TransactionType.expense,
  Set<SmsEdit>? smsEdits = const {},
}) =>
    TransactionModel(
      id: id,
      amountMinor: amountMinor,
      type: type,
      merchant: merchant,
      category: 'Food',
      paymentMethod: source == 'Email-Gmail' ? 'Email' : 'UPI',
      date: date,
      time: '12:00',
      originalSms: '',
      isExcluded: false,
      bank: bank,
      account: account,
      reference: reference,
      source: source,
      smsEdits: smsEdits,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'sms_scan_start_date': DateTime(2026, 1, 1).toIso8601String(),
    });
  });

  group('cross-source reconciliation (SMS <-> Gmail)', () {
    test('matching UTR skips cross-source duplicate and prevents double count',
        () {
      final existing = _tx(
        id: 'sms-1',
        amountMinor: 45000,
        merchant: 'Zomato',
        source: 'SMS-Parser',
        date: DateTime(2026, 10, 12),
        reference: 'UTR428512345678',
        bank: 'HDFC Bank',
        account: 'XX1234',
      );
      final incoming = _tx(
        id: 'gmail:g1',
        amountMinor: 45000,
        merchant: 'ZOMATO INDIA',
        source: 'Email-Gmail',
        date: DateTime(2026, 10, 13),
        reference: 'utr-428512-345678',
        bank: 'HDFC Bank',
        account: '1234',
      );

      final decision = CrossSourceReconciler.evaluate(incoming, [existing]);
      expect(decision.kind, ReconciliationKind.crossSourceDuplicate);
      expect(decision.matchedId, 'sms-1');
    });

    test('matching UTR respects user-edited amount on saved SMS row', () {
      final edited = _tx(
        id: 'sms-1',
        amountMinor: 50000,
        merchant: 'Edited Zomato',
        source: 'SMS-Parser',
        date: DateTime(2026, 10, 12),
        reference: '428512345678',
        smsEdits: {SmsEdit.amount, SmsEdit.merchant},
      );
      final incoming = _tx(
        id: 'gmail:g1',
        amountMinor: 45000,
        merchant: 'Zomato',
        source: 'Email-Gmail',
        date: DateTime(2026, 10, 12),
        reference: '428512345678',
      );

      final decision = CrossSourceReconciler.evaluate(incoming, [edited]);
      expect(decision.kind, ReconciliationKind.crossSourceDuplicate);
    });

    test('distinct UTRs with identical amount and day stay distinct', () {
      final existing = _tx(
        id: 'sms-1',
        amountMinor: 15000,
        merchant: 'Blue Tokai',
        source: 'SMS-Parser',
        date: DateTime(2026, 10, 12),
        reference: 'UTR111111111111',
      );
      final incoming = _tx(
        id: 'gmail:g1',
        amountMinor: 15000,
        merchant: 'Blue Tokai',
        source: 'Email-Gmail',
        date: DateTime(2026, 10, 12),
        reference: 'UTR222222222222',
      );

      final decision = CrossSourceReconciler.evaluate(incoming, [existing]);
      expect(decision.kind, ReconciliationKind.unique);
    });

    test('never merges solely on amount when merchant and reference differ',
        () {
      final existing = _tx(
        id: 'sms-1',
        amountMinor: 50000,
        merchant: 'Metro Rail',
        source: 'SMS-Parser',
        date: DateTime(2026, 10, 12),
      );
      final incoming = _tx(
        id: 'gmail:g1',
        amountMinor: 50000,
        merchant: 'BookMyShow',
        source: 'Email-Gmail',
        date: DateTime(2026, 10, 12),
      );

      final decision = CrossSourceReconciler.evaluate(incoming, [existing]);
      expect(decision.kind, ReconciliationKind.unique);
    });

    test('ambiguous match without UTR is retained for review and excluded', () {
      final existing = _tx(
        id: 'sms-1',
        amountMinor: 45000,
        merchant: 'Swiggy',
        source: 'SMS-Parser',
        date: DateTime(2026, 10, 12),
      );
      final incoming = _tx(
        id: 'gmail:g1',
        amountMinor: 45000,
        merchant: 'Swiggy Order',
        source: 'Email-Gmail',
        date: DateTime(2026, 10, 12),
      );

      final decision = CrossSourceReconciler.evaluate(incoming, [existing]);
      expect(decision.kind, ReconciliationKind.ambiguousForReview);
      final flagged = CrossSourceReconciler.markAmbiguousForReview(
        incoming,
        matchedId: decision.matchedId!,
      );
      expect(flagged.needsReview, isTrue);
      expect(flagged.isExcluded, isTrue);
      expect(flagged.duplicateCandidateOf, 'sms-1');
    });

    test(
        'end-to-end SMS + Gmail pipeline skips verified duplicate and flags ambiguous',
        () async {
      final p = TransactionProvider(
        smsService: SmsService(
          checkSmsPermission: () async => PermissionStatus.granted,
          requestSmsPermission: () async => PermissionStatus.granted,
        ),
        resyncFetcher: () async => [
          SmsMessageModel(
            id: 's-utr',
            body:
                'Rs 600 debited from A/c XX1234 to Zomato on 12-10-26 Ref 428512345678',
            date: DateTime(2026, 10, 12),
          ),
          SmsMessageModel(
            id: 's-amb',
            body: 'Rs 300 debited from A/c XX1234 to Swiggy on 12-10-26',
            date: DateTime(2026, 10, 12),
          ),
        ],
      );
      await p.ready;
      final smsReport = await p.syncFromSmsDetailed(requestPermission: false);
      expect(smsReport.succeeded, isTrue);
      expect(smsReport.imported, 2);

      // User edits the UTR SMS transaction manually.
      await p.updateTransaction(
        's-utr',
        amount: 60000,
        merchant: 'Zomato Dinner',
        category: 'Entertainment',
        type: TransactionType.expense,
        isExcluded: false,
        bank: 'HDFC Bank',
      );

      final gmail = _SyntheticGmail(
        alerts: [
          GmailAlert(
            id: 'g-utr',
            subject: 'Transaction alert',
            from: 'HDFC Bank <alerts@hdfcbank.net>',
            text:
                'Rs 600 debited from A/c XX1234 to Zomato on 12-10-26 Ref 428512345678',
            date: DateTime.utc(2026, 10, 12, 11),
          ),
          GmailAlert(
            id: 'g-amb',
            subject: 'Transaction alert',
            from: 'HDFC Bank <alerts@hdfcbank.net>',
            text: 'Rs 300 debited from A/c XX1234 to Swiggy on 12-10-26',
            date: DateTime.utc(2026, 10, 12, 11),
          ),
          GmailAlert(
            id: 'g-diff-acct',
            subject: 'Transaction alert',
            from: 'HDFC Bank <alerts@hdfcbank.net>',
            text: 'Rs 300 debited from A/c XX9999 to Swiggy on 12-10-26',
            date: DateTime.utc(2026, 10, 12, 11),
          ),
        ],
      );

      final gmailReport = await p.importFromGmail(source: gmail);
      expect(gmailReport.found, 3);
      expect(gmailReport.duplicates, 1);
      expect(gmailReport.ambiguous, 1);
      final flagged = p.transactions.firstWhere((t) => t.id == 'gmail:g-amb');
      expect(flagged.needsReview, isTrue);
      expect(flagged.isExcluded, isTrue);
      expect(flagged.duplicateCandidateOf, 's-amb');
      // Distinct account last-4 stays unmerged and is not flagged as a
      // duplicate candidate (SmartParser may still mark low-confidence rows
      // for general review when no UTR is present).
      final diffAcct =
          p.transactions.firstWhere((t) => t.id == 'gmail:g-diff-acct');
      expect(diffAcct.duplicateCandidateOf, isNull);
      expect(diffAcct.isExcluded, isFalse);
      final savedUtr = p.transactions.firstWhere((t) => t.id == 's-utr');
      expect(savedUtr.merchant, 'Zomato Dinner');
      expect(savedUtr.category, 'Entertainment');
      // Only one 600 INR debit is counted in spending totals.
      final sixHundred = p.transactions
          .where((t) => t.amountMinor == 60000 && !t.isExcluded)
          .length;
      expect(sixHundred, 1);
      p.dispose();
    });
  });

  group('cross-engine single-writer coordination and interrupted recovery', () {
    test(
        'concurrent manual edit in foreground survives background worker import',
        () async {
      final sharedLock = InMemoryLedgerLock();
      final fg = TransactionProvider(
        ledgerLock: sharedLock,
        smsService: SmsService(
          checkSmsPermission: () async => PermissionStatus.granted,
          requestSmsPermission: () async => PermissionStatus.granted,
        ),
        resyncFetcher: () async => [
          SmsMessageModel(
            id: 'sms-1',
            body: 'Rs 450 debited from A/c XX1234 to Zomato on 12-10-26',
            date: DateTime(2026, 10, 12),
          ),
        ],
      );
      await fg.ready;
      await fg.syncFromSmsDetailed(requestPermission: false);
      expect(fg.transactions, hasLength(1));

      // Second engine (simulating headless Android WorkManager worker).
      final bg = TransactionProvider(
        ledgerLock: sharedLock,
        smsService: SmsService(
          checkSmsPermission: () async => PermissionStatus.granted,
          requestSmsPermission: () async => PermissionStatus.granted,
        ),
        resyncFetcher: () async => [
          SmsMessageModel(
            id: 'sms-1',
            body: 'Rs 450 debited from A/c XX1234 to Zomato on 12-10-26',
            date: DateTime(2026, 10, 12),
          ),
          SmsMessageModel(
            id: 'sms-2',
            body: 'Rs 800 debited from A/c XX1234 to Swiggy on 12-10-26',
            date: DateTime(2026, 10, 12),
          ),
        ],
      );
      await bg.ready;

      // Foreground manually edits sms-1 while background engine runs sync.
      await Future.wait([
        fg.updateTransaction(
          'sms-1',
          amount: 49900,
          merchant: 'Edited Foreground',
          category: 'Dining',
          type: TransactionType.expense,
          isExcluded: true,
          bank: 'HDFC Bank',
        ),
        bg.syncFromSmsDetailed(requestPermission: false),
      ]);

      await fg.reloadIfRevisionChanged();
      expect(fg.transactions, hasLength(2));
      final row1 = fg.transactions.firstWhere((t) => t.id == 'sms-1');
      expect(row1.amountMinor, 49900);
      expect(row1.merchant, 'Edited Foreground');
      expect(row1.category, 'Dining');
      expect(row1.isExcluded, isTrue);
      expect(fg.transactions.any((t) => t.id == 'sms-2'), isTrue);

      fg.dispose();
      bg.dispose();
    });

    test('encrypted backup round-trips duplicateCandidateOf and smsEdits',
        () async {
      final cache = TransactionCacheService();
      await cache.init();
      final flagged = _tx(
        id: 'gmail:dup1',
        amountMinor: 35000,
        merchant: 'Swiggy',
        source: 'Email-Gmail',
        date: DateTime(2026, 10, 12),
      ).copyWith(
        needsReview: true,
        isExcluded: true,
        duplicateCandidateOf: 'sms-orig',
      );
      await cache.put(flagged);
      final backup = await cache.exportToJsonString(includeSensitive: true);

      await cache.clearAll();
      await cache.importFromJsonString(backup, replace: true);
      final loaded = await cache.loadAll();
      expect(loaded, hasLength(1));
      expect(loaded.single.duplicateCandidateOf, 'sms-orig');
      expect(loaded.single.needsReview, isTrue);
      expect(loaded.single.isExcluded, isTrue);
    });

    test('pending journal from interrupted write recovers on reloadFromDisk',
        () async {
      final cache1 = TransactionCacheService();
      await cache1.init();
      await cache1.put(
        _tx(
          id: 'sms-a',
          amountMinor: 10000,
          merchant: 'Initial',
          source: 'SMS-Parser',
          date: DateTime(2026, 10, 10),
        ),
      );
      // Simulate interrupted write leaving a pending journal on disk.
      final cache2 = TransactionCacheService(
        writeHook: (op, key) async {
          if (op == 'write_index') throw StateError('killed mid-write');
        },
      );
      await cache2.init();
      try {
        await cache2.put(
          _tx(
            id: 'sms-b',
            amountMinor: 20000,
            merchant: 'Second',
            source: 'SMS-Parser',
            date: DateTime(2026, 10, 11),
          ),
        );
      } catch (_) {}

      await cache1.reloadFromDisk();
      final rows = await cache1.loadAll();
      expect(rows.map((r) => r.id), contains('sms-a'));
      // Verify JSON backup remains valid and uncorrupted.
      final jsonStr = await cache1.exportToJsonString(includeSensitive: true);
      expect(jsonDecode(jsonStr)['transactions'], isNotEmpty);
    });
  });

  group('independent SMS/Gmail WorkManager schedules, auth, and offline', () {
    test('independent intervals, replace policy, and sign-out cancellation',
        () async {
      final tx = TransactionProvider();
      await tx.ready;
      final wm = _RecordingWorkScheduler()
        ..fakeNextSms = DateTime.utc(2027, 1, 2, 13, 0)
        ..fakeNextGmail = DateTime.utc(2027, 1, 2, 14, 0);
      final auto = AutoSyncController(
        transactions: tx,
        smsScheduler: _FakeTimerScheduler(),
        gmailScheduler: _FakeTimerScheduler(),
        backgroundScheduler: wm,
      );
      await auto.ready;
      // Startup reconciliation uses KEEP (replace: false), avoiding resets.
      expect(wm.syncCalls.first.$2, isFalse);

      // Verify every required selectable interval (all 7 + Off) independently.
      const requiredMinutes = <AutoSyncInterval, int?>{
        AutoSyncInterval.off: null,
        AutoSyncInterval.m15: 15,
        AutoSyncInterval.m30: 30,
        AutoSyncInterval.m45: 45,
        AutoSyncInterval.h1: 60,
        AutoSyncInterval.h2: 120,
        AutoSyncInterval.h12: 720,
        AutoSyncInterval.h24: 1440,
      };
      for (final entry in requiredMinutes.entries) {
        await auto.setSmsInterval(entry.key);
        expect(auto.config.effectiveSmsInterval, entry.key);
        expect(
            auto.config.effectiveSmsInterval.duration?.inMinutes, entry.value);
        expect(auto.config.effectiveSmsInterval.isEnabled, entry.value != null);
      }

      await auto.setSmsInterval(AutoSyncInterval.m15);
      await auto.setGmailInterval(AutoSyncInterval.h12);
      expect(auto.config.effectiveSmsInterval, AutoSyncInterval.m15);
      expect(auto.config.effectiveGmailInterval, AutoSyncInterval.h12);
      expect(wm.syncCalls.last.$2, isTrue);
      expect(auto.snapshot.nextSmsApproxAt, wm.fakeNextSms);
      expect(auto.snapshot.nextGmailApproxAt, wm.fakeNextGmail);

      // Account sign-out cancels all WorkManager jobs immediately.
      await auto.handleAuthChanged(
        signedIn: true,
        uid: 'user-a',
        firebaseAvailable: true,
      );
      await auto.handleAuthChanged(
        signedIn: false,
        uid: null,
        firebaseAvailable: true,
      );
      expect(wm.cancelAllCalls, greaterThanOrEqualTo(1));
      expect(auto.config.smsEnabled, isFalse);
      expect(auto.config.gmailEnabled, isFalse);

      // Account switch resets Gmail and SMS toggles for the new user.
      await auto.handleAuthChanged(
        signedIn: true,
        uid: 'user-a',
        firebaseAvailable: true,
      );
      await auto.setSmsInterval(AutoSyncInterval.m30);
      await auto.handleAuthChanged(
        signedIn: true,
        uid: 'user-b',
        firebaseAvailable: true,
      );
      expect(auto.config.smsEnabled, isFalse);
      expect(auto.config.gmailEnabled, isFalse);

      auto.dispose();
      tx.dispose();
    });

    test('offline recovery and worker outcome mapping avoid retry storms',
        () async {
      var online = false;
      final gmail = _SyntheticGmail(
        alerts: [
          GmailAlert(
            id: 'g-recover',
            subject: 'Transaction alert',
            from: 'HDFC Bank <alerts@hdfcbank.net>',
            text: 'Rs 250 debited from A/c XX1234 to Metro on 12-10-26',
            date: DateTime.utc(2026, 10, 12, 10),
          ),
        ],
      );
      final tx = TransactionProvider();
      await tx.ready;
      final auto = AutoSyncController(
        transactions: tx,
        smsScheduler: _FakeTimerScheduler(),
        gmailScheduler: _FakeTimerScheduler(),
        backgroundScheduler: _RecordingWorkScheduler(),
        gmailSourceFactory: () => gmail,
        isOnlineCheck: () async => online,
      );
      await auto.ready;
      await auto.setGmailInterval(AutoSyncInterval.h1);

      expect(await auto.runWorkerSource('gmail'), 'offline');
      expect(auto.snapshot.lastGmailSuccessAt, isNull);
      expect(auto.snapshot.lastGmailAttemptAt, isNotNull);

      // Expired Gmail auth maps to non-retryable auth_expired outcome.
      online = true;
      gmail.error = const EmailAuthExpiredException();
      expect(await auto.runWorkerSource('gmail'), 'auth_expired');
      expect(auto.snapshot.lastGmailSuccessAt, isNull);

      // Once reconnected and online, recovery imports and advances timestamp.
      gmail.error = null;
      expect(await auto.runWorkerSource('gmail'), 'succeeded');
      expect(auto.snapshot.lastGmailSuccessAt, isNotNull);
      expect(auto.snapshot.totalImported, 1);

      // Simulate a concurrent headless worker writing an SMS success timestamp
      // and imported count directly to disk while foreground holds stale state.
      final bgTime = DateTime.utc(2027, 1, 2, 16, 0);
      final store = AutoSyncStore();
      final (diskSnap, _) = await store.loadSnapshot();
      await store.saveSnapshot(
        diskSnap.copyWith(
          lastSmsSuccessAt: bgTime,
          totalImported: diskSnap.totalImported + 3,
        ),
      );
      // Foreground runs Gmail again with stale _snapshot; SMS timestamp and
      // background import counter must be preserved via fresh-disk merge.
      expect(await auto.runWorkerSource('gmail'), 'succeeded');
      expect(auto.snapshot.lastSmsSuccessAt, bgTime);
      expect(auto.snapshot.totalImported, 4);

      // When WorkManager returns null (e.g. 5s Flow timeout or no active
      // worker), never fabricate a scheduled run from prior attempt/success.
      expect(auto.snapshot.nextGmailApproxAt, isNull);
      expect(auto.snapshot.nextSmsApproxAt, isNull);

      auto.dispose();
      tx.dispose();
    });

    test(
        'AndroidManifest declares no exact alarms, RECEIVE_SMS, or foreground service',
        () {
      final raw =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      final manifest = raw.replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');
      expect(manifest, isNot(contains('android.permission.RECEIVE_SMS')));
      expect(manifest, isNot(contains('SCHEDULE_EXACT_ALARM')));
      expect(manifest, isNot(contains('USE_EXACT_ALARM')));
      expect(manifest, isNot(contains('FOREGROUND_SERVICE')));
      expect(
        manifest,
        isNot(contains('REQUEST_IGNORE_BATTERY_OPTIMIZATIONS')),
      );
    });

    test(
        'SMS 800-message ceiling marks truncated and holds smsCursor until clear',
        () async {
      final queriedCounts = <int>[];
      final base = DateTime.utc(2026, 10, 20, 12, 0);
      final priorCursor = DateTime.utc(2026, 10, 10, 12, 0);
      final store = AutoSyncStore();
      await store.advanceSmsCursor(priorCursor);

      var returnOlderPastWindow = false;
      final sms = SmsService(
        checkSmsPermission: () async => PermissionStatus.granted,
        requestSmsPermission: () async => PermissionStatus.granted,
        queryInbox: ({required int count}) async {
          queriedCounts.add(count);
          return List.generate(count, (i) {
            final isOldest = i == count - 1;
            final date = (returnOlderPastWindow && isOldest)
                ? DateTime(2026, 10, 1, 8, 0)
                : base.subtract(Duration(minutes: i));
            return SmsMessage.fromJson({
              '_id': i + 1,
              'body': i == 0
                  ? 'Rs 250 debited from A/c XX1234 to Metro on 20-10-26'
                  : 'Your OTP is 123456',
              'date': date.millisecondsSinceEpoch,
            });
          });
        },
      );

      final tx = TransactionProvider(smsService: sms);
      await tx.ready;
      final report1 = await tx.syncFromSmsDetailed(requestPermission: false);
      expect(queriedCounts, [150, 800]);
      expect(report1.succeeded, isTrue);
      expect(report1.truncated, isTrue);
      expect(report1.imported, 1);
      // Cursor must NOT advance past unprocessed older messages.
      expect(await store.loadSmsCursor(), priorCursor);

      // Once the oldest returned message reaches past the overlap window, the
      // incremental scan stays at 150 and advances the cursor without dupes.
      returnOlderPastWindow = true;
      queriedCounts.clear();
      final report2 = await tx.syncFromSmsDetailed(requestPermission: false);
      expect(queriedCounts, [150]);
      expect(report2.succeeded, isTrue);
      expect(report2.truncated, isFalse);
      expect(report2.imported, 0);
      expect(await store.loadSmsCursor(), base);

      tx.dispose();
    });
  });
}
