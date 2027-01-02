import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../services/auto_sync_settings.dart';
import '../services/email/gmail_email_source.dart';
import '../services/work_manager_bridge.dart';
import 'transaction_provider.dart';

/// Foreground periodic timer seam (complementary to Android WorkManager).
abstract interface class AutoSyncScheduler {
  void schedule(Duration interval, Future<void> Function() onTick);
  void cancel();
  void dispose();
}

class ForegroundTimerSyncScheduler implements AutoSyncScheduler {
  Timer? _timer;

  @override
  void schedule(Duration interval, Future<void> Function() onTick) {
    cancel();
    _timer = Timer.periodic(interval, (_) {
      unawaited(onTick());
    });
  }

  @override
  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() => cancel();
}

/// Summary returned by one [AutoSyncController.syncNow] or scheduled run.
@immutable
class AutoSyncRunResult {
  final AutoSyncStatus status;
  final SmsSyncReport? smsReport;
  final GmailSyncReport? gmailReport;
  final String? smsError;
  final String? gmailError;
  final bool skippedBecauseBusy;

  const AutoSyncRunResult({
    required this.status,
    this.smsReport,
    this.gmailReport,
    this.smsError,
    this.gmailError,
    this.skippedBecauseBusy = false,
  });
}

/// Coordinates independent SMS and Gmail automatic synchronization across:
///  * foreground timers + resume catch-up, and
///  * native Android WorkManager periodic background workers (screen locked,
///    app backgrounded, process reclaimed, device restarted).
///
/// Safety guarantees:
///  * Separate SMS and Gmail enable toggles and independent intervals
///    (Off, 15m, 30m, 45m, 1h default after opt-in, 2h, 12h, 24h).
///  * Cross-engine serialized writes via [TransactionProvider] + [LedgerLock].
///  * Reconciles SMS ↔ Gmail duplicates without double-counting or auto-merging
///    solely on amount; ambiguous matches are retained for review.
///  * Never advances last-successful-sync timestamps on failed, offline,
///    permission-denied, expired-auth, consent-required, busy, or interrupted
///    runs.
///  * Cancels scheduled WorkManager work on disable, Gmail disconnect, sign-out,
///    or account switch.
class AutoSyncController with ChangeNotifier {
  AutoSyncController({
    required TransactionProvider transactions,
    AutoSyncStore? store,
    AutoSyncScheduler? smsScheduler,
    AutoSyncScheduler? gmailScheduler,
    BackgroundWorkScheduler? backgroundScheduler,
    GmailEmailSource Function()? gmailSourceFactory,
    Future<bool> Function()? isOnlineCheck,
    DateTime Function()? clock,
  })  : _transactions = transactions,
        _store = store ?? AutoSyncStore(),
        _smsScheduler = smsScheduler ?? ForegroundTimerSyncScheduler(),
        _gmailScheduler = gmailScheduler ?? ForegroundTimerSyncScheduler(),
        _backgroundScheduler =
            backgroundScheduler ?? AndroidWorkManagerBridge.shared,
        _gmailSourceFactory = gmailSourceFactory ?? GmailEmailSource.new,
        _isOnlineCheck = isOnlineCheck ?? _defaultIsOnlineCheck,
        _clock = clock ?? DateTime.now {
    _ready = _init();
  }

  final TransactionProvider _transactions;
  final AutoSyncStore _store;
  final AutoSyncScheduler _smsScheduler;
  final AutoSyncScheduler _gmailScheduler;
  final BackgroundWorkScheduler _backgroundScheduler;
  final GmailEmailSource Function() _gmailSourceFactory;
  final Future<bool> Function() _isOnlineCheck;
  final DateTime Function() _clock;

  late final Future<void> _ready;
  bool _initialized = false;
  bool _disposed = false;
  bool _wasInterruptedOnLastLaunch = false;
  AutoSyncConfig _config = const AutoSyncConfig();
  AutoSyncSnapshot _snapshot = const AutoSyncSnapshot();
  Future<AutoSyncRunResult>? _runInFlight;
  String? _activeUid;

