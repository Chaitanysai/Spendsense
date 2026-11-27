import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'contact_models.dart';

/// Outcome of asking for READ_CONTACTS.
enum ContactsPermission { granted, denied, permanentlyDenied }

/// Seam over `permission_handler` so tests never touch the real plugin.
abstract class ContactsPermissionGateway {
  Future<ContactsPermission> status();
  Future<ContactsPermission> request();
  Future<void> openSettings();
}

class PermissionHandlerContactsGateway implements ContactsPermissionGateway {
  const PermissionHandlerContactsGateway();

  static ContactsPermission _map(PermissionStatus s) {
    if (s.isGranted || s.isLimited) return ContactsPermission.granted;
    if (s.isPermanentlyDenied || s.isRestricted) {
      return ContactsPermission.permanentlyDenied;
    }
    return ContactsPermission.denied;
  }

  @override
  Future<ContactsPermission> status() async =>
      _map(await Permission.contacts.status);

  @override
  Future<ContactsPermission> request() async =>
      _map(await Permission.contacts.request());

  @override
  Future<void> openSettings() async {
    await openAppSettings();
  }
}

/// On-demand contact lookup over the dedicated `spendsense/contacts` channel.
///
/// Privacy rules enforced here:
///  - Permission is requested only inside [search], i.e. when the user starts
///    a recipient lookup. Nothing runs at startup.
///  - Only a name query goes to Android, and only matches come back. There is
///    no "list all contacts" call.
///  - Results live in memory for the caller; nothing is persisted, uploaded,
///    sent to the assistant, or logged.
class ContactsBridge {
  ContactsBridge({
    MethodChannel? channel,
    ContactsPermissionGateway? permissions,
  })  : _channel = channel ?? const MethodChannel(channelName),
        _permissions =
            permissions ?? const PermissionHandlerContactsGateway();

  static const String channelName = 'spendsense/contacts';

  final MethodChannel _channel;
  final ContactsPermissionGateway _permissions;

  /// Opens the system settings page for the app, for the permanently-denied
  /// case. The caller decides whether to offer it.
  Future<void> openSettings() => _permissions.openSettings();

  /// Letters, marks, spaces and `. ' -` only. No digits, so a query can never
  /// act as a phone-number filter or carry LIKE wildcards.
  static final RegExp _queryShape =
      RegExp(r"^\p{L}[\p{L}\p{M}\s.'\-]*$", unicode: true);

  static String? _cleanQuery(String raw) {
    final q = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (q.isEmpty || q.length > maxContactQueryLength) return null;
    return _queryShape.hasMatch(q) ? q : null;
  }

  Future<ContactLookupResult> search(
    String name, {
    ContactLookupCancelToken? cancel,
  }) async {
    final query = _cleanQuery(name);
    if (query == null) {
      return const ContactLookupResult(ContactLookupStatus.invalidQuery);
    }
    if (cancel?.isCancelled ?? false) {
      return const ContactLookupResult(ContactLookupStatus.cancelled);
    }

    try {
      var permission = await _permissions.status();
      if (permission == ContactsPermission.denied) {
        permission = await _permissions.request();
      }
      if (permission == ContactsPermission.permanentlyDenied) {
        return const ContactLookupResult(
            ContactLookupStatus.permissionPermanentlyDenied);
      }
      if (permission != ContactsPermission.granted) {
        return const ContactLookupResult(ContactLookupStatus.permissionDenied);
      }
      if (cancel?.isCancelled ?? false) {
        return const ContactLookupResult(ContactLookupStatus.cancelled);
      }

      final raw = await _channel.invokeMethod<Object?>('searchContacts', {
        'query': query,
        'maxResults': maxContactResults,
        'maxPhones': maxPhonesPerContact,
      });
      // Drop whatever arrives after the caller walked away.
      if (cancel?.isCancelled ?? false) {
        return const ContactLookupResult(ContactLookupStatus.cancelled);
      }
      return _parse(raw);
    } on MissingPluginException {
      return const ContactLookupResult(ContactLookupStatus.unavailable);
    } on PlatformException catch (e) {
      switch (e.code) {
        case 'permission_denied':
          return const ContactLookupResult(
              ContactLookupStatus.permissionDenied);
        case 'cancelled':
          return const ContactLookupResult(ContactLookupStatus.cancelled);
        default:
          // The message is deliberately dropped: it could carry contact data.
          return const ContactLookupResult(ContactLookupStatus.error);
      }
    } catch (_) {
      return const ContactLookupResult(ContactLookupStatus.error);
    }
  }

  static ContactLookupResult _parse(Object? raw) {
    if (raw is! List) {
      return const ContactLookupResult(ContactLookupStatus.error);
    }
    final contacts = <ContactMatch>[];
    var skipped = 0;
    for (final item in raw) {
      final match = _parseContact(item);
      if (match == null) {
        skipped++;
      } else if (contacts.length < maxContactResults) {
        contacts.add(match);
      }
    }
    if (contacts.isEmpty) {
      return ContactLookupResult(ContactLookupStatus.noMatch,
          skippedCount: skipped);
    }
    return ContactLookupResult(ContactLookupStatus.found,
        contacts: List.unmodifiable(contacts), skippedCount: skipped);
  }

  static ContactMatch? _parseContact(Object? item) {
    if (item is! Map) return null;
    final id = item['id'];
    final name = item['name'];
    final phones = item['phones'];
    if (id is! String || id.trim().isEmpty) return null;
    if (name is! String || name.trim().isEmpty) return null;
    if (phones is! List) return null;

    final seen = <String>{};
    final out = <ContactPhone>[];
    for (final p in phones) {
      if (p is! Map) continue;
      final number = p['number'];
      if (number is! String) continue;
      final normalized = normalizePhoneNumber(number);
      if (normalized == null || !seen.add(normalized)) continue;
      final label = p['label'];
      out.add(ContactPhone(
        number: normalized,
        label: label is String && label.trim().isNotEmpty
            ? label.trim()
            : 'other',
      ));
      if (out.length >= maxPhonesPerContact) break;
    }
    if (out.isEmpty) return null;
    return ContactMatch(
      id: id.trim(),
      displayName: name.trim().replaceAll(RegExp(r'\s+'), ' '),
      phones: List.unmodifiable(out),
    );
  }
}
