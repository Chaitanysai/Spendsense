import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Allowed automatic financial-message sync intervals.
///
/// [off] disables automatic runs completely (manual Sync now only).
/// When automatic sync is switched on, [defaultEnabled] is [h1] (1 hour).
enum AutoSyncInterval {
  off(0, 'Off (manual only)', 'Off'),
  m15(15, '15 minutes', '15 min'),
  m30(30, '30 minutes', '30 min'),
  m45(45, '45 minutes', '45 min'),
  h1(60, '1 hour', '1 hr'),
  h2(120, '2 hours', '2 hr'),
  h12(720, '12 hours', '12 hr'),
  h24(1440, '24 hours', '24 hr');

  final int minutes;
  final String label;
  final String shortLabel;

  const AutoSyncInterval(this.minutes, this.label, this.shortLabel);

  static const AutoSyncInterval defaultEnabled = AutoSyncInterval.h1;

  Duration? get duration => minutes == 0 ? null : Duration(minutes: minutes);

  bool get isEnabled => minutes > 0;

  static AutoSyncInterval fromMinutes(int? raw) {
    if (raw == null) return AutoSyncInterval.off;
    for (final value in AutoSyncInterval.values) {
      if (value.minutes == raw) return value;
    }
    return AutoSyncInterval.off;
  }
}

/// Overall state shown on the Automatic sync screen and summary tile.
enum AutoSyncStatus {
  idle('Idle'),
  running('Syncing…'),
  succeeded('Up to date'),
  partialFailure('Partial failure'),
  failed('Sync failed'),
  offline('Offline'),
  permissionDenied('SMS permission needed'),
  authExpired('Gmail authorization expired'),
  consentRequired('Gmail consent required'),
  busy('Another sync is running'),
  interrupted('Previous sync interrupted'),
  ledgerUnavailable('Ledger unavailable');

  final String label;

  const AutoSyncStatus(this.label);

  static AutoSyncStatus fromName(String? raw) {
    if (raw == null) return AutoSyncStatus.idle;
    for (final value in AutoSyncStatus.values) {
      if (value.name == raw) return value;
    }
    return AutoSyncStatus.idle;
  }
}

/// Persisted user configuration for automatic financial-message sync.
///
/// Supports independent SMS and Gmail switches AND independent intervals.
/// Stores preferences only — never SMS text, email bodies, subjects, merchants,
/// amounts, addresses, or OAuth tokens.
@immutable
class AutoSyncConfig {
  final bool enabled;
  final AutoSyncInterval interval;
  final bool smsEnabled;
  final AutoSyncInterval smsInterval;
  final bool gmailEnabled;
  final AutoSyncInterval gmailInterval;

  const AutoSyncConfig({
    this.enabled = false,
    this.interval = AutoSyncInterval.defaultEnabled,
    this.smsEnabled = false,
    this.smsInterval = AutoSyncInterval.defaultEnabled,
    this.gmailEnabled = false,
    this.gmailInterval = AutoSyncInterval.defaultEnabled,
  });

  /// Effective SMS schedule interval: [AutoSyncInterval.off] when SMS is
  /// disabled, master is disabled, or SMS interval itself is Off.
  AutoSyncInterval get effectiveSmsInterval =>
      enabled && smsEnabled && smsInterval.isEnabled
          ? smsInterval
          : AutoSyncInterval.off;

  /// Effective Gmail schedule interval: [AutoSyncInterval.off] when Gmail is
  /// disabled, master is disabled, or Gmail interval itself is Off.
  AutoSyncInterval get effectiveGmailInterval =>
      enabled && gmailEnabled && gmailInterval.isEnabled
          ? gmailInterval
          : AutoSyncInterval.off;

  /// Backwards-compatible shortest active interval across enabled sources.
  AutoSyncInterval get effectiveInterval {
    final sms = effectiveSmsInterval;
    final gmail = effectiveGmailInterval;
    if (sms.isEnabled && gmail.isEnabled) {
      return sms.minutes <= gmail.minutes ? sms : gmail;
    }
    if (sms.isEnabled) return sms;
    if (gmail.isEnabled) return gmail;
    return AutoSyncInterval.off;
  }

  bool get hasAnySource => smsEnabled || gmailEnabled;