  Future<void> get ready => _ready;
  bool get isInitialized => _initialized;
  bool get isRunning => _runInFlight != null;
  bool get wasInterruptedOnLastLaunch => _wasInterruptedOnLastLaunch;
  AutoSyncConfig get config => _config;
  AutoSyncSnapshot get snapshot => _snapshot;

  static Future<bool> _defaultIsOnlineCheck() async {
    try {
      final result = await Connectivity().checkConnectivity();
      return result != ConnectivityResult.none;
    } catch (_) {
      return false;
    }
  }

  void _notifyIfAlive() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _init() async {
    _config = await _store.loadConfig();
    final (loaded, interrupted) = await _store.loadSnapshot();
    _snapshot = loaded;
    _wasInterruptedOnLastLaunch = interrupted;
    _activeUid = await _store.loadOwnerUid();
    _initialized = true;

    final bridge = _backgroundScheduler;
    if (bridge is AndroidWorkManagerBridge) {
      bridge.setForegroundHandler(
        (source) => runWorkerSource(source),
        () async {
          await _transactions.reloadIfRevisionChanged();
          await refreshFromDisk();
        },
      );
    }

    await _applySchedule(replace: false);
    await _refreshNextScheduleTimes();
    _notifyIfAlive();
  }

  /// Reloads config/status/timestamps from disk after a background WorkManager
  /// run completed while the app was backgrounded or killed.
  Future<void> refreshFromDisk() async {
    _config = await _store.loadConfig();
    final (loaded, interrupted) = await _store.loadSnapshot();
    _snapshot = loaded;
    if (interrupted) _wasInterruptedOnLastLaunch = true;
    await _refreshNextScheduleTimes();
    _notifyIfAlive();
  }

  Future<void> _refreshNextScheduleTimes() async {
    DateTime? nextSms;
    DateTime? nextGmail;
    final smsDur = _config.effectiveSmsInterval.duration;
    if (smsDur != null) {
      nextSms = await _backgroundScheduler.nextApproximateRun('sms');
      nextSms ??= (_snapshot.lastSmsAttemptAt ?? _snapshot.lastSmsSuccessAt)
          ?.add(smsDur);
    }
    final gmailDur = _config.effectiveGmailInterval.duration;
    if (gmailDur != null) {
      nextGmail = await _backgroundScheduler.nextApproximateRun('gmail');
      nextGmail ??=
          (_snapshot.lastGmailAttemptAt ?? _snapshot.lastGmailSuccessAt)
              ?.add(gmailDur);
    }
    _snapshot = _snapshot.copyWith(
      nextSmsApproxAt: nextSms,
      clearNextSmsApproxAt: nextSms == null,
      nextGmailApproxAt: nextGmail,
      clearNextGmailApproxAt: nextGmail == null,
    );
  }

  Future<void> _applySchedule({required bool replace}) async {
    final smsDur = _config.effectiveSmsInterval.duration;
    if (smsDur == null) {
      _smsScheduler.cancel();
    } else {
      _smsScheduler.schedule(smsDur, () async {
        await maybeRunScheduledSync(onlySource: 'sms');
      });
    }

    final gmailDur = _config.effectiveGmailInterval.duration;
    if (gmailDur == null) {
      _gmailScheduler.cancel();
    } else {
      _gmailScheduler.schedule(gmailDur, () async {
        await maybeRunScheduledSync(onlySource: 'gmail');
      });
    }

    await _backgroundScheduler.syncSchedule(_config, replace: replace);
  }

