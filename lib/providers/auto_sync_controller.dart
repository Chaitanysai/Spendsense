import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../services/auto_sync_settings.dart';
import '../services/email/gmail_email_source.dart';
import 'transaction_provider.dart';

/// Abstraction for the foreground/resume periodic scheduler.
///
/// The default implementation uses a Dart [Timer.periodic] while the app is
/// open in memory, plus foreground catch-up in [AutoSyncController]. It does
/// NOT spawn a competing headless Android Dart isolate against the single-
/// writer encrypted ledger. Tests replace this seam to drive ticks directly.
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

/// Coordinates configurable automatic financial-message sync for SMS and Gmail.
///
/// Guarantees:
///  * Persists Off / 15m / 30m / 45m / 1h / 2h / 12h / 24h interval and
///    independent SMS and Gmail enable switches across restarts.
///  * Defaults to [AutoSyncInterval.h1] (1 hour) when enabled.
///  * Uses a single run lock so overlapping manual and scheduled runs cannot
///    collide.
///  * Never advances last-successful-sync timestamps on failed, offline,
///    revoked-permission, expired-auth, consent-required, busy, or interrupted
///    runs.
///  * Detects runs interrupted by process termination on the next startup.
///  * Reuses [TransactionProvider]'s incremental SMS and Gmail pipelines so
///    user edits are preserved, duplicate imports are blocked, and privacy /
///    encrypted-ledger boundaries stay intact.
class AutoSyncController with ChangeNotifier {
  AutoSyncController({
    required TransactionProvider transactions,
    AutoSyncStore? store,
    AutoSyncScheduler? scheduler,
    GmailEmailSource Function()? gmailSourceFactory,
    Future<bool> Function()? isOnlineCheck,
    DateTime Function()? clock,
  })  : _transactions = transactions,
        _store = store ?? AutoSyncStore(),
        _scheduler = scheduler ?? ForegroundTimerSyncScheduler(),
        _gmailSourceFactory = gmailSourceFactory ?? GmailEmailSource.new,
        _isOnlineCheck = isOnlineCheck ?? _defaultIsOnlineCheck,
        _clock = clock ?? DateTime.now {
    _ready = _init();
  }