  AutoSyncConfig copyWith({
    bool? enabled,
    AutoSyncInterval? interval,
    bool? smsEnabled,
    AutoSyncInterval? smsInterval,
    bool? gmailEnabled,
    AutoSyncInterval? gmailInterval,
  }) =>
      AutoSyncConfig(
        enabled: enabled ?? this.enabled,
        interval: interval ?? this.interval,
        smsEnabled: smsEnabled ?? this.smsEnabled,
        smsInterval: smsInterval ?? this.smsInterval,
        gmailEnabled: gmailEnabled ?? this.gmailEnabled,
        gmailInterval: gmailInterval ?? this.gmailInterval,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AutoSyncConfig &&
          other.enabled == enabled &&
          other.interval == interval &&
          other.smsEnabled == smsEnabled &&
          other.smsInterval == smsInterval &&
          other.gmailEnabled == gmailEnabled &&
          other.gmailInterval == gmailInterval;

  @override
  int get hashCode => Object.hash(
        enabled,
        interval,
        smsEnabled,
        smsInterval,
        gmailEnabled,
        gmailInterval,
      );
}

/// Persisted non-sensitive sync status, timestamps, and counters.
@immutable
class AutoSyncSnapshot {
  final AutoSyncStatus status;
  final AutoSyncStatus smsStatus;
  final AutoSyncStatus gmailStatus;
  final DateTime? lastSuccessAt;
  final DateTime? lastAttemptAt;
  final DateTime? lastSmsSuccessAt;
  final DateTime? lastSmsAttemptAt;
  final DateTime? lastGmailSuccessAt;
  final DateTime? lastGmailAttemptAt;
  final DateTime? nextSmsApproxAt;
  final DateTime? nextGmailApproxAt;
  final String? smsError;
  final String? gmailError;
  final int lastSmsImported;
  final int lastSmsDuplicates;
  final int lastSmsAmbiguous;
  final int lastGmailImported;
  final int lastGmailFound;
  final int lastGmailDuplicates;
  final int lastGmailAmbiguous;
  final int totalImported;
  final int totalDuplicates;
  final int totalAmbiguous;

  const AutoSyncSnapshot({
    this.status = AutoSyncStatus.idle,
    this.smsStatus = AutoSyncStatus.idle,
    this.gmailStatus = AutoSyncStatus.idle,
    this.lastSuccessAt,
    this.lastAttemptAt,
    this.lastSmsSuccessAt,
    this.lastSmsAttemptAt,
    this.lastGmailSuccessAt,
    this.lastGmailAttemptAt,
    this.nextSmsApproxAt,
    this.nextGmailApproxAt,
    this.smsError,
    this.gmailError,
    this.lastSmsImported = 0,
    this.lastSmsDuplicates = 0,
    this.lastSmsAmbiguous = 0,
    this.lastGmailImported = 0,
    this.lastGmailFound = 0,
    this.lastGmailDuplicates = 0,
    this.lastGmailAmbiguous = 0,
    this.totalImported = 0,
    this.totalDuplicates = 0,
    this.totalAmbiguous = 0,
  });

