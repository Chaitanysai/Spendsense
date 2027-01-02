import 'package:spendsense/utils/startup_trace.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/transaction_model.dart';
import '../utils/bank_recognizer.dart';
import '../utils/period_math.dart';
import '../utils/money_parser.dart';
import '../services/sms_service.dart';
import '../services/bill_classifier.dart';
import '../services/smart_parser.dart';
import '../services/gemini_service.dart';
import '../services/transaction_cache_service.dart';
import '../services/auto_sync_settings.dart';
import '../services/cross_source_reconciler.dart';
import '../services/ledger_lock.dart';
import '../services/ledger_encryption_service.dart';
import '../services/ledger_tombstone_store.dart';
import '../services/budget_monitor_service.dart';
import '../services/email/gmail_email_source.dart';

/// Thrown when the encrypted ledger could not be opened, so a save cannot be
/// performed at all. Callers must treat this as a failed save, never success.
class LedgerUnavailableException implements Exception {
  const LedgerUnavailableException();

  @override
  String toString() => 'LedgerUnavailableException';
}

class TransactionProvider with ChangeNotifier {
  static const _smsScanStartKey = 'sms_scan_start_date';

  /// How long an automatic sync stays "fresh".
  ///
  /// Automatic triggers (app launch, resume from background) are skipped while
  /// the last successful sync is younger than this. Manual sync ignores it.
  /// Without a cooldown, every resume — a notification glance, a permission
  /// dialog, a share sheet — would start a full inbox scan.
  static const Duration autoSyncCooldown = Duration(minutes: 5);

  List<TransactionModel> _transactions = [];
  bool _isSyncing = false;
  bool _isLoadingCache = true;
  Object? _ledgerInitError;
  DateTime? _lastSynced;
  DateTime? _smsScanStartDate;
  int _monthlyBudgetMinor = 2000000;
  int _newThisSync = 0;

  /// Why the most recent sync attempt did not complete, or null when the last
  /// attempt succeeded (or none has run).
  ///
  /// A failed sync used to be indistinguishable from a no-op: the scan caught
  /// its error and only wrote to the device log, and a denied SMS permission
  /// returned early in silence. Both now surface here so the UI can say what
  /// happened and offer a retry.
  SyncFailure? _syncFailure;
  bool _isAutoSyncing = false;

  final TransactionCacheService _cache = TransactionCacheService();
  final LedgerTombstoneStore _tombstones = LedgerTombstoneStore();
  final BudgetMonitorService _budgetMonitor = BudgetMonitorService();
  late final Future<void> _initialization;
  bool _disposed = false;
  Future<void>? _smsSyncInFlight;
  Future<bool>? _resyncInFlight;
  Future<void>? _gmailSyncInFlight;
  SmsSyncReport _lastSmsSyncReport = const SmsSyncReport(
    outcome: SmsSyncOutcome.idle,
  );

  /// True if any ledger import operation (SMS scan, full rebuild, or Gmail
  /// import) is currently active. Used to guarantee zero overlapping syncs.
  bool get _hasAnySyncInFlight =>
      _smsSyncInFlight != null ||
      _resyncInFlight != null ||
      _gmailSyncInFlight != null ||
      _isSyncing;

  SmsSyncReport get lastSmsSyncReport => _lastSmsSyncReport;

  void _notifyIfAlive() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  List<TransactionModel> get transactions => _transactions;

  /// Replaces the in-memory list without touching the database or SMS pipeline,
  /// so aggregation behaviour can be tested without platform plugins.
  @visibleForTesting
  void debugSeed(List<TransactionModel> seed) {
    _transactions = List.of(seed);
    _notifyIfAlive();
  }

  bool get isSyncing => _isSyncing;
  bool get isLoadingCache => _isLoadingCache;

  /// The error that aborted ledger initialization or load, if any.
  ///
  /// Non-null means the encrypted ledger failed closed: records are intact on
  /// disk but could not be read. A null value together with an empty
  /// [transactions] list means the ledger is genuinely empty — the two states
  /// must never be presented the same way.
  Object? get ledgerInitError => _ledgerInitError;
  bool get hasLedgerInitError => _ledgerInitError != null;

  /// A stable, non-sensitive code for [ledgerInitError].
  ///
  /// The runtime type cannot tell an unavailable key from an index mismatch or
  /// a failed journal recovery, and the error card needs to say which — the
  /// user's next step differs. Never includes record contents.
  String? get ledgerInitErrorCode {
    final error = _ledgerInitError;
    if (error == null) return null;
    if (error is LedgerMigrationException) return error.code;
    if (error is LedgerImportException) return error.code;
    if (error is LedgerKeyUnavailableException) {
      return 'ledger_key_unavailable';
    }
    return error.runtimeType.toString();
  }

  DateTime? get lastSynced => _lastSynced;
  DateTime? get smsScanStartDate => _smsScanStartDate;
  bool get hasSmsScanStartDate => _smsScanStartDate != null;

  /// Why the last sync attempt failed, or null when it succeeded.
  SyncFailure? get syncFailure => _syncFailure;

  /// True when the last sync attempt did not complete and the user has not
  /// dismissed it. Drives the actionable status strip.
  bool get hasSyncFailure => _syncFailure != null;

  /// True while an automatic (launch or resume) sync is running, as opposed to
  /// a user-initiated one.
  bool get isAutoSyncing => _isAutoSyncing;

  /// Whether an automatic sync would be a no-op right now.
  ///
  /// Exposed so the UI and tests can reason about the cooldown without
  /// duplicating the rule.
  bool get isAutoSyncFresh {
    final last = _lastSynced;
    if (last == null) return false;
    return DateTime.now().difference(last) < autoSyncCooldown;
  }

  /// Clears the visible failure once the user has acknowledged it.
  void dismissSyncFailure() {
    if (_syncFailure == null) return;
    _syncFailure = null;
    _notifyIfAlive();
  }

  int get monthlyBudgetMinor => _monthlyBudgetMinor;

  /// Compatibility getter. The returned number is integer paise.
  @Deprecated('Use monthlyBudgetMinor.')
  int get monthlyBudget => _monthlyBudgetMinor;
  int get newThisSync => _newThisSync;

  /// [resyncFetcher] is a test seam: it replaces the SMS inbox source so the
  /// sync pipeline can be driven without the platform channel or the SMS
  /// permission. Null in production, where the real inbox is read.
  ///
  /// [smsService] is the second half of that seam: the permission check runs
  /// before any inbox read, so a test that only fakes the fetcher would still
  /// hit the real permission channel. Injecting the service lets a test decide
  /// whether permission is granted without a platform round trip.
  TransactionProvider({
    @visibleForTesting Future<List<SmsMessageModel>> Function()? resyncFetcher,
    @visibleForTesting SmsService? smsService,
    LedgerLock? ledgerLock,
  })  : _resyncFetcher = resyncFetcher,
        _smsServiceOverride = smsService,
        _ledgerLock = ledgerLock ?? PlatformLedgerLock() {
    _initialization = StartupTrace.measure('transactions', _init);
  }

