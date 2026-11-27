import 'package:flutter/services.dart';

import 'upi_result_classifier.dart';

/// A UPI app that answered the `listUpiApps` query.
class UpiApp {
  const UpiApp({required this.package, required this.label});

  final String package;
  final String label;
}

/// What came back from one launch attempt.
///
/// [launched] is false only when no app could be started; the raw Android
/// result fields are carried through untouched so classification stays in
/// [UpiResultClassifier]. Nothing here proves a payment happened.
class UpiLaunchResult {
  const UpiLaunchResult({
    required this.launched,
    this.errorCode,
    this.resultCode,
    this.response,
    this.status,
    this.txnRef,
    this.responseCode,
  });

  final bool launched;

  /// One of the safe codes in [UpiIntentBridge.knownErrors], or null when the
  /// app was started.
  final String? errorCode;

  final int? resultCode;
  final String? response;
  final String? status;
  final String? txnRef;
  final String? responseCode;

  bool get failed => errorCode != null;

  /// Short, user-safe text for [errorCode]. Never the raw platform message,
  /// which can vary per device and vendor.
  String get errorText => switch (errorCode) {
        'invalid_uri' => 'The payment link was rejected by this device.',
        'no_app' => 'No UPI app is installed to handle this payment.',
        'package_not_allowed' =>
          'The chosen UPI app is not allowed on this device.',
        'unavailable' => 'UPI launch is not available on this device.',
        _ => 'The UPI app could not be opened.',
      };

  /// The classifier's view of this result.
  UpiLaunchOutcome toOutcome() => UpiLaunchOutcome(
        launched: launched,
        resultCode: resultCode,
        response: response,
        status: status,
        txnRef: txnRef,
        responseCode: responseCode,
      );
}

/// Bridge to the `spendsense/upi` Android channel.
///
/// The URI is built by [UpiPaymentRequest]; this class only carries it across
/// and maps the answer. It never decides whether a payment succeeded.
class UpiIntentBridge {
  UpiIntentBridge({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'spendsense/upi';

  /// Every error code surfaced to the app, plus [unavailable] for a missing
  /// platform implementation.
  static const Set<String> knownErrors = {
    'invalid_uri',
    'no_app',
    'package_not_allowed',
    'launch_failed',
    'unavailable',
  };

  final MethodChannel _channel;

  /// Installed apps that can take a `upi://pay` intent. Returns an empty list
  /// rather than throwing: nothing here is essential to preparation.
  Future<List<UpiApp>> listUpiApps() async {
    try {
      final raw = await _channel.invokeMethod<Object?>('listUpiApps');
      if (raw is! List) return const [];
      final apps = <UpiApp>[];
      for (final item in raw) {
        if (item is! Map) continue;
        final package = item['package'];
        final label = item['label'];
        if (package is! String || package.trim().isEmpty) continue;
        apps.add(UpiApp(
          package: package.trim(),
          label: label is String && label.trim().isNotEmpty
              ? label.trim()
              : package.trim(),
        ));
      }
      return List.unmodifiable(apps);
    } catch (_) {
      return const [];
    }
  }

  /// Starts [uri] in the chooser, or in [package] when one is given. Never
  /// throws: every failure becomes a result with a safe [UpiLaunchResult.errorCode].
  Future<UpiLaunchResult> launchPayment({
    required String uri,
    String? package,
  }) async {
    final chosen = package?.trim();
    try {
      final raw = await _channel.invokeMethod<Object?>('launchPayment', {
        'uri': uri,
        if (chosen != null && chosen.isNotEmpty) 'package': chosen,
      });
      return _parse(raw);
    } on PlatformException catch (e) {
      return UpiLaunchResult(launched: false, errorCode: _mapCode(e.code));
    } on MissingPluginException {
      return const UpiLaunchResult(launched: false, errorCode: 'unavailable');
    } catch (_) {
      return const UpiLaunchResult(launched: false, errorCode: 'launch_failed');
    }
  }

  static String _mapCode(String? code) =>
      code != null && knownErrors.contains(code) ? code : 'launch_failed';

  static UpiLaunchResult _parse(Object? raw) {
    if (raw is! Map) {
      return const UpiLaunchResult(launched: false, errorCode: 'launch_failed');
    }
    final launched = raw['launched'] == true;
    final code = raw['errorCode'];
    final resultCode = raw['resultCode'];
    final responseCode = raw['responseCode'];
    final result = UpiLaunchResult(
      launched: launched,
      errorCode: launched ? null : _mapCode(code is String ? code : null),
      resultCode: resultCode is int ? resultCode : null,
      response: raw['response'] is String ? raw['response'] as String : null,
      status: raw['status'] is String ? raw['status'] as String : null,
      txnRef: raw['txnRef'] is String ? raw['txnRef'] as String : null,
      responseCode: responseCode is String ? responseCode : null,
    );
    return result;
  }
}