  AutoSyncSnapshot copyWith({
    AutoSyncStatus? status,
    AutoSyncStatus? smsStatus,
    AutoSyncStatus? gmailStatus,
    DateTime? lastSuccessAt,
    DateTime? lastAttemptAt,
    DateTime? lastSmsSuccessAt,
    DateTime? lastSmsAttemptAt,
    DateTime? lastGmailSuccessAt,
    DateTime? lastGmailAttemptAt,
    DateTime? nextSmsApproxAt,
    bool clearNextSmsApproxAt = false,
    DateTime? nextGmailApproxAt,
    bool clearNextGmailApproxAt = false,
    String? smsError,
    bool clearSmsError = false,
    String? gmailError,
    bool clearGmailError = false,
    int? lastSmsImported,
    int? lastSmsDuplicates,
    int? lastSmsAmbiguous,
    int? lastGmailImported,
    int? lastGmailFound,
    int? lastGmailDuplicates,
    int? lastGmailAmbiguous,
    int? totalImported,
    int? totalDuplicates,
    int? totalAmbiguous,
  }) =>
      AutoSyncSnapshot(
        status: status ?? this.status,
        smsStatus: smsStatus ?? this.smsStatus,
        gmailStatus: gmailStatus ?? this.gmailStatus,
        lastSuccessAt: lastSuccessAt ?? this.lastSuccessAt,
        lastAttemptAt: lastAttemptAt ?? this.lastAttemptAt,
        lastSmsSuccessAt: lastSmsSuccessAt ?? this.lastSmsSuccessAt,
        lastSmsAttemptAt: lastSmsAttemptAt ?? this.lastSmsAttemptAt,
        lastGmailSuccessAt: lastGmailSuccessAt ?? this.lastGmailSuccessAt,
        lastGmailAttemptAt: lastGmailAttemptAt ?? this.lastGmailAttemptAt,
        nextSmsApproxAt: clearNextSmsApproxAt
            ? null
            : (nextSmsApproxAt ?? this.nextSmsApproxAt),
        nextGmailApproxAt: clearNextGmailApproxAt
            ? null
            : (nextGmailApproxAt ?? this.nextGmailApproxAt),
        smsError: clearSmsError ? null : (smsError ?? this.smsError),
        gmailError: clearGmailError ? null : (gmailError ?? this.gmailError),
        lastSmsImported: lastSmsImported ?? this.lastSmsImported,
        lastSmsDuplicates: lastSmsDuplicates ?? this.lastSmsDuplicates,
        lastSmsAmbiguous: lastSmsAmbiguous ?? this.lastSmsAmbiguous,
        lastGmailImported: lastGmailImported ?? this.lastGmailImported,
        lastGmailFound: lastGmailFound ?? this.lastGmailFound,
        lastGmailDuplicates: lastGmailDuplicates ?? this.lastGmailDuplicates,
        lastGmailAmbiguous: lastGmailAmbiguous ?? this.lastGmailAmbiguous,
        totalImported: totalImported ?? this.totalImported,
        totalDuplicates: totalDuplicates ?? this.totalDuplicates,
        totalAmbiguous: totalAmbiguous ?? this.totalAmbiguous,
      );
}

/// Persistence layer for [AutoSyncConfig], [AutoSyncSnapshot], incremental
/// SMS cursor, owner account binding, and cross-engine ledger revision.
///
/// Only non-sensitive preference keys and sanitized status strings are stored.
/// Also tracks an [inProgressKey] marker so a process kill mid-sync is
/// detected and surfaced as [AutoSyncStatus.interrupted] on the next launch
/// rather than quietly appearing up to date.
class AutoSyncStore {
  static const enabledKey = 'auto_sync_enabled_v1';
  static const intervalMinutesKey = 'auto_sync_interval_minutes_v1';
  static const smsEnabledKey = 'auto_sync_sms_enabled_v1';
  static const smsIntervalMinutesKey = 'auto_sync_sms_interval_minutes_v1';
  static const gmailEnabledKey = 'auto_sync_gmail_enabled_v1';
  static const gmailIntervalMinutesKey = 'auto_sync_gmail_interval_minutes_v1';
  static const ownerUidKey = 'auto_sync_owner_uid_v1';
  static const smsCursorMsKey = 'auto_sync_sms_cursor_ms_v1';
  static const ledgerRevisionKey = 'auto_sync_ledger_revision_v1';

  static const lastSuccessKey = 'auto_sync_last_success_v1';
  static const lastAttemptKey = 'auto_sync_last_attempt_v1';
  static const lastSmsSuccessKey = 'auto_sync_last_sms_success_v1';
  static const lastSmsAttemptKey = 'auto_sync_last_sms_attempt_v1';
  static const lastGmailSuccessKey = 'auto_sync_last_gmail_success_v1';
  static const lastGmailAttemptKey = 'auto_sync_last_gmail_attempt_v1';
  static const statusKey = 'auto_sync_last_status_v1';
  static const smsStatusKey = 'auto_sync_sms_status_v1';
  static const gmailStatusKey = 'auto_sync_gmail_status_v1';
  static const smsErrorKey = 'auto_sync_last_error_sms_v1';
  static const gmailErrorKey = 'auto_sync_last_error_gmail_v1';
  static const smsImportedKey = 'auto_sync_last_sms_imported_v1';
  static const smsDuplicatesKey = 'auto_sync_last_sms_duplicates_v1';
  static const smsAmbiguousKey = 'auto_sync_last_sms_ambiguous_v1';
  static const gmailImportedKey = 'auto_sync_last_gmail_imported_v1';
  static const gmailFoundKey = 'auto_sync_last_gmail_found_v1';
  static const gmailDuplicatesKey = 'auto_sync_last_gmail_duplicates_v1';
  static const gmailAmbiguousKey = 'auto_sync_last_gmail_ambiguous_v1';
  static const totalImportedKey = 'auto_sync_total_imported_v1';
  static const totalDuplicatesKey = 'auto_sync_total_duplicates_v1';
  static const totalAmbiguousKey = 'auto_sync_total_ambiguous_v1';
  static const inProgressKey = 'auto_sync_in_progress_v1';

  Future<SharedPreferences> _freshPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (Platform.isAndroid) {
      await prefs.reload();
    }
    return prefs;
  }