  final Future<List<SmsMessageModel>> Function()? _resyncFetcher;
  final SmsService? _smsServiceOverride;
  final LedgerLock _ledgerLock;
  int _ledgerRevision = 0;

  /// Completes when the initial cache/budget load has finished.
  ///
  /// The release launch gate awaits this before showing Home, so the first
  /// frame is the saved ledger rather than an empty ₹0 shell.
  Future<void> get ready => _initialization;

  /// Test seam: injects failures into the ledger's persisted writes. Debug
  /// builds only — `assert` is compiled out of release, and the hook itself is
  /// unused there.
  void debugSetCacheWriteHook(WriteHook? hook) {
    assert(() {
      _cache.writeHook = hook;
      return true;
    }());
  }

  /// Serialises database writes across BOTH in-isolate async callers and
  /// separate Flutter engines / OS processes (foreground UI + headless
  /// Android WorkManager worker). Checks the persisted ledger revision inside
  /// the lock and reloads fresh disk state whenever another engine committed,
  /// preventing stale-cache overwrites of concurrent manual edits or imports.
  Future<T> _locked<T>(Future<T> Function() action) {
    return _ledgerLock.run(() async {
      if (_cacheReady) {
        final diskRev = Platform.isAndroid
            ? await AutoSyncStore.readLedgerRevision()
            : _cache.ledgerRevision;
        if (diskRev != _ledgerRevision) {
          await _cache.reloadFromDisk();
          await _loadFromCache();
          _ledgerRevision = diskRev;
        }
      }
      final result = await action();
      if (_cacheReady) {
        _ledgerRevision = _cache.ledgerRevision;
      }
      return result;
    });
  }

  bool _cacheReady = false;

  /// Refreshes the in-memory ledger when a background worker has bumped the
  /// cross-engine revision counter. Safe to call on app resume.
  Future<bool> reloadIfRevisionChanged() async {
    await _initialization;
    if (_ledgerInitError != null) return false;
    var reloaded = false;
    await _ledgerLock.run(() async {
      final diskRev = Platform.isAndroid
          ? await AutoSyncStore.readLedgerRevision()
          : _cache.ledgerRevision;
      if (diskRev != _ledgerRevision) {
        await _cache.reloadFromDisk();
        await _loadFromCache();
        _ledgerRevision = diskRev;
        reloaded = true;
      }
    });
    if (reloaded) _notifyIfAlive();
    return reloaded;
  }