  /// Binds background sync to the signed-in account. On sign-out or account
  /// change, cancels existing WorkManager workers immediately so a worker
  /// never runs for a signed-out or mismatched account.
  Future<void> handleAuthChanged({
    required bool signedIn,
    required String? uid,
    required bool firebaseAvailable,
  }) async {
    await _ready;
    if (!firebaseAvailable) return;
    if (!signedIn || uid == null || uid.isEmpty) {
      if (_activeUid != null) {
        _activeUid = null;
        await _store.saveOwnerUid(null);
        await _backgroundScheduler.cancelAll();
        _smsScheduler.cancel();
        _gmailScheduler.cancel();
        _config = _config.copyWith(
          enabled: false,
          smsEnabled: false,
          gmailEnabled: false,
        );
        await _store.saveConfig(_config);
        await _refreshNextScheduleTimes();
        _notifyIfAlive();
      }
      return;
    }

    if (_activeUid != null && _activeUid != uid) {
      // Account switched: cancel old workers, reset Gmail sync toggle until
      // the new account explicitly consents/connects, and reset SMS cursor.
      await _backgroundScheduler.cancelAll();
      await _store.resetSmsCursor();
      _config = _config.copyWith(
        enabled: false,
        smsEnabled: false,
        gmailEnabled: false,
      );
      await _store.saveConfig(_config);
      _snapshot = const AutoSyncSnapshot();
      await _store.saveSnapshot(_snapshot);
    }

    _activeUid = uid;
    await _store.saveOwnerUid(uid);
    await _applySchedule(replace: false);
    await _refreshNextScheduleTimes();
    _notifyIfAlive();
  }

  /// Enables or disables automatic sync overall. Switching from Off to On
  /// defaults any unset/Off source interval to 1 hour.
  Future<void> setEnabled(bool enabled) async {
    await _ready;
    final nextInterval =
        _config.interval.isEnabled ? _config.interval : AutoSyncInterval.h1;
    await _updateConfig(
      _config.copyWith(enabled: enabled, interval: nextInterval),
    );
  }

  /// Legacy shared interval setter: updates both source intervals together.
  Future<void> setInterval(AutoSyncInterval interval) async {
    await _ready;
    if (interval == AutoSyncInterval.off) {
      await _updateConfig(_config.copyWith(enabled: false));
      return;
    }
    await _updateConfig(
      _config.copyWith(
        enabled: true,
        interval: interval,
        smsInterval: interval,
        gmailInterval: interval,
      ),
    );
  }

  /// Independent toggle for SMS automatic sync. Call only after explaining
  /// `READ_SMS` permission when [enabled] is true.
  Future<void> setSmsEnabled(bool enabled) async {
    await _ready;
    final nextSmsInterval = _config.smsInterval.isEnabled
        ? _config.smsInterval
        : AutoSyncInterval.h1;
    await _updateConfig(
      _config.copyWith(
        enabled: enabled ? true : (_config.gmailEnabled && _config.enabled),
        smsEnabled: enabled,
        smsInterval: nextSmsInterval,
      ),
    );
  }

  /// Independent interval selector for SMS automatic sync.
  Future<void> setSmsInterval(AutoSyncInterval interval) async {
    await _ready;
    if (interval == AutoSyncInterval.off) {
      await _updateConfig(
        _config.copyWith(smsEnabled: false, smsInterval: AutoSyncInterval.off),
      );
      return;
    }
    await _updateConfig(
      _config.copyWith(
        enabled: true,
        smsEnabled: true,
        smsInterval: interval,
      ),
    );
  }

  /// Independent toggle for Gmail automatic sync. Call only after explaining
  /// `gmail.readonly` consent when [enabled] is true.
  Future<void> setGmailEnabled(bool enabled) async {
    await _ready;
    final nextGmailInterval = _config.gmailInterval.isEnabled
        ? _config.gmailInterval
        : AutoSyncInterval.h1;
    await _updateConfig(
      _config.copyWith(
        enabled: enabled ? true : (_config.smsEnabled && _config.enabled),
        gmailEnabled: enabled,
        gmailInterval: nextGmailInterval,
      ),
    );
  }

