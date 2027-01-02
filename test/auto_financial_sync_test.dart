import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:spendsense/models/transaction_model.dart';
import 'package:spendsense/providers/auto_sync_controller.dart';
import 'package:spendsense/providers/transaction_provider.dart';
import 'package:spendsense/screens/auto_sync_settings_screen.dart';
import 'package:spendsense/services/auto_sync_settings.dart';
import 'package:spendsense/services/email/gmail_email_source.dart';
import 'package:spendsense/services/sms_service.dart';
import 'package:spendsense/services/work_manager_bridge.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';

class _FakeBackgroundWorkScheduler implements BackgroundWorkScheduler {
  AutoSyncConfig? lastConfig;
  bool? lastReplace;
  int cancelAllCalls = 0;
  final List<String> cancelledSources = [];

  @override
  Future<void> syncSchedule(AutoSyncConfig config,
      {bool replace = false}) async {
    lastConfig = config;
    lastReplace = replace;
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
  Future<DateTime?> nextApproximateRun(String source) async => null;
}

class _FakeScheduler implements AutoSyncScheduler {
  Duration? scheduledInterval;
  Future<void> Function()? _onTick;
  int cancelCount = 0;

  @override
  void schedule(Duration interval, Future<void> Function() onTick) {
    scheduledInterval = interval;
    _onTick = onTick;
  }

  @override
  void cancel() {
    cancelCount++;
    scheduledInterval = null;
    _onTick = null;
  }

  @override
  void dispose() => cancel();

  Future<void> tick() async {
    final cb = _onTick;
    if (cb != null) await cb();
  }
}

class _SyntheticGmailSource extends GmailEmailSource {
  _SyntheticGmailSource({
    this.consent = true,
    this.alerts = const [],
    this.error,
    this.gate,
  });

  bool consent;
  List<GmailAlert> alerts;
  Object? error;
  Completer<void>? gate;
  int fetchCalls = 0;
  DateTime? lastMarkedSynced;
  DateTime? lastCursor;

  @override
  Future<bool> hasConsent() async => consent;

  @override
  Future<List<GmailAlert>> fetchBankAlerts({
    required Set<String> seenIds,
    DateTime? since,
  }) async {
    fetchCalls++;
    if (gate != null) await gate!.future;
    if (error != null) throw error!;
    return [
      for (final a in alerts)
        if (!seenIds.contains('gmail:${a.id}')) a,
    ];
  }

  @override
  Future<DateTime?> lastSyncAt() async => lastCursor;

  @override
  Future<void> markImported(DateTime newestMessageTime) async {
    lastCursor = newestMessageTime;
  }