  /// Stamps a transaction with sync metadata: a fresh syncId when it has
  /// none, and a modification timestamp kept strictly monotonic per record
  /// (moved one millisecond past the previous stamp if the clock has not
  /// advanced) so the sync layer can order every change.
  TransactionModel _stampSyncMeta(TransactionModel tx) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final stamped = tx.copyWith(
      updatedAtMs: now > tx.updatedAtMs ? now : tx.updatedAtMs + 1,
    );
    if (stamped.syncId.isNotEmpty) return stamped;
    return stamped.copyWith(syncId: TransactionModel.newSyncId());
  }

  /// Re-reads the ledger from the cache and replaces the in-memory list, so an
  /// external write (e.g. from the sync layer) becomes visible. Serialised
  /// with the same write lock as every local write, so a pull can never
  /// interleave with a local write.
  Future<void> reloadFromStore() async {
    await _initialization;
    await _locked(() => _loadFromCache());
    _notifyIfAlive();
  }

  /// Records deletion tombstones for snapshots about to be removed, so a
  /// later pull cannot resurrect them. Fail-soft: deletion always proceeds.
  Future<void> _recordTombstones(List<TransactionModel> removed) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _tombstones.addAll([
      for (final tx in removed)
        LedgerTombstone(
          syncId: tx.syncId,
          id: tx.id,
          deletedAtMs: now,
        )
    ]);
  }

  Future<void> _init() async {
    try {
      await StartupTrace.measure('ledgerInit', _cache.init);
      _cacheReady = true;
      _ledgerRevision = _cache.ledgerRevision;
      await Future.wait([
        StartupTrace.measure('budget', _loadBudget),
        StartupTrace.measure('ledgerLoad', _loadFromCache)
      ]);
      _lastSynced = _cache.lastSyncTime;
      _ledgerInitError = null;
    } catch (error) {
      // The ledger failed closed: nothing was wiped or replaced, it just could
      // not be read. Surface the failure instead of letting it masquerade as a
      // successful empty load.
      _ledgerInitError = error;
      debugPrint(
          '🔒 Ledger init failed (${error.runtimeType}) — data preserved');
    }
    _isLoadingCache = false;
    _notifyIfAlive();
  }

  /// Retries ledger initialization after a failure, e.g. once the underlying
  /// store has been repaired. Does nothing when there is no error to retry.
  Future<void> retryLedgerInit() async {
    if (_ledgerInitError == null) return;
    _ledgerInitError = null;
    _isLoadingCache = true;
    _notifyIfAlive();
    await _init();
  }

  Future<void> _loadFromCache() async {
    final cached = await _cache.loadAll();
    // Assign unconditionally: an empty store is a real state (the user may
    // have cleared or resynced), and keeping the previous in-memory list would
    // resurrect transactions that no longer exist on disk.
    _transactions = cached;
    if (cached.isNotEmpty) {
      debugPrint('📦 Loaded ${cached.length} transactions from local DB');
    }
  }

  Future<void> _loadBudget() async {
    final prefs = await SharedPreferences.getInstance();
    final versioned = prefs.getString('monthly_budget_v2');
    if (versioned != null) {
      // A damaged budget must not hide a healthy ledger behind an init error:
      // the default is the safe fallback and the next save rewrites the key.
      try {
        final data = jsonDecode(versioned);
        if (data is Map &&
            data['schemaVersion'] == 2 &&
            data['currency'] == 'INR' &&
            data['amountMinor'] is int) {
          _monthlyBudgetMinor = data['amountMinor'] as int;
        } else {
          debugPrint('⚠️ Saved budget ignored — unsupported format');
        }
      } catch (_) {
        debugPrint('⚠️ Saved budget ignored — unreadable');
      }
    } else {
      final legacy = prefs.getDouble('monthly_budget');
      if (legacy != null) {
        _monthlyBudgetMinor = parseRupeesToPaise(legacy.toString());
        await prefs.setString(
          'monthly_budget_v2',
          jsonEncode({
            'schemaVersion': 2,
            'currency': 'INR',
            'amountMinor': _monthlyBudgetMinor,
          }),
        );
      }
    }
    final startRaw = prefs.getString(_smsScanStartKey);
    _smsScanStartDate = startRaw == null ? null : DateTime.tryParse(startRaw);
    _salaryDay = prefs.getInt('salary_day') ?? 1;
  }

  Future<void> setMonthlyBudgetMinor(int amountMinor) async {
    if (amountMinor < 0) {
      throw ArgumentError.value(amountMinor, 'amountMinor');
    }
    _monthlyBudgetMinor = amountMinor;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'monthly_budget_v2',
      jsonEncode({
        'schemaVersion': 2,
        'currency': 'INR',
        'amountMinor': amountMinor,
      }),
    );
    _notifyIfAlive();
  }

  /// Legacy rupee setter kept for old callers during the migration window.
  Future<void> setMonthlyBudget(double amount) async {
    await setMonthlyBudgetMinor(parseRupeesToPaise(amount.toString()));
  }

  Future<void> setSmsScanStartDate(
    DateTime date, {
    bool resync = true,
  }) async {
    final normalized = DateTime(date.year, date.month, date.day);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_smsScanStartKey, normalized.toIso8601String());
    await AutoSyncStore().resetSmsCursor();
    _smsScanStartDate = normalized;
    _notifyIfAlive();

    if (resync) {
      await forceFullResync();
    }
  }

  /// Expenses inside [period] (or, when null, the current CALENDAR month —
  /// a deliberately different period from the salary cycle; callers that mean
  /// the salary cycle must pass [PeriodProvider.currentPeriod]).
  ///
  /// Boundaries are calendar days: the start day and the end day are both
  /// included, decided in local time, with no `Duration` arithmetic so a DST
  /// change cannot shift a day.
  Iterable<TransactionModel> expensesInPeriod(DateTimeRange? period) {
    if (period == null) {
      final now = DateTime.now();
      return _transactions.where((t) =>
          t.type == TransactionType.expense &&
          !t.isExcluded &&
          _isLocalMonth(t.date, now));
    }

    final startDay = PeriodMath.dateOnly(period.start);
    final endDayExclusive = PeriodMath.addDays(period.end, 1);

    return _transactions.where((t) =>
        t.type == TransactionType.expense &&
        !t.isExcluded &&
        !_localDate(t.date).isBefore(startDay) &&
        _localDate(t.date).isBefore(endDayExclusive));
  }

  DateTime _localDate(DateTime date) => date.toLocal();

  bool _isLocalMonth(DateTime value, DateTime day) {
    final local = _localDate(value);
    return local.year == day.year && local.month == day.month;
  }

  int totalExpensesForPeriod(DateTimeRange? period) =>
      expensesInPeriod(period).fold<int>(0, (sum, t) => sum + t.amountMinor);

  int get totalExpenses => totalExpensesForPeriod(null);

  String topCategoryForPeriod(DateTimeRange? period) {
    if (_transactions.isEmpty) return "None";
    final Map<String, int> totals = {};
    for (final t in expensesInPeriod(period)) {
      totals[t.category] = (totals[t.category] ?? 0) + t.amountMinor;
    }
    if (totals.isEmpty) return "None";
    return totals.entries.reduce((a, b) => a.value > b.value ? a : b).key;
  }

  String get topCategory => topCategoryForPeriod(null);

  List<String> get availableCategories {
    final cats = _transactions.map((t) => t.category).toSet().toList();
    cats.sort();
    return cats;
  }

  Iterable<TransactionModel> get trackedTransactions =>
      _transactions.where((t) => !t.isExcluded);

  Iterable<TransactionModel> get trackedExpenses =>
      trackedTransactions.where((t) => t.type == TransactionType.expense);

  int get totalTrackedExpenses =>
      trackedExpenses.fold<int>(0, (sum, t) => sum + t.amountMinor);

  int get totalTrackedIncome => trackedTransactions
      .where((t) => t.type == TransactionType.income)
      .fold<int>(0, (sum, t) => sum + t.amountMinor);

  /// Net balance across all non-excluded transactions. Amounts are stored as
  /// positive magnitudes; transaction type supplies the direction.
  int get availableBalance => totalTrackedIncome - totalTrackedExpenses;

  String get topTrackedCategory {
    final totals = <String, int>{};
    for (final t in trackedExpenses) {
      totals[t.category] = (totals[t.category] ?? 0) + t.amountMinor;
    }
    if (totals.isEmpty) return 'None';
    return totals.entries.reduce((a, b) => a.value > b.value ? a : b).key;
  }

  /// Roll-up of tracked transactions by a payment attribute — method, bank or
  /// account. Kept here so the grouping rule (excluded transactions never
  /// count, a blank attribute means "Other") has a single owner.
  ///
  /// This is the *all-time, income-inclusive* roll-up. Screens that label an
  /// amount as spending for a period must use [spendingStatsForPeriod] so the
  /// figure reconciles with [spendingTotalForPeriod].
  Map<String, InstrumentStat> statsBy(
      String? Function(TransactionModel transaction) keyOf) {
    final stats = <String, InstrumentStat>{};
    for (final t in trackedTransactions) {
      final key = _instrumentKey(keyOf(t));
      final stat = stats.putIfAbsent(key, InstrumentStat.new);
      stat.count++;
      if (t.type == TransactionType.income) {
        stat.received += t.amountMinor;
      } else {
        stat.spent += t.amountMinor;
      }
    }
    return stats;
  }

  /// Canonical spending total for [period]: non-excluded expense magnitudes
  /// only. Income, excluded rows and rows outside the window never count.
  ///
  /// Every "spent" figure that claims to describe [period] must come from this
  /// method (Home's cycle card, Payment Instruments, category bars) so the
  /// numbers reconcile by construction instead of by coincidence.
  int spendingTotalForPeriod(DateTimeRange? period) =>
      totalExpensesForPeriod(period);

  /// Spending grouped by instrument inside [period], using the *same* rows and
  /// the *same* filter as [spendingTotalForPeriod]. Summing every `spent` in
  /// the returned map therefore equals that total exactly.
  ///
  /// Income rows are ignored entirely: a refund credited to a card is not
  /// spending, and counting it would break the reconciliation invariant.
  Map<String, InstrumentStat> spendingStatsForPeriod(
    DateTimeRange? period,
    String? Function(TransactionModel transaction) keyOf,
  ) {
    final stats = <String, InstrumentStat>{};
    for (final t in expensesInPeriod(period)) {
      final key = _instrumentKey(keyOf(t));
      final stat = stats.putIfAbsent(key, InstrumentStat.new);
      stat.count++;
      stat.spent += t.amountMinor;
    }
    return stats;
  }

  /// One place decides how an instrument key is normalised: null, blank and
  /// the stored unknown label all collapse into "Other".
  String _instrumentKey(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null ||
        trimmed.isEmpty ||
        trimmed.toLowerCase() ==
            TransactionModel.unknownBankLabel.toLowerCase()) {
      return 'Other';
    }
    return trimmed;
  }

  /// Scans SMS. [userInitiated] is true only for an explicit user action
  /// (pull to refresh, a Sync button); it lets a permanently denied permission
  /// open Android settings. Automatic syncs never do.
  Future<void> syncFromSms({bool userInitiated = false}) {
    final current = _smsSyncInFlight;
    if (current != null) return current;
    // Never overlap an SMS scan with an in-flight Gmail import or full resync.
    if (_resyncInFlight != null || _gmailSyncInFlight != null || _isSyncing) {
      _lastSmsSyncReport = const SmsSyncReport(outcome: SmsSyncOutcome.busy);
      return _resyncInFlight ?? _gmailSyncInFlight ?? Future<void>.value();
    }

    final operation = _syncFromSms(
      userInitiated: userInitiated,
      requestPermission: true,
    ).then<void>((_) {});
    _smsSyncInFlight = operation;
    operation.then<void>(
      (_) {
        if (identical(_smsSyncInFlight, operation)) _smsSyncInFlight = null;
      },
      onError: (Object error, StackTrace stack) {
        if (identical(_smsSyncInFlight, operation)) _smsSyncInFlight = null;
      },
    );
    return operation;
  }

  /// Runs an incremental SMS sync and returns a structured outcome so callers
  /// (such as [AutoSyncController]) never confuse busy, denied, unavailable,
  /// or failed runs with an empty successful scan.
  Future<SmsSyncReport> syncFromSmsDetailed({
    bool userInitiated = false,
    bool requestPermission = false,
  }) async {
    if (_hasAnySyncInFlight) {
      return const SmsSyncReport(outcome: SmsSyncOutcome.busy);
    }
    late SmsSyncReport report;
    final operation = _syncFromSms(
      userInitiated: userInitiated,
      requestPermission: requestPermission,
    ).then((value) {
      report = value;
    });
    _smsSyncInFlight = operation;
    try {
      await operation;
      return report;
    } finally {
      if (identical(_smsSyncInFlight, operation)) _smsSyncInFlight = null;
    }
  }

  /// The automatic trigger: app launch and resume from background.
  ///
  /// This is the entry point the shell calls, and it is deliberately separate
  /// from [syncFromSms] so the automatic path can never open Android settings
  /// or bypass the cooldown. It returns without doing anything when:
  ///
  /// * the ledger failed to load (there is nothing safe to scan into);
  /// * no SMS scan start date has been chosen yet — a first-run user gets the
  ///   date prompt instead, and scanning with no window would import nothing
  ///   meaningful;
  /// * a sync is already in flight (launch and resume can fire back to back);
  /// * the last successful sync is younger than [autoSyncCooldown] AND the
  ///   ledger already has rows to show.
  ///
  /// The cooldown never suppresses the scan for an empty ledger: a restart that
  /// comes up with nothing on screen must try to fill itself, rather than
  /// waiting for the user to press Sync.
  ///
  /// It always uses the incremental [syncFromSms], never the full rebuild in
  /// [resyncFromSms].
  ///
  /// Returns true when a scan was actually started.
  Future<bool> ensureAutoSync() async {
    await _initialization;
    if (_ledgerInitError != null) return false;
    if (!hasSmsScanStartDate) return false;
    if (_smsSyncInFlight != null) return false;
    if (isAutoSyncFresh && _transactions.isNotEmpty) return false;

    _isAutoSyncing = true;
    _notifyIfAlive();
    try {
      await syncFromSms();
      return true;
    } finally {
      _isAutoSyncing = false;
      _notifyIfAlive();
    }
  }

  Future<SmsSyncReport> _syncFromSms({
    bool userInitiated = false,
    bool requestPermission = true,
  }) async {
    await _initialization;
    if (_ledgerInitError != null) {
      final report =
          const SmsSyncReport(outcome: SmsSyncOutcome.ledgerUnavailable);
      _lastSmsSyncReport = report;
      return report;
    }
    _isSyncing = true;
    _newThisSync = 0;
    _notifyIfAlive();

    var scanned = 0;
    var imported = 0;
    var skipped = 0;
    var duplicates = 0;
    var ambiguous = 0;
    SmsSyncReport report = const SmsSyncReport(outcome: SmsSyncOutcome.failed);

    try {
      final smsService = _smsServiceOverride ?? SmsService();
      final smartParser = SmartParser();
      final aiParser = GeminiService();
      final autoStore = AutoSyncStore();

      // Automatic/background syncs check current grant status without showing
      // an OS permission dialog or opening settings.
      final hasPermission = requestPermission
          ? await smsService.requestPermissions(
              openSettingsIfBlocked: userInitiated,
            )
          : await smsService.hasPermission();
      if (!hasPermission) {
        // A denied or revoked permission is a real, actionable state: nothing
        // was scanned and the user can fix it. It used to return in silence.
        _syncFailure = SyncFailure.permissionDenied;
        report = const SmsSyncReport(outcome: SmsSyncOutcome.permissionDenied);
        _lastSmsSyncReport = report;
        return report;
      }

      // Ensure we see any background-committed ids before deduping.
      await reloadIfRevisionChanged();
      final smsCursor = await autoStore.loadSmsCursor();

      final fetcher = _resyncFetcher;
      final batch = fetcher != null
          ? SmsFetchBatch(messages: await fetcher(), truncated: false)
          : await smsService.fetchTransactionSmsBatch(
              fromDate: _smsScanStartDate,
              since: smsCursor,
            );
      final messages = batch.messages;
      scanned = messages.length;

      final newMessages = messages
          .where((msg) => msg.id.isNotEmpty && !_cache.contains(msg.id))
          .toList();
      duplicates += messages
          .where((msg) => msg.id.isNotEmpty && _cache.contains(msg.id))
          .length;

      debugPrint('📩 SMS fetched: ${messages.length}');
      debugPrint('🆕 New to process: ${newMessages.length}');

      if (newMessages.isEmpty) {
        _lastSynced = DateTime.now();
        _syncFailure = null;
        await _locked(() => _cache.updateSyncMeta());
        if (messages.isNotEmpty && !batch.truncated) {
          final newest = messages
              .map((m) => m.date)
              .reduce((a, b) => a.isAfter(b) ? a : b);
          await autoStore.advanceSmsCursor(newest);
        } else if (batch.truncated) {
          debugPrint(
            '⚠️ SMS scan hit ceiling (${messages.length} in window); '
            'cursor held',
          );
        }
        report = SmsSyncReport(
          outcome: SmsSyncOutcome.succeeded,
          scanned: scanned,
          duplicates: duplicates,
          truncated: batch.truncated,
        );
        _lastSmsSyncReport = report;
        return report;
      }

      final newTxs = <TransactionModel>[];
      final rejected = <String, String>{};

      for (final msg in newMessages) {
        if (!SmartParser.isDebitExpenseSms(msg.body)) {
          rejected[msg.id] = SmartParser.debitSmsRejectionReason(msg.body);
          continue;
        }
        final localResult = await smartParser.parse(msg.body, msg.id, msg.date);

        TransactionModel? finalResult;
        if (localResult != null && localResult.confidence >= 0.8) {
          finalResult = localResult;
          // Confidence only: merchant and amount are financial data and must
          // not reach the device log.
          debugPrint('⚡ Local High-Confidence (${localResult.confidence})');
        } else if (localResult != null) {
          final aiResult = await aiParser.parseSms(msg.body, msg.id, msg.date);
          if (aiResult != null && aiResult.type == TransactionType.expense) {
            // The AI path may not return a bank; keep the locally detected one
            // rather than silently dropping it.
            finalResult = _preferBank(aiResult, localResult);
          } else {
            finalResult = localResult.copyWith(needsReview: true);
          }
        }

        if (finalResult != null) {
          newTxs.add(_stampSyncMeta(_withBillHint(finalResult, msg.body)));
        } else {
          // Both local and AI rejected this valid-looking debit
          rejected[msg.id] = SmartParser.debitSmsRejectionReason(msg.body);
        }
      }

      skipped = rejected.length;
      if (rejected.isNotEmpty) {
        debugPrint('SMS FILTER: ${rejected.length} messages skipped');
      }

      // Reconcile against the FRESH ledger inside the cross-engine lock so a
      // concurrent manual edit or background Gmail commit is never overwritten
      // or double-counted.
      await _locked(() async {
        final accepted = <String, TransactionModel>{};
        final comparison = List<TransactionModel>.of(_transactions);
        for (final candidate in newTxs) {
          if (accepted.containsKey(candidate.id)) {
            duplicates++;
            continue;
          }
          final decision =
              CrossSourceReconciler.evaluate(candidate, comparison);
          switch (decision.kind) {
            case ReconciliationKind.exactDuplicate:
            case ReconciliationKind.crossSourceDuplicate:
              duplicates++;
              rejected[candidate.id] =
                  decision.kind == ReconciliationKind.crossSourceDuplicate
                      ? 'DUPLICATE_CROSS_SOURCE'
                      : 'DUPLICATE_ID';
            case ReconciliationKind.ambiguousForReview:
              ambiguous++;
              final flagged = CrossSourceReconciler.markAmbiguousForReview(
                candidate,
                matchedId: decision.matchedId!,
              );
              accepted[flagged.id] = flagged;
              comparison.add(flagged);
            case ReconciliationKind.unique:
              accepted[candidate.id] = candidate;
              comparison.add(candidate);
          }
        }
        if (accepted.isNotEmpty) {
          await _cache.putAll(accepted.values.toList(growable: false));
          _transactions = [
            ...accepted.values,
            for (final tx in _transactions)
              if (!accepted.containsKey(tx.id)) tx,
          ]..sort((a, b) => b.date.compareTo(a.date));
          _newThisSync = accepted.length;
          imported = accepted.length;
        }
        if (rejected.isNotEmpty) {
          await _cache.markRejectedAll(rejected);
        }
      });

      await _locked(() => _cache.updateSyncMeta());
      // Cursor advances ONLY after durable commit succeeded and only when the
      // inbox query was not truncated at its safety ceiling.
      if (messages.isNotEmpty && !batch.truncated) {
        final newest =
            messages.map((m) => m.date).reduce((a, b) => a.isAfter(b) ? a : b);
        await autoStore.advanceSmsCursor(newest);
      } else if (batch.truncated) {
        debugPrint(
          '⚠️ SMS scan hit ceiling (${messages.length} in window); '
          'cursor held',
        );
      }

      _lastSynced = DateTime.now();
      _syncFailure = null;
      report = SmsSyncReport(
        outcome: SmsSyncOutcome.succeeded,
        scanned: scanned,
        imported: imported,
        skipped: skipped,
        duplicates: duplicates,
        ambiguous: ambiguous,
        truncated: batch.truncated,
      );
      _lastSmsSyncReport = report;
      debugPrint('✅ Sync complete — $imported new transactions saved locally '
          '($duplicates duplicates, $ambiguous flagged for review)');
    } catch (e) {
      // Never silent: a scan that threw did not update the ledger, so the UI
      // must not imply it did.
      debugPrint('❌ Sync error: ${e.runtimeType}');
      _syncFailure = SyncFailure.scanFailed;
      report = const SmsSyncReport(outcome: SmsSyncOutcome.failed);
      _lastSmsSyncReport = report;
      // The batch is written all-or-nothing, so anything parsed but not
      // committed must not stay on screen. Reload what is actually stored.
      try {
        await _locked(() => _loadFromCache());
      } catch (reloadError) {
        debugPrint('⚠️ Reload after failed sync failed '
            '(${reloadError.runtimeType})');
      }
    } finally {
      _isSyncing = false;
      _notifyIfAlive();
    }

    // The budget alert is a notification side effect, not part of the sync.
    // It runs after the outcome is recorded and its own failure is contained:
    // a broken alert must never relabel a successful sync as failed.
    if (_syncFailure == null && report.outcome == SmsSyncOutcome.succeeded) {
      try {
        await _budgetMonitor.checkBudgetAlert(this);
      } catch (e) {
        debugPrint('Budget alert skipped (${e.runtimeType})');
      }
    }
    return report;
  }

  /// Rebuilds every SMS-derived transaction from the current scan window.
  ///
  /// The old implementation cleared the cache FIRST, so any failure in the
  /// following scan (no permission, a platform error, an empty inbox) left the
  /// user with nothing. This version never clears before it can scan:
  ///
  ///  1. scan — if the inbox yields nothing or the scan throws, return with the
  ///     ledger untouched (an empty scan is not evidence of an empty ledger);
  ///  2. parse into a staging list, keeping manual entries;
  ///  3. validate that the staging result is a complete, non-empty ledger and
  ///     commit it through one journalled activation, rolling back on failure.
  ///
  /// Returns true when the ledger was replaced, false when it was left alone.
  Future<bool> resyncFromSms() {
    final current = _resyncInFlight;
    if (current != null) return current;
    if (_smsSyncInFlight != null || _gmailSyncInFlight != null || _isSyncing) {
      return Future.value(false);
    }

    final operation = _performResyncFromSms();
    _resyncInFlight = operation;
    operation.then<void>(
      (_) {
        if (identical(_resyncInFlight, operation)) _resyncInFlight = null;
      },
      onError: (Object error, StackTrace stack) {
        if (identical(_resyncInFlight, operation)) _resyncInFlight = null;
      },
    );
    return operation;
  }

  Future<bool> _performResyncFromSms() async {
    await _initialization;
    if (_ledgerInitError != null) return false;
    _isSyncing = true;
    _newThisSync = 0;
    _notifyIfAlive();
    try {
      final fetcher = _resyncFetcher;
      final messages = fetcher != null
          ? await fetcher()
          : await SmsService().fetchTransactionSms(fromDate: _smsScanStartDate);

      if (messages.isEmpty) {
        debugPrint('↩️ Resync found no messages — ledger left unchanged');
        return false;
      }

      final staged = <String, TransactionModel>{};
      final smartParser = SmartParser();
      final aiParser = GeminiService();

      for (final msg in messages) {
        if (msg.id.isEmpty) continue;
        if (!SmartParser.isDebitExpenseSms(msg.body)) continue;
        final localResult = await smartParser.parse(msg.body, msg.id, msg.date);
        TransactionModel? result;
        if (localResult != null && localResult.confidence >= 0.8) {
          result = localResult;
        } else if (localResult != null) {
          final aiResult = await aiParser.parseSms(msg.body, msg.id, msg.date);
          if (aiResult != null && aiResult.type == TransactionType.expense) {
            result = _preferBank(aiResult, localResult);
          } else {
            result = localResult.copyWith(needsReview: true);
          }
        }
        if (result != null) {
          staged[result.id] = _withBillHint(result, msg.body);
        }
      }

      if (staged.isEmpty) {
        debugPrint('↩️ Resync parsed nothing — ledger left unchanged');
        return false;
      }
      // Resolve edits only after acquiring the lock. A user may have
      // saved a correction while the message scan was still running.
      await _locked(() async {
        final saved = {for (final tx in _transactions) tx.id: tx};
        final ledger = <TransactionModel>[
          for (final row in staged.values)
            saved[row.id]?.rebuiltFrom(row) ?? _stampSyncMeta(row),
          // A missing SMS must never erase an edit or ambiguous history.
          for (final old in saved.values)
            if (!staged.containsKey(old.id) &&
                (!old.fromSms || old.smsEdits?.isEmpty != true))
              old,
        ]..sort((a, b) => b.date.compareTo(a.date));
        await _cache.replaceAllWithIds(ledger,
            expectedIds: {for (final row in ledger) row.id});
        _transactions = ledger;
      });
      _lastSynced = DateTime.now();
      _notifyIfAlive();
      return true;
    } catch (e) {
      debugPrint('❌ Resync error (${e.runtimeType}) — ledger left unchanged');
      return false;
    } finally {
      _isSyncing = false;
      _notifyIfAlive();
    }
  }

  /// Kept for callers that used the old name; delegates to [resyncFromSms].
  Future<void> forceFullResync() async {
    await resyncFromSms();
  }

  /// Updates one record copy-on-write.
  ///
  /// Screens cache their filtered list keyed on the ledger's identity. Mutating
  /// the existing list in place kept that identity, so Activity could serve a
  /// stale copy after an edit. Always replace the list instead.
  void _replaceAt(int index, TransactionModel updated) {
    final next = List<TransactionModel>.of(_transactions);
    next[index] = updated;
    _transactions = next;
  }

  Future<void> _editRow(
      String id, TransactionModel Function(TransactionModel) edit) async {
    await _initialization;
    if (_ledgerInitError != null) return;
    await _locked(() async {
      final index = _transactions.indexWhere((t) => t.id == id);
      if (index < 0) return;
      final updated = _stampSyncMeta(edit(_transactions[index]));
      await _cache.put(updated);
      _replaceAt(index, updated);
      _notifyIfAlive();
    });
  }

  Future<void> toggleExclude(String id) =>
      _editRow(id, (row) => row.userEdit(isExcluded: !row.isExcluded));

  /// Sets the exclusion flag on several records through ONE journalled write.
  ///
  /// Returns how many records actually changed. Memory is updated only after
  /// the encrypted write verifies, so a failed write cannot make the dashboard
  /// show a change that is not persisted. All dependent screens rebuild from
  /// this provider, preserving a single source of spending truth.
  Future<int> setExclusionForIds(
    Set<String> ids,
    bool isExcluded,
  ) async {
    await _initialization;
    if (_ledgerInitError != null) {
      throw StateError('The ledger is unreadable; no change was made.');
    }
    if (ids.isEmpty) return 0;
    return _locked(() async {
      final updated = <TransactionModel>[];
      for (final tx in _transactions) {
        if (!ids.contains(tx.id) || tx.isExcluded == isExcluded) continue;
        updated.add(_stampSyncMeta(tx.userEdit(isExcluded: isExcluded)));
      }
      if (updated.isEmpty) return 0;
      await _cache.putAll(updated);
      final byId = {for (final tx in updated) tx.id: tx};
      for (var i = 0; i < _transactions.length; i++) {
        final replacement = byId[_transactions[i].id];
        if (replacement != null) _transactions[i] = replacement;
      }
      _notifyIfAlive();
      return updated.length;
    });
  }

  /// Deletes several records through one journalled index switch. Returns the
  /// exact snapshots that were removed (for the assistant audit/undo trail).
  Future<List<TransactionModel>> deleteTransactionsByIds(
    Set<String> ids,
  ) async {
    await _initialization;
    if (_ledgerInitError != null) {
      throw StateError('The ledger is unreadable; no change was made.');
    }
    if (ids.isEmpty) return const [];
    return _locked(() async {
      final removed = [
        for (final tx in _transactions)
          if (ids.contains(tx.id)) tx
      ];
      if (removed.isEmpty) return const <TransactionModel>[];
      await _cache.removeMany(ids);
      // Best-effort: a failed tombstone write must not prevent local deletion.
      await _recordTombstones(removed);
      final removedIds = {for (final tx in removed) tx.id};
      _transactions =
          _transactions.where((tx) => !removedIds.contains(tx.id)).toList();
      _notifyIfAlive();
      return removed;
    });
  }

  Future<int> restoreTransactions(List<TransactionModel> snapshots) async {
    await _initialization;
    if (_ledgerInitError != null) {
      throw StateError('The ledger is unreadable; no change was made.');
    }
    if (snapshots.isEmpty) return 0;
    return _locked(() async {
      snapshots = [for (final s in snapshots) _stampSyncMeta(s)];
      await _cache.putAll(snapshots);
      final byId = {for (final tx in snapshots) tx.id: tx};
      _transactions = [
        for (final tx in _transactions)
          if (!byId.containsKey(tx.id)) tx else byId[tx.id]!,
        for (final tx in snapshots)
          if (!_transactions.any((existing) => existing.id == tx.id)) tx,
      ]..sort((a, b) => b.date.compareTo(a.date));
      _notifyIfAlive();
      return snapshots.length;
    });
  }

  /// Restores the exact pre-change exclusion flags for an undo.
  Future<int> restoreExclusionStates(Map<String, bool> previousStates) async {
    await _initialization;
    if (_ledgerInitError != null) {
      throw StateError('The ledger is unreadable; no change was made.');
    }
    if (previousStates.isEmpty) return 0;
    return _locked(() async {
      final updated = <TransactionModel>[];
      for (final tx in _transactions) {
        final target = previousStates[tx.id];
        if (target == null || tx.isExcluded == target) continue;
        updated.add(_stampSyncMeta(tx.userEdit(isExcluded: target)));
      }
      if (updated.isEmpty) return 0;
      await _cache.putAll(updated);
      final byId = {for (final tx in updated) tx.id: tx};
      for (var i = 0; i < _transactions.length; i++) {
        final replacement = byId[_transactions[i].id];
        if (replacement != null) _transactions[i] = replacement;
      }
      _notifyIfAlive();
      return updated.length;
    });
  }

  Future<void> updateCategory(String id, String newCategory) => _editRow(
      id,
      (row) =>
          row.userEdit(category: newCategory).copyWith(needsReview: false));

  Future<void> updateTransaction(
    String id, {
    required int amount,
    required String merchant,
    required String category,
    required TransactionType type,
    required bool isExcluded,
    String? bank,
    TransactionModel? editorBaseline,
  }) =>
      _editRow(id, (row) {
        // Compare the explicit save to the form as opened, not to a parser
        // result. Untouched form fields must not undo a concurrent refresh.
        final before = editorBaseline ?? row;
        return row
            .userEdit(
              amountMinor: amount == before.amountMinor ? null : amount,
              merchant: merchant == before.merchant.trim() ? null : merchant,
              category: category == before.category ? null : category,
              type: type == before.type ? null : type,
              isExcluded: isExcluded == before.isExcluded ? null : isExcluded,
              bank: bank == (before.bank?.trim() ?? '') ? null : bank,
            )
            .copyWith(needsReview: false);
      });

  /// Imports bank alert emails from Gmail.
  ///
  /// Returns what the run found, imported and skipped so the screen can tell
  /// "no bank mail matched" from "mail matched but no parser recognised it".
  /// The whole batch is parsed first and committed in one journalled write,
  /// matching the SMS scan. Raw email text is never stored: the record keeps
  /// only the same derived fields as SMS and a `Email-Gmail` source marker;
  /// the Gmail message id is the dedupe key.
  ///
  /// The Gmail cursor is advanced only after that write succeeds, and never
  /// past a message that matched debit wording but failed to parse, so a
  /// parser fix can still pick it up on a later sync.
  Future<GmailSyncReport> importFromGmail({GmailEmailSource? source}) async {
    await _initialization;
    if (_ledgerInitError != null) {
      throw const LedgerUnavailableException();
    }
    if (_hasAnySyncInFlight) throw const EmailImportBusyException();
    final flightCompleter = Completer<void>();
    final flight = flightCompleter.future;
    _gmailSyncInFlight = flight;
    _isSyncing = true;
    _newThisSync = 0;
    _notifyIfAlive();
    StartupTrace.mark('gmailRequested');
    final gmailSource = source ?? GmailEmailSource();
    try {
      // Refresh disk state before building the dedupe set so any background
      // worker commit is visible before we query Gmail.
      await reloadIfRevisionChanged();
      // Skip bodies already turned into records, and bodies already rejected:
      // re-downloading the same non-transaction mail on every sync was pure
      // cost. A rejection is still retryable after `clearRejected`, because the
      // cursor below never moves past a message that failed to parse.
      final seenIds = <String>{
        ..._cache.cachedIds,
        for (final rejected in _cache.rejectedMessages) rejected.id,
      };
      final alerts = await gmailSource.fetchBankAlerts(
        seenIds: seenIds,
        since: await gmailSource.lastSyncAt(),
      );
      if (alerts.isEmpty) {
        _syncFailure = null;
        _lastSynced = DateTime.now();
        // Record the completed run for the screen. Without this the import
        // cursor — which only advances when mail actually matched — stayed
        // null forever, so a person whose bank domain was not yet on the
        // allowlist saw "Last sync: never" after every single sync.
        await gmailSource.markSyncedAt(DateTime.now());
        return GmailSyncReport.empty;
      }

      final parser = SmartParser();
      final parsedBatch = <TransactionModel>[];
      final rejected = <String, String>{};
      final retryable = <String>{};
      var duplicates = 0;
      var ambiguous = 0;
      var imported = 0;
      for (final alert in alerts) {
        final id = 'gmail:${alert.id}';
        // A message with no debit wording is a definitive non-transaction and
        // must not hold the cursor back. A message that looks like a debit but
        // yields no amount is a parser failure and stays retryable.
        if (!SmartParser.isDebitExpenseSms(alert.text)) {
          rejected[id] = 'EMAIL_NOT_A_DEBIT';
          continue;
        }
        final parsed = await parser.parse(alert.text, id, alert.date);
        if (parsed == null) {
          rejected[id] = 'EMAIL_PARSE_FAILED';
          retryable.add(id);
          continue;
        }
        parsedBatch.add(_stampSyncMeta(parsed.copyWith(
          source: 'Email-Gmail',
          originalSms: '',
          paymentMethod:
              parsed.paymentMethod == 'SMS' ? 'Email' : parsed.paymentMethod,
        )));
      }

      // Reconcile against the FRESH ledger inside the cross-engine lock so a
      // concurrent manual edit or SMS commit is never overwritten or
      // double-counted.
      await _locked(() async {
        final accepted = <String, TransactionModel>{};
        final comparison = List<TransactionModel>.of(_transactions);
        for (final candidate in parsedBatch) {
          if (accepted.containsKey(candidate.id)) {
            duplicates++;
            continue;
          }
          final decision =
              CrossSourceReconciler.evaluate(candidate, comparison);
          switch (decision.kind) {
            case ReconciliationKind.exactDuplicate:
            case ReconciliationKind.crossSourceDuplicate:
              duplicates++;
              rejected[candidate.id] =
                  decision.kind == ReconciliationKind.crossSourceDuplicate
                      ? 'DUPLICATE_CROSS_SOURCE'
                      : 'DUPLICATE_ID';
            case ReconciliationKind.ambiguousForReview:
              ambiguous++;
              final flagged = CrossSourceReconciler.markAmbiguousForReview(
                candidate,
                matchedId: decision.matchedId!,
              );
              accepted[flagged.id] = flagged;
              comparison.add(flagged);
            case ReconciliationKind.unique:
              accepted[candidate.id] = candidate;
              comparison.add(candidate);
          }
        }
        if (accepted.isNotEmpty) {
          await _cache.putAll(accepted.values.toList(growable: false));
          _transactions = [
            ...accepted.values,
            for (final tx in _transactions)
              if (!accepted.containsKey(tx.id)) tx,
          ]..sort((a, b) => b.date.compareTo(a.date));
          _newThisSync = accepted.length;
          imported = accepted.length;
        }
        if (rejected.isNotEmpty) {
          await _cache.markRejectedAll(rejected);
        }
      });
      await _locked(() => _cache.updateSyncMeta());

      // Commit succeeded: only now is it safe to move the cursor.
      //
      // The cursor stops one second before the OLDEST unparsed debit, so the
      // next sync lists it again instead of stepping over it. Previously every
      // alert counted as "committed" because rejected ones were included in the
      // count, so one parser miss moved the boundary past that message forever
      // and it could never be retried after a parser fix.
      if (alerts.isNotEmpty) {
        final newest =
            alerts.map((a) => a.date).reduce((a, b) => a.isAfter(b) ? a : b);
        final retryDates = alerts
            .where((a) => retryable.contains('gmail:${a.id}'))
            .map((a) => a.date)
            .toList();
        final cursor = retryDates.isEmpty
            ? newest
            : retryDates
                .reduce((a, b) => a.isBefore(b) ? a : b)
                .subtract(const Duration(seconds: 1));
        await gmailSource.markImported(cursor);
      }
      // A sync that found nothing is still a completed sync, so the screen can
      // stop claiming it has never run.
      await gmailSource.markSyncedAt(DateTime.now());

      _lastSynced = DateTime.now();
      _syncFailure = null;
      return GmailSyncReport(
        found: alerts.length,
        imported: imported,
        skipped: rejected.length - duplicates,
        duplicates: duplicates,
        ambiguous: ambiguous,
      );
    } catch (e) {
      debugPrint('❌ Email import error: ${e.runtimeType}');
      _syncFailure = SyncFailure.scanFailed;
      try {
        await _locked(() => _loadFromCache());
      } catch (reloadError) {
        debugPrint('⚠️ Reload after failed email import failed '
            '(${reloadError.runtimeType})');
      }
      rethrow;
    } finally {
      _isSyncing = false;
      if (identical(_gmailSyncInFlight, flight)) _gmailSyncInFlight = null;
      if (!flightCompleter.isCompleted) flightCompleter.complete();
      _notifyIfAlive();
    }
  }

  Future<void> addTransaction(TransactionModel transaction) async {
    await _initialization;
    // A failed ledger is not a silent no-op: the Add form treats a normal
    // return as success, so it must see this failure and keep the entry.
    if (_ledgerInitError != null) {
      throw const LedgerUnavailableException();
    }
    final stamped = _stampSyncMeta(transaction);
    // Serialize with every other cache activation. Two activations that both
    // read the old id index and then write would otherwise let the later
    // writer drop the earlier record from the persistent index.
    await _locked(() => _cache.put(stamped));
    // Copy-on-write: screens cache filtered views keyed on list identity.
    _transactions = [..._transactions, stamped]
      ..sort((a, b) => b.date.compareTo(a.date));
    _notifyIfAlive();
  }

  /// Deterministic bank merge: a known bank is never replaced by an unknown one.
  /// Used where a later parsing path (AI) may lack the bank the local parser
  /// already found.
  TransactionModel _preferBank(
    TransactionModel primary,
    TransactionModel fallback,
  ) {
    if (BankRecognizer.isKnown(primary.bank)) return primary;
    if (BankRecognizer.isKnown(fallback.bank)) {
      return primary.copyWith(bank: fallback.bank);
    }
    return primary;
  }

  /// Adds the non-sensitive bill hint while the authorized SMS body is still
  /// in scope. This keeps detection working after the raw body is discarded.
  TransactionModel _withBillHint(TransactionModel tx, String sms) {
    final signal = const BillClassifier().classifyText(
      sms,
      merchant: tx.merchant,
      category: tx.category,
      amountMinor: tx.amountMinor,
      reference: tx.reference,
    );
    return tx.copyWith(
      billKindHint: signal.kind.name,
      billReminderHint: signal.reminderOnly,
    );
  }

  /// The salary cycle that is "now" for everything cycle-oriented: Home's
  /// headline total, the cycle-over-cycle pill, and the monthly budget.
  ///
  /// Uses the same `salary_day` preference [PeriodProvider] writes, loaded once
  /// during init, so services without a [BuildContext] — notably the budget
  /// monitor — compute exactly the boundary the dashboard shows.
  DateTimeRange get currentSalaryCycle =>
      PeriodMath.salaryCycle(salaryDay: _salaryDay);

  int _salaryDay = 1;

  /// Re-reads the salary day after the settings prompt changes it.
  ///
  /// The budget monitor computes alerts from [currentSalaryCycle], so without
  /// this the dashboard would show the new cycle while alerts kept using the
  /// value cached at startup.
  Future<void> reloadSalaryDay() async {
    final prefs = await SharedPreferences.getInstance();
    final next = prefs.getInt('salary_day') ?? 1;
    if (next == _salaryDay) return;
    _salaryDay = next;
    _notifyIfAlive();
  }

  /// How many SMS the scanner has skipped as "not a debit it understands".
  /// Only ids are kept for these messages, never their text.
  int get skippedMessageCount => _cache.rejectedCount;

  /// Lets the scanner look at every skipped message again, then rescans.
  /// Safe to repeat: saved transactions keep blocking re-import, so a message
  /// can be saved at most once. Returns how many skipped messages were
  /// reconsidered.
  Future<int> recheckSkippedMessages() async {
    await _initialization;
    final n = await _locked(() => _cache.clearRejected());
    await AutoSyncStore().resetSmsCursor();
    _notifyIfAlive();
    if (n > 0) await syncFromSms();
    return n;
  }

  Future<void> clearAll() async {
    await _initialization;
    await _locked(() async {
      await _cache.clearAll();
      _transactions = <TransactionModel>[];
      _lastSynced = null;
      _newThisSync = 0;
    });
    _notifyIfAlive();
  }

  // ─── BACKUP EXPORT / IMPORT HELPERS ───────────────────────────────────────

  Future<String> exportBackupJson({bool includeSensitive = false}) async {
    await _initialization;
    return await _cache.exportToJsonString(
      includeSensitive: includeSensitive,
    );
  }

  Future<int> importBackupJson(String jsonString,
      {bool replace = false}) async {
    await _initialization;
    final count = await _locked(() async {
      final importedCount =
          await _cache.importFromJsonString(jsonString, replace: replace);
      await _loadFromCache();
      return importedCount;
    });
    _notifyIfAlive();
    return count;
  }

  // Aliases for SettingsScreen compatibility
  Future<String> exportToJson({bool includeSensitive = false}) =>
      exportBackupJson(includeSensitive: includeSensitive);
  Future<int> importFromJson(String jsonString) => importBackupJson(jsonString);
}