  final TransactionProvider _transactions;
  final AutoSyncStore _store;
  final AutoSyncScheduler _scheduler;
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
      // Fail closed as offline when connectivity itself cannot be determined.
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
    _initialized = true;
    _applySchedule();
    _notifyIfAlive();
  }

  void _applySchedule() {
    final duration = _config.effectiveInterval.duration;
    if (duration == null) {
      _scheduler.cancel();
      return;
    }
    _scheduler.schedule(duration, () async {
      await maybeRunScheduledSync();
    });
  }

  /// Enables or disables automatic sync. Switching from Off to On preserves
  /// the chosen interval, or defaults to 1 hour if unset/Off.
  Future<void> setEnabled(bool enabled) async {
    await _ready;
    final nextInterval =
        _config.interval.isEnabled ? _config.interval : AutoSyncInterval.h1;
    await _updateConfig(
      _config.copyWith(enabled: enabled, interval: nextInterval),
    );
  }

  /// Selects an interval, including [AutoSyncInterval.off] (manual-only).
  Future<void> setInterval(AutoSyncInterval interval) async {
    await _ready;
    if (interval == AutoSyncInterval.off) {
      await _updateConfig(_config.copyWith(enabled: false));
      return;
    }
    await _updateConfig(
      _config.copyWith(enabled: true, interval: interval),
    );
  }

  /// Independent toggle for SMS automatic sync. Call only after presenting the
  /// required `READ_SMS` permission explanation when [enabled] is true.
  Future<void> setSmsEnabled(bool enabled) async {
    await _ready;
    await _updateConfig(_config.copyWith(smsEnabled: enabled));
  }

  /// Independent toggle for Gmail automatic sync. Call only after presenting
  /// the required Gmail read-only consent explanation when [enabled] is true.
  Future<void> setGmailEnabled(bool enabled) async {
    await _ready;
    await _updateConfig(_config.copyWith(gmailEnabled: enabled));
  }

  Future<void> _updateConfig(AutoSyncConfig next) async {
    _config = next;
    await _store.saveConfig(next);
    _applySchedule();
    _notifyIfAlive();
  }

  /// Called on app start and resume. Respects Off/manual-only mode and only
  /// triggers an automatic catch-up run once the configured interval has
  /// elapsed since the last successful sync (or when no successful sync has
  /// ever completed).
  Future<AutoSyncRunResult?> onAppForeground() async {
    await _ready;
    _applySchedule();
    return maybeRunScheduledSync();
  }

  /// Runs a scheduled sync only if enabled, at least one source is enabled,
  /// no run is active, and the configured interval has elapsed.
  Future<AutoSyncRunResult?> maybeRunScheduledSync() async {
    await _ready;
    final duration = _config.effectiveInterval.duration;
    if (duration == null) return null;
    if (_runInFlight != null) return null;

    final lastSuccess = _snapshot.lastSuccessAt;
    if (lastSuccess != null) {
      final elapsed = _clock().difference(lastSuccess);
      if (elapsed < duration) return null;
    }

    return _execute(manual: false);
  }

  /// Manual override: runs every enabled source (or specified subset) without
  /// waiting for the interval. Never overlaps an in-flight sync.
  Future<AutoSyncRunResult> syncNow({
    bool? includeSms,
    bool? includeGmail,
    bool requestSmsPermission = true,
  }) async {
    await _ready;
    final current = _runInFlight;
    if (current != null) {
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
    bool requestSmsPermission = false,
  }) {
    final current = _runInFlight;
    if (current != null) {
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

    _wasInterruptedOnLastLaunch = false;
    await _store.setInProgress(true);
    _snapshot = _snapshot.copyWith(status: AutoSyncStatus.running);
    _notifyIfAlive();

    SmsSyncReport? smsReport;
    GmailSyncReport? gmailReport;
    String? smsError;
    String? gmailError;
    AutoSyncStatus? smsIssue;
    AutoSyncStatus? gmailIssue;
    var smsOk = false;
    var gmailOk = false;

    final now = _clock();

    try {
      await _transactions.ready;
      if (_transactions.hasLedgerInitError) {
        final msg = 'Encrypted ledger could not be opened. No import ran.';
        smsError = runSms ? msg : null;
        gmailError = runGmail ? msg : null;
        _snapshot = _snapshot.copyWith(
          status: AutoSyncStatus.ledgerUnavailable,
          smsError: runSms ? msg : _snapshot.smsError,
          clearSmsError: !runSms && _snapshot.smsError == null,
          gmailError: runGmail ? msg : _snapshot.gmailError,
          clearGmailError: !runGmail && _snapshot.gmailError == null,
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
          smsIssue = AutoSyncStatus.failed;
          smsError = 'Choose an SMS start date before syncing SMS.';
        } else {
          smsReport = await _transactions.syncFromSmsDetailed(
            userInitiated: manual,
            requestPermission: requestSmsPermission,
          );
          switch (smsReport.outcome) {
            case SmsSyncOutcome.succeeded:
              smsOk = true;
            case SmsSyncOutcome.permissionDenied:
              smsIssue = AutoSyncStatus.permissionDenied;
              smsError = 'SMS permission is revoked or denied. '
                  'Grant READ_SMS to scan bank messages.';
            case SmsSyncOutcome.ledgerUnavailable:
              smsIssue = AutoSyncStatus.ledgerUnavailable;
              smsError = 'Encrypted ledger is unavailable.';
            case SmsSyncOutcome.busy:
              smsIssue = AutoSyncStatus.busy;
              smsError = 'Another sync is currently running.';
            case SmsSyncOutcome.failed:
            case SmsSyncOutcome.idle:
              smsIssue = AutoSyncStatus.failed;
              smsError = 'SMS scan failed. Existing transactions were kept.';
          }
        }
      }

      if (runGmail) {
        final gmailSource = _gmailSourceFactory();
        final online = await _isOnlineCheck();
        if (!online) {
          gmailIssue = AutoSyncStatus.offline;
          gmailError = 'Offline — Gmail sync skipped until connected.';
        } else if (!await gmailSource.hasConsent()) {
          gmailIssue = AutoSyncStatus.consentRequired;
          gmailError = 'Gmail read-only consent is required. '
              'Connect Gmail in Email import settings.';
        } else {
          try {
            gmailReport = await _transactions.importFromGmail(
              source: gmailSource,
            );
            gmailOk = true;
          } on EmailImportBusyException {
            gmailIssue = AutoSyncStatus.busy;
            gmailError = 'Another sync is currently running.';
          } on EmailConsentRequiredException {
            gmailIssue = AutoSyncStatus.consentRequired;
            gmailError = 'Gmail read-only consent is required. '
                'Connect Gmail in Email import settings.';
          } on EmailAuthExpiredException catch (e) {
            gmailIssue = AutoSyncStatus.authExpired;
            gmailError = e.message;
          } on EmailAuthUnavailableException catch (e) {
            gmailIssue = AutoSyncStatus.authExpired;
            gmailError = e.message;
          } on LedgerUnavailableException {
            gmailIssue = AutoSyncStatus.ledgerUnavailable;
            gmailError = 'Encrypted ledger is unavailable.';
          } catch (_) {
            gmailIssue = AutoSyncStatus.failed;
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
        overall = _singleFailureStatus(smsIssue, gmailIssue);
      }

      _snapshot = _snapshot.copyWith(
        status: overall,
        // Never advance last-successful-sync when every enabled source failed.
        lastSuccessAt: succeeded > 0 ? now : null,
        lastSmsSuccessAt: smsOk ? now : null,
        lastGmailSuccessAt: gmailOk ? now : null,
        smsError: runSms ? smsError : null,
        clearSmsError: runSms && smsOk,
        gmailError: runGmail ? gmailError : null,
        clearGmailError: runGmail && gmailOk,
        lastSmsImported: smsOk ? (smsReport?.imported ?? 0) : null,
        lastGmailImported: gmailOk ? (gmailReport?.imported ?? 0) : null,
        lastGmailFound: gmailOk ? (gmailReport?.found ?? 0) : null,
      );
      await _store.saveSnapshot(_snapshot);
      return AutoSyncRunResult(
        status: overall,
        smsReport: smsReport,
        gmailReport: gmailReport,
        smsError: smsError,
        gmailError: gmailError,
      );
    } catch (_) {
      _snapshot = _snapshot.copyWith(
        status: AutoSyncStatus.failed,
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
    if (!_config.enabled || !_config.interval.isEnabled) {
      return 'Off · manual only';
    }
    final sources = <String>[
      if (_config.smsEnabled) 'SMS',
      if (_config.gmailEnabled) 'Gmail',
    ];
    if (sources.isEmpty) {
      return 'On · choose SMS or Gmail';
    }
    return 'Every ${_config.interval.label} · ${sources.join(' & ')}';
  }

  @override
  void dispose() {
    _disposed = true;
    _scheduler.dispose();
    super.dispose();
  }
}