  @override
  Future<void> markSyncedAt(DateTime when) async {
    lastMarkedSynced = when;
  }
}

SmsMessageModel _syntheticSms(String id, {int rupees = 450}) => SmsMessageModel(
      id: id,
      body: 'Rs $rupees debited from A/c XX1234 to SyntheticCafe on 12-10-26',
      date: DateTime(2026, 10, 12),
    );

GmailAlert _syntheticAlert(String id, {int rupees = 750}) => GmailAlert(
      id: id,
      subject: 'Transaction alert',
      from: 'Bank Alerts <alerts@hdfcbank.net>',
      text: 'Rs $rupees debited from A/c XX5678 to SyntheticMart on 12-10-26',
      date: DateTime.utc(2026, 10, 12, 10),
    );

Future<
    ({
      TransactionProvider tx,
      AutoSyncController auto,
      _FakeScheduler scheduler,
      _FakeScheduler gmailScheduler,
      _SyntheticGmailSource gmail,
    })> _harness({
  Map<String, Object> prefs = const {},
  bool withStartDate = true,
  bool smsGranted = true,
  bool gmailConsent = true,
  bool online = true,
  DateTime? now,
  List<SmsMessageModel> Function()? smsInbox,
  Object? smsError,
  Completer<void>? smsGate,
  List<GmailAlert> Function()? gmailInbox,
  Object? gmailError,
  Completer<void>? gmailGate,
  int Function()? onSmsPermissionRequest,
}) async {
  SharedPreferences.setMockInitialValues({
    if (withStartDate)
      'sms_scan_start_date': DateTime(2026, 1, 1).toIso8601String(),
    ...prefs,
  });
  return _harnessKeepPrefs(
    smsGranted: smsGranted,
    gmailConsent: gmailConsent,
    online: online,
    now: now,
    smsInbox: smsInbox,
    smsError: smsError,
    smsGate: smsGate,
    gmailInbox: gmailInbox,
    gmailError: gmailError,
    gmailGate: gmailGate,
    onSmsPermissionRequest: onSmsPermissionRequest,
  );
}

Future<
    ({
      TransactionProvider tx,
      AutoSyncController auto,
      _FakeScheduler scheduler,
      _FakeScheduler gmailScheduler,
      _SyntheticGmailSource gmail,
    })> _harnessKeepPrefs({
  bool smsGranted = true,
  bool gmailConsent = true,
  bool online = true,
  DateTime? now,
  List<SmsMessageModel> Function()? smsInbox,
  Object? smsError,
  Completer<void>? smsGate,
  List<GmailAlert> Function()? gmailInbox,
  Object? gmailError,
  Completer<void>? gmailGate,
  int Function()? onSmsPermissionRequest,
}) async {
  var current = now ?? DateTime.utc(2027, 1, 2, 12, 0);
  final gmail = _SyntheticGmailSource(
    consent: gmailConsent,
    alerts: gmailInbox?.call() ?? const [],
    error: gmailError,
    gate: gmailGate,
  );
  final scheduler = _FakeScheduler();
  final gmailScheduler = _FakeScheduler();
  final tx = TransactionProvider(
    smsService: SmsService(
      checkSmsPermission: () async =>
          smsGranted ? PermissionStatus.granted : PermissionStatus.denied,
      requestSmsPermission: () async {
        onSmsPermissionRequest?.call();
        return smsGranted ? PermissionStatus.granted : PermissionStatus.denied;
      },
      openSettings: () async => true,
    ),
    resyncFetcher: () async {
      if (smsGate != null) await smsGate.future;
      if (smsError != null) throw smsError;
      return smsInbox?.call() ?? const [];
    },
  );
  await tx.ready;
  final auto = AutoSyncController(
    transactions: tx,
    smsScheduler: scheduler,
    gmailScheduler: gmailScheduler,
    backgroundScheduler: _FakeBackgroundWorkScheduler(),
    gmailSourceFactory: () {
      gmail.alerts = gmailInbox?.call() ?? gmail.alerts;
      return gmail;
    },
    isOnlineCheck: () async => online,
    clock: () => current,
  );
  await auto.ready;
  return (
    tx: tx,
    auto: auto,
    scheduler: scheduler,
    gmailScheduler: gmailScheduler,
    gmail: gmail,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('intervals, default and persistence across restart', () {
    test('supports Off, 15/30/45 min, 1/2/12/24 hr and defaults to 1 hour', () {
      expect(
        AutoSyncInterval.values.map((v) => v.minutes).toList(),
        [0, 15, 30, 45, 60, 120, 720, 1440],
      );
      expect(AutoSyncInterval.defaultEnabled, AutoSyncInterval.h1);
      expect(AutoSyncInterval.fromMinutes(null), AutoSyncInterval.off);
      expect(AutoSyncInterval.fromMinutes(999), AutoSyncInterval.off);
    });

    test('settings persist after simulated app restart', () async {
      final first = await _harness();
      expect(first.auto.config.enabled, isFalse);
      expect(first.auto.config.interval, AutoSyncInterval.h1);
      expect(first.scheduler.scheduledInterval, isNull);

      // Turning on defaults to 1 hour.
      await first.auto.setSmsEnabled(true);
      await first.auto.setEnabled(true);
      expect(first.auto.config.interval, AutoSyncInterval.h1);
      expect(first.scheduler.scheduledInterval, const Duration(hours: 1));

      await first.auto.setInterval(AutoSyncInterval.m45);
      await first.auto.setGmailEnabled(true);
      expect(
        first.scheduler.scheduledInterval,
        const Duration(minutes: 45),
      );
      first.auto.dispose();
      first.tx.dispose();

      // Simulate restart with persisted SharedPreferences.
      final restarted = await _harnessKeepPrefs();
      expect(restarted.auto.config.enabled, isTrue);
      expect(restarted.auto.config.interval, AutoSyncInterval.m45);
      expect(restarted.auto.config.smsEnabled, isTrue);
      expect(restarted.auto.config.gmailEnabled, isTrue);
      expect(
        restarted.scheduler.scheduledInterval,
        const Duration(minutes: 45),
      );
      restarted.auto.dispose();
      restarted.tx.dispose();
    });

    test('Off / manual-only disables automatic ticks and resume catch-up',
        () async {
      final h = await _harness(
        smsInbox: () => [_syntheticSms('s1')],
        gmailInbox: () => [_syntheticAlert('g1')],
      );
      await h.auto.setSmsEnabled(true);
      await h.auto.setGmailEnabled(true);
      await h.auto.setInterval(AutoSyncInterval.off);

      expect(h.scheduler.scheduledInterval, isNull);
      expect(await h.auto.onAppForeground(), isNull);
      expect(await h.auto.maybeRunScheduledSync(), isNull);
      expect(h.tx.transactions, isEmpty);

      // Manual Sync now still works when Off.
      final manual = await h.auto.syncNow();
      expect(manual.status, AutoSyncStatus.succeeded);
      expect(h.tx.transactions, hasLength(2));
      h.auto.dispose();
      h.tx.dispose();
    });
  });

  group('independent source toggles and privacy boundary', () {
    test('SMS-only never touches Gmail; Gmail-only never reads SMS', () async {
      var smsCalls = 0;
      final hSms = await _harness(
        smsInbox: () {
          smsCalls++;
          return [_syntheticSms('s1')];
        },
        gmailInbox: () => [_syntheticAlert('g1')],
      );
      await hSms.auto.setSmsEnabled(true);
      await hSms.auto.setEnabled(true);
      await hSms.scheduler.tick();
      expect(smsCalls, 1);
      expect(hSms.gmail.fetchCalls, 0);
      expect(hSms.tx.transactions.map((t) => t.id), ['s1']);
      hSms.auto.dispose();
      hSms.tx.dispose();

      smsCalls = 0;
      final hGmail = await _harness(
        smsInbox: () {
          smsCalls++;
          return [_syntheticSms('s1')];
        },
        gmailInbox: () => [_syntheticAlert('g1')],
      );
      await hGmail.auto.setGmailEnabled(true);
      await hGmail.auto.setEnabled(true);
      await hGmail.gmailScheduler.tick();
      expect(smsCalls, 0);
      expect(hGmail.gmail.fetchCalls, 1);
      expect(hGmail.tx.transactions.map((t) => t.id), ['gmail:g1']);

      // Ensure persisted auto_sync_* keys contain no message bodies or PII.
      final prefs = await SharedPreferences.getInstance();
      final autoKeys = prefs.getKeys().where((k) => k.startsWith('auto_sync_'));
      final serialized =
          autoKeys.map((k) => '$k=${prefs.get(k)}').join('\n').toLowerCase();
      expect(serialized, isNot(contains('syntheticmart')));
      expect(serialized, isNot(contains('syntheticcafe')));
      expect(serialized, isNot(contains('xx5678')));
      expect(serialized, isNot(contains('hdfcbank')));
      hGmail.auto.dispose();
      hGmail.tx.dispose();
    });
  });

  group('overlap prevention and interrupted sync', () {
    test('prevents overlapping manual and scheduled runs', () async {
      final gate = Completer<void>();
      var smsCalls = 0;
      final h = await _harness(
        smsGate: gate,
        smsInbox: () {
          smsCalls++;
          return [_syntheticSms('s1')];
        },
      );
      await h.auto.setSmsEnabled(true);
      await h.auto.setEnabled(true);

      final firstFuture = h.auto.syncNow();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(h.auto.isRunning, isTrue);

      final overlappingManual = await h.auto.syncNow();
      expect(overlappingManual.status, AutoSyncStatus.busy);
      expect(overlappingManual.skippedBecauseBusy, isTrue);

      final overlappingScheduled = await h.auto.maybeRunScheduledSync();
      expect(overlappingScheduled, isNull);

      // Direct Gmail import against TransactionProvider is also blocked.
      await expectLater(
        h.tx.importFromGmail(source: h.gmail),
        throwsA(isA<EmailImportBusyException>()),
      );

      gate.complete();
      final result = await firstFuture;
      expect(result.status, AutoSyncStatus.succeeded);
      expect(smsCalls, 1);
      h.auto.dispose();
      h.tx.dispose();
    });

    test('interrupted sync marker surfaces on next launch without success bump',
        () async {
      final h = await _harness(
        prefs: {
          AutoSyncStore.inProgressKey: true,
          AutoSyncStore.statusKey: AutoSyncStatus.running.name,
        },
      );

      expect(h.auto.wasInterruptedOnLastLaunch, isTrue);
      expect(h.auto.snapshot.status, AutoSyncStatus.interrupted);
      expect(h.auto.snapshot.lastSuccessAt, isNull);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(AutoSyncStore.inProgressKey), isFalse);
      h.auto.dispose();
      h.tx.dispose();
    });
  });

  group('offline, revoked permissions, expired Gmail auth, and scan failures',
      () {
    test('offline mode blocks Gmail visibly while local SMS still works',
        () async {
      final h = await _harness(
        online: false,
        smsInbox: () => [_syntheticSms('s-offline')],
        gmailInbox: () => [_syntheticAlert('g-offline')],
      );
      await h.auto.setSmsEnabled(true);
      await h.auto.setGmailEnabled(true);

      final result = await h.auto.syncNow();
      expect(result.status, AutoSyncStatus.partialFailure);
      expect(h.gmail.fetchCalls, 0);
      expect(h.auto.snapshot.lastSmsSuccessAt, isNotNull);
      expect(h.auto.snapshot.lastGmailSuccessAt, isNull);
      expect(h.auto.snapshot.gmailError, contains('Offline'));
      expect(h.tx.transactions.map((t) => t.id), ['s-offline']);
      h.auto.dispose();
      h.tx.dispose();
    });

    test('offline Gmail-only run reports offline and never advances success',
        () async {
      final h = await _harness(
        online: false,
        gmailInbox: () => [_syntheticAlert('g-1')],
      );
      await h.auto.setGmailEnabled(true);

      final result = await h.auto.syncNow();
      expect(result.status, AutoSyncStatus.offline);
      expect(h.gmail.fetchCalls, 0);
      expect(h.auto.snapshot.lastSuccessAt, isNull);
      expect(h.auto.snapshot.lastGmailSuccessAt, isNull);
      h.auto.dispose();
      h.tx.dispose();
    });

    test('revoked SMS permission stops scheduled scan without prompting',
        () async {
      var promptCalls = 0;
      var inboxReads = 0;
      final h = await _harness(
        smsGranted: false,
        onSmsPermissionRequest: () => promptCalls++,
        smsInbox: () {
          inboxReads++;
          return [_syntheticSms('s-1')];
        },
      );
      await h.auto.setSmsEnabled(true);
      await h.auto.setEnabled(true);

      final result = await h.auto.maybeRunScheduledSync();
      expect(result?.status, AutoSyncStatus.permissionDenied);
      expect(promptCalls, 0, reason: 'automatic sync must never prompt user');
      expect(inboxReads, 0);
      expect(h.auto.snapshot.lastSmsSuccessAt, isNull);
      expect(h.auto.snapshot.lastSuccessAt, isNull);
      expect(h.auto.snapshot.smsError, contains('revoked'));
      h.auto.dispose();
      h.tx.dispose();
    });

    test('expired Gmail auth surfaces authExpired and preserves cursor',
        () async {
      final h = await _harness(
        gmailError: const EmailAuthExpiredException(),
      );
      await h.auto.setGmailEnabled(true);

      final result = await h.auto.syncNow();
      expect(result.status, AutoSyncStatus.authExpired);
      expect(h.auto.snapshot.lastGmailSuccessAt, isNull);
      expect(h.auto.snapshot.lastSuccessAt, isNull);
      expect(h.gmail.lastCursor, isNull);
      expect(h.gmail.lastMarkedSynced, isNull);
      expect(h.auto.snapshot.gmailError, contains('Reconnect Gmail'));
      h.auto.dispose();
      h.tx.dispose();
    });

    test('failed SMS scan is never treated as an empty successful result',
        () async {
      final h = await _harness(
        smsError: StateError('content provider crashed'),
      );
      await h.auto.setSmsEnabled(true);

      final result = await h.auto.syncNow();
      expect(result.status, AutoSyncStatus.failed);
      expect(h.auto.snapshot.lastSmsSuccessAt, isNull);
      expect(h.auto.snapshot.lastSuccessAt, isNull);
      expect(h.tx.syncFailure, SyncFailure.scanFailed);
      h.auto.dispose();
      h.tx.dispose();
    });
  });

  group('repeated imports preserve user edits and avoid duplicates', () {
    test('edited SMS and Gmail rows survive repeated syncs and restart',
        () async {
      final h = await _harness(
        smsInbox: () => [_syntheticSms('s-dup', rupees: 450)],
        gmailInbox: () => [_syntheticAlert('g-dup', rupees: 750)],
      );
      await h.auto.setSmsEnabled(true);
      await h.auto.setGmailEnabled(true);

      final first = await h.auto.syncNow();
      expect(first.status, AutoSyncStatus.succeeded);
      expect(h.tx.transactions, hasLength(2));

      // Edit both transactions as the user.
      await h.tx.updateTransaction(
        's-dup',
        amount: 51200,
        merchant: 'User Edited Cafe',
        category: 'Entertainment',
        type: TransactionType.expense,
        isExcluded: true,
        bank: 'User Bank',
      );
      await h.tx.updateTransaction(
        'gmail:g-dup',
        amount: 88900,
        merchant: 'User Edited Mart',
        category: 'Travel',
        type: TransactionType.expense,
        isExcluded: true,
        bank: 'User Card',
      );

      // Repeat sync multiple times with identical synthetic payloads.
      await h.auto.syncNow();
      await h.auto.syncNow();
      h.auto.dispose();
      h.tx.dispose();

      // Simulate restart and run another sync.
      final restarted = await _harnessKeepPrefs(
        smsInbox: () => [_syntheticSms('s-dup', rupees: 450)],
        gmailInbox: () => [_syntheticAlert('g-dup', rupees: 750)],
      );
      await restarted.auto.syncNow();

      expect(restarted.tx.transactions, hasLength(2));
      final smsRow =
          restarted.tx.transactions.firstWhere((t) => t.id == 's-dup');
      final gmailRow =
          restarted.tx.transactions.firstWhere((t) => t.id == 'gmail:g-dup');
      expect(smsRow.amountMinor, 51200);
      expect(smsRow.merchant, 'User Edited Cafe');
      expect(smsRow.category, 'Entertainment');
      expect(smsRow.isExcluded, isTrue);
      expect(smsRow.bank, 'User Bank');
      expect(gmailRow.amountMinor, 88900);
      expect(gmailRow.merchant, 'User Edited Mart');
      expect(gmailRow.category, 'Travel');
      expect(gmailRow.isExcluded, isTrue);
      expect(gmailRow.bank, 'User Card');
      restarted.auto.dispose();
      restarted.tx.dispose();
    });
  });

  group('AutoSyncSettingsScreen UI and pre-enable explanations', () {
    testWidgets('shows intervals, limitations, and gates SMS/Gmail consent',
        (tester) async {
      AppColors.applyPalette(AppPalette.pastel);
      final h = await _harness();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: h.tx),
            ChangeNotifierProvider.value(value: h.auto),
          ],
          child: const MaterialApp(
            home: AutoSyncSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // All interval choices are present independently for SMS and Gmail.
      for (final option in AutoSyncInterval.values) {
        expect(find.byKey(ValueKey('sms-interval-${option.minutes}')),
            findsOneWidget);
      }
      expect(find.text('Sync now'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('gmail-interval-1440')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      for (final option in AutoSyncInterval.values) {
        expect(find.byKey(ValueKey('gmail-interval-${option.minutes}')),
            findsOneWidget);
      }

      await tester.scrollUntilVisible(
        find.textContaining('Exact timing and immediate delivery are not'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.textContaining('Exact timing and immediate delivery are not'),
        findsOneWidget,
      );

      // Scroll back to SMS switch -> READ_SMS dialog -> Cancel.
      await tester.scrollUntilVisible(
        find.text('SMS automatic sync'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('SMS automatic sync'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('SMS automatic sync'));
      await tester.pumpAndSettle();
      expect(find.text('Enable automatic SMS sync?'), findsOneWidget);
      expect(find.textContaining('READ_SMS'), findsWidgets);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(h.auto.config.smsEnabled, isFalse);

      // Scroll to Gmail switch -> gmail.readonly consent dialog -> Cancel.
      await tester.scrollUntilVisible(
        find.text('Gmail automatic sync'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Gmail automatic sync'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gmail automatic sync'));
      await tester.pumpAndSettle();
      expect(find.text('Enable automatic Gmail sync?'), findsOneWidget);
      expect(find.textContaining('gmail.readonly'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(h.auto.config.gmailEnabled, isFalse);

      h.auto.dispose();
      h.tx.dispose();
    });

    test('SmsService propagates fetch errors instead of returning empty list',
        () {
      final src = File('lib/services/sms_service.dart').readAsStringSync();
      expect(src, contains('rethrow;'));
      expect(src, isNot(contains('return [];')));
    });
  });
}