/// Mutable accumulator produced by [TransactionProvider.statsBy].
class InstrumentStat {
  int spent = 0;
  int received = 0;
  int count = 0;
}

/// Outcome of one incremental SMS sync run.
enum SmsSyncOutcome {
  idle,
  succeeded,
  permissionDenied,
  ledgerUnavailable,
  busy,
  failed,
}

/// Structured result of one incremental SMS sync run.
class SmsSyncReport {
  final SmsSyncOutcome outcome;
  final int scanned;
  final int imported;
  final int skipped;
  final int duplicates;
  final int ambiguous;
  final bool truncated;

  const SmsSyncReport({
    required this.outcome,
    this.scanned = 0,
    this.imported = 0,
    this.skipped = 0,
    this.duplicates = 0,
    this.ambiguous = 0,
    this.truncated = false,
  });

  bool get succeeded => outcome == SmsSyncOutcome.succeeded;
}

/// Why a sync attempt did not complete.
///
/// The two cases need different words and different actions: a denied
/// permission is fixed in Android settings, while a scan that threw is fixed by
/// retrying. Collapsing them into one "sync failed" message would leave the
/// user with no idea what to do.
enum SyncFailure {
  /// The SMS permission is not granted, so no inbox could be read.
  permissionDenied,

  /// The permission was granted but reading or parsing the inbox threw.
  scanFailed,
}