  /// Independent interval selector for Gmail automatic sync.
  Future<void> setGmailInterval(AutoSyncInterval interval) async {
    await _ready;
    if (interval == AutoSyncInterval.off) {
      await _updateConfig(
        _config.copyWith(
          gmailEnabled: false,
          gmailInterval: AutoSyncInterval.off,
        ),
      );
      return;
    }
    await _updateConfig(
      _config.copyWith(
        enabled: true,
        gmailEnabled: true,
        gmailInterval: interval,
      ),
    );
  }

  /// Explicit Gmail disconnect hook: turns Gmail auto-sync off and cancels
  /// the scheduled Gmail background worker immediately.
  Future<void> onGmailDisconnected() async {
    await _ready;
    await _updateConfig(_config.copyWith(gmailEnabled: false));
    await _backgroundScheduler.cancelSource('gmail');
  }

  Future<void> _updateConfig(AutoSyncConfig next) async {
    final prevSms = _config.effectiveSmsInterval;
    final prevGmail = _config.effectiveGmailInterval;
    _config = next;
    await _store.saveConfig(next);
    final changed = prevSms != next.effectiveSmsInterval ||
        prevGmail != next.effectiveGmailInterval;
    await _applySchedule(replace: changed);
    await _refreshNextScheduleTimes();
    _notifyIfAlive();
  }

  /// Called on app start and resume. Pulls any changes written by a background
  /// worker, reconciles WorkManager without resetting active intervals, and
  /// catches up any overdue enabled source.
  Future<AutoSyncRunResult?> onAppForeground() async {
    await _ready;
    await _transactions.reloadIfRevisionChanged();
    await refreshFromDisk();
    await _applySchedule(replace: false);
    return maybeRunScheduledSync();
  }

  /// Invoked by native `AutoSyncWorker` when the foreground engine is active.
  Future<String> runWorkerSource(String source) async {
    await _ready;
    final runSms = source == 'sms';
    final runGmail = source == 'gmail';
    if (runSms && !_config.effectiveSmsInterval.isEnabled) return 'disabled';
    if (runGmail && !_config.effectiveGmailInterval.isEnabled) {
      return 'disabled';
    }
    final result = await _execute(
      manual: false,
      includeSmsOverride: runSms,
      includeGmailOverride: runGmail,
      requestSmsPermission: false,
    );
    return switch (result.status) {
      AutoSyncStatus.succeeded => 'succeeded',
      AutoSyncStatus.permissionDenied => 'permission_denied',
      AutoSyncStatus.consentRequired => 'consent_required',
      AutoSyncStatus.authExpired => 'auth_expired',
      AutoSyncStatus.ledgerUnavailable => 'ledger_unavailable',
      AutoSyncStatus.busy => 'busy',
      AutoSyncStatus.offline => 'offline',
      _ => 'failed',
    };
  }

  /// Runs enabled overdue sources (or [onlySource] when triggered by a timer).
  Future<AutoSyncRunResult?> maybeRunScheduledSync({String? onlySource}) async {
    await _ready;
    if (_runInFlight != null) return null;

    final now = _clock();
    final smsDue = (onlySource == null || onlySource == 'sms') &&
        _isSourceDue(
          interval: _config.effectiveSmsInterval,
          lastSuccess: _snapshot.lastSmsSuccessAt,
          now: now,
        );
    final gmailDue = (onlySource == null || onlySource == 'gmail') &&
        _isSourceDue(
          interval: _config.effectiveGmailInterval,
          lastSuccess: _snapshot.lastGmailSuccessAt,
          now: now,
        );
    if (!smsDue && !gmailDue) return null;

    return _execute(
      manual: false,
      includeSmsOverride: smsDue,
      includeGmailOverride: gmailDue,
      requestSmsPermission: false,
    );
  }