  Future<AutoSyncConfig> loadConfig() async {
    final prefs = await _freshPrefs();
    final enabled = prefs.getBool(enabledKey) ?? false;
    final storedMinutes = prefs.getInt(intervalMinutesKey);
    final parsed = AutoSyncInterval.fromMinutes(storedMinutes);
    final interval =
        parsed.isEnabled ? parsed : AutoSyncInterval.defaultEnabled;

    final smsMinutes = prefs.getInt(smsIntervalMinutesKey);
    final parsedSms = smsMinutes == null
        ? interval
        : AutoSyncInterval.fromMinutes(smsMinutes);
    final gmailMinutes = prefs.getInt(gmailIntervalMinutesKey);
    final parsedGmail = gmailMinutes == null
        ? interval
        : AutoSyncInterval.fromMinutes(gmailMinutes);

    final smsEnabled = prefs.getBool(smsEnabledKey) ?? false;
    final gmailEnabled = prefs.getBool(gmailEnabledKey) ?? false;
    return AutoSyncConfig(
      enabled: enabled && (storedMinutes == null || parsed.isEnabled),
      interval: interval,
      smsEnabled: smsEnabled,
      smsInterval:
          parsedSms.isEnabled || smsMinutes == 0 ? parsedSms : interval,
      gmailEnabled: gmailEnabled,
      gmailInterval:
          parsedGmail.isEnabled || gmailMinutes == 0 ? parsedGmail : interval,
    );
  }

