import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';

/// Cross-engine / cross-process mutex protecting the single-writer encrypted
/// SharedPreferences ledger and sync metadata.
///
/// Within a single Dart isolate, an async chain prevents re-entrancy (which
/// avoids self-deadlocks before touching platform channels). Across separate
/// Flutter engines (foreground UI + headless Android WorkManager worker) and
/// separate OS processes, [PlatformLedgerLock] delegates to Kotlin
/// `SyncFileLock`, which combines a thread-safe `Semaphore(1)` and a kernel
/// `FileChannel.lock()` on `<filesDir>/spendsense_ledger.lock`.
abstract interface class LedgerLock {
  Future<T> run<T>(Future<T> Function() action);
}

/// In-memory async mutex for unit tests and non-Android hosts.
class InMemoryLedgerLock implements LedgerLock {
  Future<void> _tail = Future<void>.value();

  @override
  Future<T> run<T>(Future<T> Function() action) {
    final prev = _tail;
    final done = prev.then((_) => action());
    _tail = done.then((_) {}, onError: (_) {});
    return done;
  }
}

/// Production lock combining an in-isolate async queue with the native Android
/// cross-engine / cross-process `spendsense/sync_lock` channel.
class PlatformLedgerLock implements LedgerLock {
  PlatformLedgerLock({
    MethodChannel? channel,
  }) : _channel = channel ?? const MethodChannel(_channelName);

  static const _channelName = 'spendsense/sync_lock';
  static final PlatformLedgerLock shared = PlatformLedgerLock();

  final MethodChannel _channel;
  final InMemoryLedgerLock _isolateLock = InMemoryLedgerLock();

  @override
  Future<T> run<T>(Future<T> Function() action) {
    // Only Android hosts expose the native FileChannel.lock() channel.
    // Linux/desktop hosts and Dart unit tests stay serialized via the
    // in-isolate mutex with zero extra async wrapper or platform channel hop.
    if (!Platform.isAndroid) {
      return _isolateLock.run(action);
    }
    return _isolateLock.run(() async {
      String? token;
      try {
        token = await _channel.invokeMethod<String>('acquire');
      } on MissingPluginException {
        // Non-Android hosts and widget tests have no native lock plugin; the
        // in-isolate mutex still serializes concurrent Dart callers.
        token = null;
      } catch (_) {
        // Fail closed when the native cross-process lock explicitly errors
        // rather than proceeding unlocked against the encrypted ledger.
        rethrow;
      }

      try {
        return await action();
      } finally {
        if (token != null) {
          try {
            await _channel.invokeMethod<void>('release', {'token': token});
          } catch (_) {
            // Releasing failed; process exit or next channel check clears the
            // OS file lock. Never mask the caller's original result/error.
          }
        }
      }
    });
  }
}