  static bool _isSourceDue({
    required AutoSyncInterval interval,
    required DateTime? lastSuccess,
    required DateTime now,
  }) {
    final duration = interval.duration;
    if (duration == null) return false;
    if (lastSuccess == null) return true;
    return now.difference(lastSuccess) >= duration;
  }

  /// Manual override: runs every enabled source (or specified subset) without
  /// waiting for the interval. Never overlaps an active sync.
  Future<AutoSyncRunResult> syncNow({
    bool? includeSms,
    bool? includeGmail,
    bool requestSmsPermission = true,
  }) async {
    await _ready;
    if (_runInFlight != null) {
      return const AutoSyncRunResult(
        status: AutoSyncStatus.busy,
        skippedBecauseBusy: true,
      );
    }
    return _execute(
      manual: true,
      includeSmsOverride: includeSms,
      includeGmailOverride: includeGmail,
      requestSmsPermission: requestSmsPermission,
    );
  }

  Future<AutoSyncRunResult> _execute({
    required bool manual,
    bool? includeSmsOverride,
    bool? includeGmailOverride,
    required bool requestSmsPermission,
  }) {
    if (_runInFlight != null) {
      return Future.value(
        const AutoSyncRunResult(
          status: AutoSyncStatus.busy,
          skippedBecauseBusy: true,
        ),
      );
    }

    final future = _performRun(
      manual: manual,
      runSms: includeSmsOverride ?? _config.smsEnabled,
      runGmail: includeGmailOverride ?? _config.gmailEnabled,
      requestSmsPermission: manual && requestSmsPermission,
    );
    _runInFlight = future;
    future.whenComplete(() {
      if (identical(_runInFlight, future)) _runInFlight = null;
      _notifyIfAlive();
    });
    return future;
  }