  Future<void> saveConfig(AutoSyncConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setBool(enabledKey, config.enabled),
      prefs.setInt(
        intervalMinutesKey,
        config.interval.isEnabled
            ? config.interval.minutes
            : AutoSyncInterval.defaultEnabled.minutes,
      ),
      prefs.setBool(smsEnabledKey, config.smsEnabled),
      prefs.setInt(smsIntervalMinutesKey, config.smsInterval.minutes),
      prefs.setBool(gmailEnabledKey, config.gmailEnabled),
      prefs.setInt(gmailIntervalMinutesKey, config.gmailInterval.minutes),
    ]);
  }

  /// Loads persisted sync status and detects an interrupted prior run.
  Future<(AutoSyncSnapshot, bool wasInterrupted)> loadSnapshot() async {
    final prefs = await _freshPrefs();
    final wasInterrupted = prefs.getBool(inProgressKey) ?? false;
    final rawStatus = AutoSyncStatus.fromName(prefs.getString(statusKey));
    final snapshot = AutoSyncSnapshot(
      status: wasInterrupted ? AutoSyncStatus.interrupted : rawStatus,
      smsStatus: AutoSyncStatus.fromName(prefs.getString(smsStatusKey)),
      gmailStatus: AutoSyncStatus.fromName(prefs.getString(gmailStatusKey)),
      lastSuccessAt: _parseTime(prefs.getString(lastSuccessKey)),
      lastAttemptAt: _parseTime(prefs.getString(lastAttemptKey)),
      lastSmsSuccessAt: _parseTime(prefs.getString(lastSmsSuccessKey)),
      lastSmsAttemptAt: _parseTime(prefs.getString(lastSmsAttemptKey)),
      lastGmailSuccessAt: _parseTime(prefs.getString(lastGmailSuccessKey)),
      lastGmailAttemptAt: _parseTime(prefs.getString(lastGmailAttemptKey)),
      smsError: prefs.getString(smsErrorKey),
      gmailError: prefs.getString(gmailErrorKey),
      lastSmsImported: prefs.getInt(smsImportedKey) ?? 0,
      lastSmsDuplicates: prefs.getInt(smsDuplicatesKey) ?? 0,
      lastSmsAmbiguous: prefs.getInt(smsAmbiguousKey) ?? 0,
      lastGmailImported: prefs.getInt(gmailImportedKey) ?? 0,
      lastGmailFound: prefs.getInt(gmailFoundKey) ?? 0,
      lastGmailDuplicates: prefs.getInt(gmailDuplicatesKey) ?? 0,
      lastGmailAmbiguous: prefs.getInt(gmailAmbiguousKey) ?? 0,
      totalImported: prefs.getInt(totalImportedKey) ?? 0,
      totalDuplicates: prefs.getInt(totalDuplicatesKey) ?? 0,
      totalAmbiguous: prefs.getInt(totalAmbiguousKey) ?? 0,
    );
    if (wasInterrupted) {
      await prefs.setBool(inProgressKey, false);
      await prefs.setString(statusKey, AutoSyncStatus.interrupted.name);
    }
    return (snapshot, wasInterrupted);
  }

  Future<void> setInProgress(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(inProgressKey, value);
  }

  Future<String?> loadOwnerUid() async {
    final prefs = await _freshPrefs();
    final raw = prefs.getString(ownerUidKey);
    return raw == null || raw.isEmpty ? null : raw;
  }

  Future<void> saveOwnerUid(String? uid) async {
    final prefs = await SharedPreferences.getInstance();
    if (uid == null || uid.isEmpty) {
      await prefs.remove(ownerUidKey);
    } else {
      await prefs.setString(ownerUidKey, uid);
    }
  }

  Future<DateTime?> loadSmsCursor() async {
    final prefs = await _freshPrefs();
    final ms = prefs.getInt(smsCursorMsKey);
    return ms == null || ms <= 0
        ? null
        : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  /// Advances the incremental SMS cursor monotonically ONLY after a durable
  /// ledger commit succeeded.
  Future<void> advanceSmsCursor(DateTime newestMessageTime) async {
    final prefs = await _freshPrefs();
    final existing = prefs.getInt(smsCursorMsKey) ?? 0;
    final next = newestMessageTime.toUtc().millisecondsSinceEpoch;
    if (next > existing) {
      await prefs.setInt(smsCursorMsKey, next);
    }
  }

  Future<void> resetSmsCursor() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(smsCursorMsKey);
  }

  static Future<int> readLedgerRevision() async {
    final prefs = await SharedPreferences.getInstance();
    if (Platform.isAndroid) {
      await prefs.reload();
    }
    return prefs.getInt(ledgerRevisionKey) ?? 0;
  }

  static Future<int> bumpLedgerRevision() async {
    final prefs = await SharedPreferences.getInstance();
    if (Platform.isAndroid) {
      await prefs.reload();
    }
    final next = (prefs.getInt(ledgerRevisionKey) ?? 0) + 1;
    await prefs.setInt(ledgerRevisionKey, next);
    return next;
  }

  Future<void> saveSnapshot(AutoSyncSnapshot snapshot) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(statusKey, snapshot.status.name);
    await prefs.setString(smsStatusKey, snapshot.smsStatus.name);
    await prefs.setString(gmailStatusKey, snapshot.gmailStatus.name);
    await _putTime(prefs, lastSuccessKey, snapshot.lastSuccessAt);
    await _putTime(prefs, lastAttemptKey, snapshot.lastAttemptAt);
    await _putTime(prefs, lastSmsSuccessKey, snapshot.lastSmsSuccessAt);
    await _putTime(prefs, lastSmsAttemptKey, snapshot.lastSmsAttemptAt);
    await _putTime(prefs, lastGmailSuccessKey, snapshot.lastGmailSuccessAt);
    await _putTime(prefs, lastGmailAttemptKey, snapshot.lastGmailAttemptAt);
    await _putStringOrRemove(prefs, smsErrorKey, snapshot.smsError);
    await _putStringOrRemove(prefs, gmailErrorKey, snapshot.gmailError);
    await prefs.setInt(smsImportedKey, snapshot.lastSmsImported);
    await prefs.setInt(smsDuplicatesKey, snapshot.lastSmsDuplicates);
    await prefs.setInt(smsAmbiguousKey, snapshot.lastSmsAmbiguous);
    await prefs.setInt(gmailImportedKey, snapshot.lastGmailImported);
    await prefs.setInt(gmailFoundKey, snapshot.lastGmailFound);
    await prefs.setInt(gmailDuplicatesKey, snapshot.lastGmailDuplicates);
    await prefs.setInt(gmailAmbiguousKey, snapshot.lastGmailAmbiguous);
    await prefs.setInt(totalImportedKey, snapshot.totalImported);
    await prefs.setInt(totalDuplicatesKey, snapshot.totalDuplicates);
    await prefs.setInt(totalAmbiguousKey, snapshot.totalAmbiguous);
  }

  static Future<void> _putTime(
    SharedPreferences prefs,
    String key,
    DateTime? value,
  ) async {
    if (value != null) {
      await prefs.setString(key, value.toUtc().toIso8601String());
    }
  }

  static Future<void> _putStringOrRemove(
    SharedPreferences prefs,
    String key,
    String? value,
  ) async {
    if (value != null && value.isNotEmpty) {
      await prefs.setString(key, value);
    } else {
      await prefs.remove(key);
    }
  }

  static DateTime? _parseTime(String? raw) =>
      raw == null || raw.isEmpty ? null : DateTime.tryParse(raw);
}
