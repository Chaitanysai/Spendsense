import 'package:flutter/foundation.dart';
import 'package:flutter_sms_inbox/flutter_sms_inbox.dart';
import 'package:permission_handler/permission_handler.dart';

class SmsMessageModel {
  final String id;
  final String body;
  final DateTime date;

  SmsMessageModel({
    required this.id,
    required this.body,
    required this.date,
  });
}

/// One SMS inbox read together with whether the query ceiling cut off older
/// messages that are still inside the requested date/cursor window.
class SmsFetchBatch {
  final List<SmsMessageModel> messages;
  final bool truncated;

  const SmsFetchBatch({
    required this.messages,
    required this.truncated,
  });
}

class SmsService {
  static const int incrementalCount = 150;
  static const int maxScanCount = 800;

  /// The permission check, request, settings opener, and inbox reader are
  /// injectable so denial, revocation, and ceiling-truncation flows can be
  /// tested without a device.
  SmsService({
    Future<PermissionStatus> Function()? checkSmsPermission,
    Future<PermissionStatus> Function()? requestSmsPermission,
    Future<bool> Function()? openSettings,
    Future<List<SmsMessage>> Function({required int count})? queryInbox,
  })  : _checkSmsPermission =
            checkSmsPermission ?? (() => Permission.sms.status),
        _requestSmsPermission =
            requestSmsPermission ?? (() => Permission.sms.request()),
        _openSettings = openSettings ?? openAppSettings,
        _queryInbox = queryInbox;

  final SmsQuery _query = SmsQuery();
  final Future<PermissionStatus> Function() _checkSmsPermission;
  final Future<PermissionStatus> Function() _requestSmsPermission;
  final Future<bool> Function() _openSettings;
  final Future<List<SmsMessage>> Function({required int count})? _queryInbox;

  Future<List<SmsMessage>> _readInbox(int count) {
    final override = _queryInbox;
    if (override != null) return override(count: count);
    return _query.querySms(kinds: [SmsQueryKind.inbox], count: count);
  }

  /// Checks whether SMS permission is currently granted without showing any
  /// system prompt or opening settings. Used by automatic syncs.
  Future<bool> hasPermission() async {
    final status = await _checkSmsPermission();
    return status.isGranted;
  }

  /// Requests SMS permission and reports whether it is granted.
  ///
  /// Android's system settings are opened for a permanently denied permission
  /// only when [openSettingsIfBlocked] is true, i.e. the user just asked for a
  /// sync. Background syncs (the Activity tab syncs on launch and on every
  /// return to the tab) must never throw the user out of the app.
  Future<bool> requestPermissions({bool openSettingsIfBlocked = false}) async {
    final status = await _requestSmsPermission();

    if (status.isGranted) return true;

    if (status.isPermanentlyDenied && openSettingsIfBlocked) {
      await _openSettings();
    }

    return false;
  }

  // 📩 Fetch SMS from inbox
  //
  // Uses an incremental cursor window when [since] is supplied (1-day overlap
  // to absorb timezone/clock skew) and caps the query count so scheduled syncs
  // avoid scanning the full SMS history every tick. Errors propagate so a
  // failed inbox query is never mistaken for a successful empty scan.
  Future<List<SmsMessageModel>> fetchTransactionSms({
    DateTime? fromDate,
    DateTime? since,
    int? count,
  }) async {
    final batch = await fetchTransactionSmsBatch(
      fromDate: fromDate,
      since: since,
      count: count,
    );
    return batch.messages;
  }

  /// Fetches transaction SMS plus a [SmsFetchBatch.truncated] flag so callers
  /// never advance the incremental cursor past unprocessed messages when the
  /// inbox query ceiling is filled inside the active window.
  Future<SmsFetchBatch> fetchTransactionSmsBatch({
    DateTime? fromDate,
    DateTime? since,
    int? count,
  }) async {
    try {
      final normalizedFromDate = fromDate == null
          ? null
          : DateTime(fromDate.year, fromDate.month, fromDate.day);
      final overlapSince = since?.subtract(const Duration(days: 1));
      var effectiveCount =
          count ?? (since != null ? incrementalCount : maxScanCount);
      var raw = await _readInbox(effectiveCount);

      bool oldestStillInWindow(List<SmsMessage> list) {
        if (list.isEmpty) return false;
        final oldest = list
            .map((m) => _safeDate(m.date))
            .reduce((a, b) => a.isBefore(b) ? a : b);
        if (overlapSince != null) {
          return !oldest.isBefore(overlapSince);
        }
        if (normalizedFromDate != null) {
          final oldestDay = DateTime(oldest.year, oldest.month, oldest.day);
          return !oldestDay.isBefore(normalizedFromDate);
        }
        return true;
      }

      // If an incremental query filled its 150-message cap and the oldest
      // returned SMS is still inside the cursor window, expand once to 800.
      if (count == null &&
          overlapSince != null &&
          effectiveCount < maxScanCount &&
          raw.length >= effectiveCount &&
          oldestStillInWindow(raw)) {
        effectiveCount = maxScanCount;
        raw = await _readInbox(effectiveCount);
      }

      final truncated =
          raw.length >= effectiveCount && oldestStillInWindow(raw);

      final filtered = raw.map((msg) {
        // ─── FIX: msg.date from flutter_sms_inbox is DateTime?, NOT int ───
        // The previous `msg.date is int` check was always false, causing
        // every transaction to use DateTime.now() instead of the real date.
        final DateTime resolvedDate = _safeDate(msg.date);

        return SmsMessageModel(
          id: msg.id?.toString() ?? "",
          body: msg.body ?? "",
          date: resolvedDate,
        );
      }).where((msg) {
        if (normalizedFromDate != null) {
          final smsDay = DateTime(msg.date.year, msg.date.month, msg.date.day);
          if (smsDay.isBefore(normalizedFromDate)) return false;
        }
        if (overlapSince != null && msg.date.isBefore(overlapSince)) {
          return false;
        }
        return true;
      }).toList();

      return SmsFetchBatch(messages: filtered, truncated: truncated);
    } catch (e) {
      // Type only: platform error text could reference message metadata.
      debugPrint("❌ SMS fetch error: ${e.runtimeType}");
      rethrow;
    }
  }

  /// Safely resolves an SMS date from flutter_sms_inbox.
  ///
  /// flutter_sms_inbox exposes [SmsMessage.date] as [DateTime?].
  /// It can also sometimes surface as a raw millisecond int on older
  /// plugin versions — handle both cases defensively.
  DateTime _safeDate(dynamic raw) {
    if (raw == null) return DateTime.now();

    // Modern plugin versions return DateTime directly
    if (raw is DateTime) return raw;

    // Older / edge cases may return a millisecond epoch int
    if (raw is int) {
      // Sanity-check: epoch ms for year 2000 = 946684800000
      // Anything smaller is likely seconds, not milliseconds
      if (raw > 946684800000) {
        return DateTime.fromMillisecondsSinceEpoch(raw);
      } else if (raw > 946684800) {
        // Looks like epoch seconds — convert
        return DateTime.fromMillisecondsSinceEpoch(raw * 1000);
      }
    }

    // String fallback (some OEM ROMs serialize as ISO string)
    if (raw is String) {
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) return parsed;
    }

    return DateTime.now();
  }
}
