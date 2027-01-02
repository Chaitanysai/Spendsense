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
/// Stores preferences only — never SMS text, email bodies, subjects, merchants,
/// amounts, addresses, or OAuth tokens.
@immutable
class AutoSyncConfig {
  final bool enabled;
  final AutoSyncInterval interval;
  final bool smsEnabled;
  final bool gmailEnabled;

  const AutoSyncConfig({
    this.enabled = false,
    this.interval = AutoSyncInterval.defaultEnabled,
    this.smsEnabled = false,
    this.gmailEnabled = false,
  });

  /// Effective schedule interval: [AutoSyncInterval.off] whenever disabled or
  /// when neither source is enabled.
  AutoSyncInterval get effectiveInterval =>
      enabled && interval.isEnabled && (smsEnabled || gmailEnabled)
          ? interval
          : AutoSyncInterval.off;

  bool get hasAnySource => smsEnabled || gmailEnabled;

  AutoSyncConfig copyWith({
    bool? enabled,
    AutoSyncInterval? interval,
    bool? smsEnabled,
    bool? gmailEnabled,
  }) =>
      AutoSyncConfig(
        enabled: enabled ?? this.enabled,
        interval: interval ?? this.interval,
        smsEnabled: smsEnabled ?? this.smsEnabled,
        gmailEnabled: gmailEnabled ?? this.gmailEnabled,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AutoSyncConfig &&
          other.enabled == enabled &&
          other.interval == interval &&
          other.smsEnabled == smsEnabled &&
          other.gmailEnabled == gmailEnabled;

  @override
  int get hashCode => Object.hash(enabled, interval, smsEnabled, gmailEnabled);
}

/// Persisted non-sensitive sync status and timestamps.
@immutable
class AutoSyncSnapshot {
  final AutoSyncStatus status;
  final DateTime? lastSuccessAt;
  final DateTime? lastSmsSuccessAt;
  final DateTime? lastGmailSuccessAt;
  final String? smsError;
  final String? gmailError;
  final int lastSmsImported;
  final int lastGmailImported;
  final int lastGmailFound;

  const AutoSyncSnapshot({
    this.status = AutoSyncStatus.idle,
    this.lastSuccessAt,
    this.lastSmsSuccessAt,
    this.lastGmailSuccessAt,
    this.smsError,
    this.gmailError,
    this.lastSmsImported = 0,
    this.lastGmailImported = 0,
    this.lastGmailFound = 0,
  });

  AutoSyncSnapshot copyWith({
    AutoSyncStatus? status,
    DateTime? lastSuccessAt,
    DateTime? lastSmsSuccessAt,
    DateTime? lastGmailSuccessAt,
    String? smsError,
    bool clearSmsError = false,
    String? gmailError,
    bool clearGmailError = false,
    int? lastSmsImported,
    int? lastGmailImported,
    int? lastGmailFound,
  }) =>
      AutoSyncSnapshot(
        status: status ?? this.status,
        lastSuccessAt: lastSuccessAt ?? this.lastSuccessAt,
        lastSmsSuccessAt: lastSmsSuccessAt ?? this.lastSmsSuccessAt,
        lastGmailSuccessAt: lastGmailSuccessAt ?? this.lastGmailSuccessAt,
        smsError: clearSmsError ? null : (smsError ?? this.smsError),
        gmailError: clearGmailError ? null : (gmailError ?? this.gmailError),
        lastSmsImported: lastSmsImported ?? this.lastSmsImported,
        lastGmailImported: lastGmailImported ?? this.lastGmailImported,
        lastGmailFound: lastGmailFound ?? this.lastGmailFound,
      );
}

/// Persistence layer for [AutoSyncConfig] and [AutoSyncSnapshot].
///
/// Only non-sensitive preference keys and sanitized status strings are stored.
/// Also tracks an [inProgressKey] marker so a process kill mid-sync is
/// detected and surfaced as [AutoSyncStatus.interrupted] on the next launch
/// rather than quietly appearing up to date.
class AutoSyncStore {
  static const enabledKey = 'auto_sync_enabled_v1';
  static const intervalMinutesKey = 'auto_sync_interval_minutes_v1';
  static const smsEnabledKey = 'auto_sync_sms_enabled_v1';
  static const gmailEnabledKey = 'auto_sync_gmail_enabled_v1';