  Future<AutoSyncRunResult> _performRun({
    required bool manual,
    required bool runSms,
    required bool runGmail,
    required bool requestSmsPermission,
  }) async {
    if (!runSms && !runGmail) {
      return const AutoSyncRunResult(status: AutoSyncStatus.idle);
    }

    final now = _clock();
    _wasInterruptedOnLastLaunch = false;
    await _store.setInProgress(true);
    // Merge onto fresh disk state so foreground and headless WorkManager runs
    // never overwrite each other's timestamps or cumulative counters.
    final (startFresh, _) = await _store.loadSnapshot();
    _snapshot = startFresh.copyWith(
      status: AutoSyncStatus.running,
      lastAttemptAt: now,
      lastSmsAttemptAt: runSms ? now : null,
      lastGmailAttemptAt: runGmail ? now : null,
      smsStatus: runSms ? AutoSyncStatus.running : null,
      gmailStatus: runGmail ? AutoSyncStatus.running : null,
    );
    await _store.saveSnapshot(_snapshot);
    _notifyIfAlive();

    SmsSyncReport? smsReport;
    GmailSyncReport? gmailReport;
    String? smsError;
    String? gmailError;
    AutoSyncStatus smsStatus = _snapshot.smsStatus;
    AutoSyncStatus gmailStatus = _snapshot.gmailStatus;
    var smsOk = false;
    var gmailOk = false;

    try {
      await _transactions.ready;
      if (_transactions.hasLedgerInitError) {
        const msg = 'Encrypted ledger could not be opened. No import ran.';
        if (runSms) {
          smsError = msg;
          smsStatus = AutoSyncStatus.ledgerUnavailable;
        }
        if (runGmail) {
          gmailError = msg;
          gmailStatus = AutoSyncStatus.ledgerUnavailable;
        }
        final (unavailFresh, _) = await _store.loadSnapshot();
        _snapshot = unavailFresh.copyWith(
          status: AutoSyncStatus.ledgerUnavailable,
          smsStatus: runSms ? smsStatus : null,
          gmailStatus: runGmail ? gmailStatus : null,
          smsError: runSms ? msg : null,
          gmailError: runGmail ? msg : null,
        );
        await _store.saveSnapshot(_snapshot);
        return AutoSyncRunResult(
          status: AutoSyncStatus.ledgerUnavailable,
          smsError: smsError,
          gmailError: gmailError,
        );
      }

      if (runSms) {
        if (!_transactions.hasSmsScanStartDate) {
          smsStatus = AutoSyncStatus.failed;
          smsError = 'Choose an SMS start date before syncing SMS.';
        } else {
          smsReport = await _transactions.syncFromSmsDetailed(
            userInitiated: manual,
            requestPermission: requestSmsPermission,
          );
          switch (smsReport.outcome) {
            case SmsSyncOutcome.succeeded:
              smsOk = true;
              smsStatus = AutoSyncStatus.succeeded;
            case SmsSyncOutcome.permissionDenied:
              smsStatus = AutoSyncStatus.permissionDenied;
              smsError = 'SMS permission is revoked or denied. '
                  'Grant READ_SMS to scan bank messages.';
            case SmsSyncOutcome.ledgerUnavailable:
              smsStatus = AutoSyncStatus.ledgerUnavailable;
              smsError = 'Encrypted ledger is unavailable.';
            case SmsSyncOutcome.busy:
              smsStatus = AutoSyncStatus.busy;
              smsError = 'Another sync is currently running.';
            case SmsSyncOutcome.failed:
            case SmsSyncOutcome.idle:
              smsStatus = AutoSyncStatus.failed;
              smsError = 'SMS scan failed. Existing transactions were kept.';
          }
        }
      }

      if (runGmail) {
        final gmailSource = _gmailSourceFactory();
        final online = await _isOnlineCheck();
        if (!online) {
          gmailStatus = AutoSyncStatus.offline;
          gmailError = 'Offline — Gmail sync skipped until connected.';
        } else if (!await gmailSource.hasConsent()) {
          gmailStatus = AutoSyncStatus.consentRequired;
          gmailError = 'Gmail read-only consent is required. '
              'Connect Gmail in Email import settings.';
        } else {
          try {
            gmailReport = await _transactions.importFromGmail(
              source: gmailSource,
            );
            gmailOk = true;
            gmailStatus = AutoSyncStatus.succeeded;
          } on EmailImportBusyException {
            gmailStatus = AutoSyncStatus.busy;
            gmailError = 'Another sync is currently running.';
          } on EmailConsentRequiredException {
            gmailStatus = AutoSyncStatus.consentRequired;
            gmailError = 'Gmail read-only consent is required. '
                'Connect Gmail in Email import settings.';
          } on EmailAuthExpiredException catch (e) {
            gmailStatus = AutoSyncStatus.authExpired;
            gmailError = e.message;
          } on EmailAuthUnavailableException catch (e) {
            gmailStatus = AutoSyncStatus.authExpired;
            gmailError = e.message;
          } on LedgerUnavailableException {
            gmailStatus = AutoSyncStatus.ledgerUnavailable;
            gmailError = 'Encrypted ledger is unavailable.';
          } catch (_) {
            gmailStatus = AutoSyncStatus.failed;
            gmailError = 'Gmail sync failed. Existing transactions were kept.';
          }
        }
      }

      final attempted = (runSms ? 1 : 0) + (runGmail ? 1 : 0);
      final succeeded = (smsOk ? 1 : 0) + (gmailOk ? 1 : 0);

      final AutoSyncStatus overall;
      if (succeeded == attempted) {
        overall = AutoSyncStatus.succeeded;
      } else if (succeeded > 0) {
        overall = AutoSyncStatus.partialFailure;
      } else {
        overall = _singleFailureStatus(
          runSms ? smsStatus : null,
          runGmail ? gmailStatus : null,
        );
      }

      final newImported = (smsOk ? (smsReport?.imported ?? 0) : 0) +
          (gmailOk ? (gmailReport?.imported ?? 0) : 0);
      final newDuplicates = (smsOk ? (smsReport?.duplicates ?? 0) : 0) +
          (gmailOk ? (gmailReport?.duplicates ?? 0) : 0);
      final newAmbiguous = (smsOk ? (smsReport?.ambiguous ?? 0) : 0) +
          (gmailOk ? (gmailReport?.ambiguous ?? 0) : 0);

      final (doneFresh, _) = await _store.loadSnapshot();
      _snapshot = doneFresh.copyWith(
        status: overall,
        smsStatus: runSms ? smsStatus : null,
        gmailStatus: runGmail ? gmailStatus : null,
        lastSuccessAt: succeeded > 0 ? now : null,
        lastSmsSuccessAt: smsOk ? now : null,
        lastGmailSuccessAt: gmailOk ? now : null,
        smsError: runSms ? smsError : null,
        clearSmsError: runSms && smsOk,
        gmailError: runGmail ? gmailError : null,
        clearGmailError: runGmail && gmailOk,
        lastSmsImported: smsOk ? (smsReport?.imported ?? 0) : null,
        lastSmsDuplicates: smsOk ? (smsReport?.duplicates ?? 0) : null,
        lastSmsAmbiguous: smsOk ? (smsReport?.ambiguous ?? 0) : null,
        lastGmailImported: gmailOk ? (gmailReport?.imported ?? 0) : null,
        lastGmailFound: gmailOk ? (gmailReport?.found ?? 0) : null,
        lastGmailDuplicates: gmailOk ? (gmailReport?.duplicates ?? 0) : null,
        lastGmailAmbiguous: gmailOk ? (gmailReport?.ambiguous ?? 0) : null,
        totalImported: doneFresh.totalImported + newImported,
        totalDuplicates: doneFresh.totalDuplicates + newDuplicates,
        totalAmbiguous: doneFresh.totalAmbiguous + newAmbiguous,
      );
      await _store.saveSnapshot(_snapshot);
      await _refreshNextScheduleTimes();
      return AutoSyncRunResult(
        status: overall,
        smsReport: smsReport,
        gmailReport: gmailReport,
        smsError: smsError,
        gmailError: gmailError,
      );
    } catch (_) {
      final (errFresh, _) = await _store.loadSnapshot();
      _snapshot = errFresh.copyWith(
        status: AutoSyncStatus.failed,
        smsStatus: runSms ? AutoSyncStatus.failed : null,
        gmailStatus: runGmail ? AutoSyncStatus.failed : null,
        smsError: runSms ? 'Sync failed unexpectedly.' : null,
        gmailError: runGmail ? 'Sync failed unexpectedly.' : null,
      );
      await _store.saveSnapshot(_snapshot);
      return AutoSyncRunResult(
        status: AutoSyncStatus.failed,
        smsError: runSms ? 'Sync failed unexpectedly.' : null,
        gmailError: runGmail ? 'Sync failed unexpectedly.' : null,
      );
    } finally {
      await _store.setInProgress(false);
    }
  }

  AutoSyncStatus _singleFailureStatus(
    AutoSyncStatus? smsIssue,
    AutoSyncStatus? gmailIssue,
  ) {
    final issue = smsIssue ?? gmailIssue ?? AutoSyncStatus.failed;
    if (smsIssue != null && gmailIssue != null && smsIssue != gmailIssue) {
      return AutoSyncStatus.failed;
    }
    return issue;
  }

  /// Short human-readable summary for the Settings → Data sources row.
  String get summaryText {
    final parts = <String>[
      if (_config.effectiveSmsInterval.isEnabled)
        'SMS ${_config.effectiveSmsInterval.shortLabel}',
      if (_config.effectiveGmailInterval.isEnabled)
        'Gmail ${_config.effectiveGmailInterval.shortLabel}',
    ];
    if (parts.isEmpty) return 'Off · manual only';
    return parts.join(' · ');
  }

  @override
  void dispose() {
    _disposed = true;
    _smsScheduler.dispose();
    _gmailScheduler.dispose();
    super.dispose();
  }
}
