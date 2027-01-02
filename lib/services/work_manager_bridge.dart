import 'dart:io' show Platform;

import 'package:flutter/services.dart';

import 'auto_sync_settings.dart';

/// Platform abstraction for scheduling/cancelling native Android WorkManager
/// periodic jobs without introducing duplicate workers, exact alarms, or a
/// persistent foreground service.
abstract interface class BackgroundWorkScheduler {
  Future<void> syncSchedule(AutoSyncConfig config, {bool replace = false});
  Future<void> cancelSource(String source);
  Future<void> cancelAll();
  Future<DateTime?> nextApproximateRun(String source);
}

class NoopBackgroundWorkScheduler implements BackgroundWorkScheduler {
  const NoopBackgroundWorkScheduler();

  @override
  Future<void> syncSchedule(AutoSyncConfig config,
      {bool replace = false}) async {}

  @override
  Future<void> cancelSource(String source) async {}

  @override
  Future<void> cancelAll() async {}

  @override
  Future<DateTime?> nextApproximateRun(String source) async => null;
}

class AndroidWorkManagerBridge implements BackgroundWorkScheduler {
  AndroidWorkManagerBridge({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(_channelName);

  static const _channelName = 'spendsense/auto_sync';
  static final AndroidWorkManagerBridge shared = AndroidWorkManagerBridge();

  final MethodChannel _channel;

  void setForegroundHandler(
    Future<String> Function(String source) onRunSource,
    Future<void> Function() onBackgroundLedgerUpdated,
  ) {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'runSourceFromWorker':
          final source = call.arguments is Map
              ? (call.arguments as Map)['source'] as String?
              : null;
          if (source == null || (source != 'sms' && source != 'gmail')) {
            return 'failed';
          }
          return onRunSource(source);
        case 'onBackgroundLedgerUpdated':
          await onBackgroundLedgerUpdated();
          return null;
        default:
          return null;
      }
    });
  }

  @override
  Future<void> syncSchedule(
    AutoSyncConfig config, {
    bool replace = false,
  }) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('syncSchedule', {
        'smsMinutes': config.effectiveSmsInterval.minutes,
        'gmailMinutes': config.effectiveGmailInterval.minutes,
        'replace': replace,
      });
    } on MissingPluginException {
      // Non-Android hosts and widget tests skip native WorkManager safely.
    } catch (_) {
      // Keep foreground sync usable even if OEM restricts scheduling queries.
    }
  }

  @override
  Future<void> cancelSource(String source) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('cancelSource', {'source': source});
    } on MissingPluginException {
      // Ignore on non-Android hosts.
    } catch (_) {
      // Best-effort cancellation; background worker also re-checks prefs.
    }
  }

  @override
  Future<void> cancelAll() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('cancelAll');
    } on MissingPluginException {
      // Ignore on non-Android hosts.
    } catch (_) {
      // Best-effort cancellation; background worker also re-checks prefs.
    }
  }

  @override
  Future<DateTime?> nextApproximateRun(String source) async {
    if (!Platform.isAndroid) return null;
    try {
      final ms = await _channel.invokeMethod<int>(
        'getNextScheduleTimeMs',
        {'source': source},
      );
      if (ms == null || ms <= 0) return null;
      return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }
}