  static const lastSuccessKey = 'auto_sync_last_success_v1';
  static const lastSmsSuccessKey = 'auto_sync_last_sms_success_v1';
  static const lastGmailSuccessKey = 'auto_sync_last_gmail_success_v1';
  static const statusKey = 'auto_sync_last_status_v1';
  static const smsErrorKey = 'auto_sync_last_error_sms_v1';
  static const gmailErrorKey = 'auto_sync_last_error_gmail_v1';
  static const smsImportedKey = 'auto_sync_last_sms_imported_v1';
  static const gmailImportedKey = 'auto_sync_last_gmail_imported_v1';
  static const gmailFoundKey = 'auto_sync_last_gmail_found_v1';
  static const inProgressKey = 'auto_sync_in_progress_v1';

  Future<AutoSyncConfig> loadConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool(enabledKey) ?? false;
    final storedMinutes = prefs.getInt(intervalMinutesKey);
    final parsed = AutoSyncInterval.fromMinutes(storedMinutes);
    // Keep 1 hour as the stored default whenever automatic sync is enabled or
    // has not yet been given a non-zero choice.
    final interval =
        parsed.isEnabled ? parsed : AutoSyncInterval.defaultEnabled;
    final smsEnabled = prefs.getBool(smsEnabledKey) ?? false;
    final gmailEnabled = prefs.getBool(gmailEnabledKey) ?? false;
    return AutoSyncConfig(
      enabled: enabled && (storedMinutes == null || parsed.isEnabled),
      interval: interval,
      smsEnabled: smsEnabled,
      gmailEnabled: gmailEnabled,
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
      prefs.setBool(gmailEnabledKey, config.gmailEnabled),
    ]);
  }

  /// Loads persisted sync status and detects an interrupted prior run.
  Future<(AutoSyncSnapshot, bool wasInterrupted)> loadSnapshot() async {
    final prefs = await SharedPreferences.getInstance();
    final wasInterrupted = prefs.getBool(inProgressKey) ?? false;
    final rawStatus = AutoSyncStatus.fromName(prefs.getString(statusKey));
    final snapshot = AutoSyncSnapshot(
      status: wasInterrupted ? AutoSyncStatus.interrupted : rawStatus,
      lastSuccessAt: _parseTime(prefs.getString(lastSuccessKey)),
      lastSmsSuccessAt: _parseTime(prefs.getString(lastSmsSuccessKey)),
      lastGmailSuccessAt: _parseTime(prefs.getString(lastGmailSuccessKey)),
      smsError: prefs.getString(smsErrorKey),
      gmailError: prefs.getString(gmailErrorKey),
      lastSmsImported: prefs.getInt(smsImportedKey) ?? 0,
      lastGmailImported: prefs.getInt(gmailImportedKey) ?? 0,
      lastGmailFound: prefs.getInt(gmailFoundKey) ?? 0,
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

  Future<void> saveSnapshot(AutoSyncSnapshot snapshot) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(statusKey, snapshot.status.name);
    if (snapshot.lastSuccessAt != null) {
      await prefs.setString(
        lastSuccessKey,
        snapshot.lastSuccessAt!.toUtc().toIso8601String(),
      );
    }
    if (snapshot.lastSmsSuccessAt != null) {
      await prefs.setString(
        lastSmsSuccessKey,
        snapshot.lastSmsSuccessAt!.toUtc().toIso8601String(),
      );
    }
    if (snapshot.lastGmailSuccessAt != null) {
      await prefs.setString(
        lastGmailSuccessKey,
        snapshot.lastGmailSuccessAt!.toUtc().toIso8601String(),
      );
    }
    if (snapshot.smsError != null && snapshot.smsError!.isNotEmpty) {
      await prefs.setString(smsErrorKey, snapshot.smsError!);
    } else {
      await prefs.remove(smsErrorKey);
    }
    if (snapshot.gmailError != null && snapshot.gmailError!.isNotEmpty) {
      await prefs.setString(gmailErrorKey, snapshot.gmailError!);
    } else {
      await prefs.remove(gmailErrorKey);
    }
    await prefs.setInt(smsImportedKey, snapshot.lastSmsImported);
    await prefs.setInt(gmailImportedKey, snapshot.lastGmailImported);
    await prefs.setInt(gmailFoundKey, snapshot.lastGmailFound);
  }

  static DateTime? _parseTime(String? raw) =>
      raw == null || raw.isEmpty ? null : DateTime.tryParse(raw);
}
