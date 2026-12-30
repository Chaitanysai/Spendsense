import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:spendsense/config/update_config.dart';
import 'package:spendsense/models/update_manifest.dart';
import 'package:spendsense/providers/update_provider.dart';
import 'package:spendsense/screens/update_screen.dart';
import 'package:spendsense/services/update_platform.dart';
import 'package:spendsense/services/update_service.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';
import 'package:spendsense/widgets/home_update_banner.dart';

const _appId = 'com.example.spendsense';
const _cert =
    '42c8f8765597ae0fd7c430346d1778d6f13557349577321cc8a1e798cb20d367';

final _config = UpdateConfig(
  manifestUri: Uri.parse('https://updates.example.com/manifest.json'),
  appId: _appId,
  pinnedCertSha256: _cert,
  approvedHosts: const {'updates.example.com'},
  downloadTimeout: const Duration(seconds: 2),
);

UpdateManifest _makeManifest({
  String version = '2.3.1',
  int build = 58,
  String min = '2.0.28',
  required String sha,
  List<String> notes = const ['Fixes OTA download progress and nav polish.'],
}) =>
    UpdateManifest(
      schemaVersion: 1,
      appId: _appId,
      latest: AppVersion.tryParse(version, buildNumber: build)!,
      minimum: AppVersion.tryParse(min, buildNumber: 0)!,
      downloadUrl: Uri.parse(
        'https://updates.example.com/releases/spendsense-$version+$build.apk',
      ),
      releaseNotes: notes,
      sha256: sha,
      signingCertSha256: _cert,
      publishedAt: DateTime.utc(2026, 12, 30, 10, 0),
    );

class _FakePlatform implements UpdatePlatform {
  ApkInfo? info;
  _FakePlatform({
    this.info = const ApkInfo(packageName: _appId, signerSha256: _cert),
  });
  @override
  Future<ApkInfo?> inspectApk(String apkPath) async => info;
  @override
  Future<bool> canRequestPackageInstalls() async => true;
  @override
  Future<void> openInstallPermissionSettings() async {}
  @override
  Future<void> installApk(String apkPath) async {}
}

class _CustomResponseClient extends http.BaseClient {
  final List<List<int>> chunks;
  final int? contentLength;
  final Map<String, String> headers;
  final Object? streamError;
  String? seenAcceptEncoding;
  final Completer<void>? holdStream;

  _CustomResponseClient({
    required this.chunks,
    this.contentLength,
    this.headers = const {},
    this.streamError,
    this.holdStream,
  });

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    seenAcceptEncoding = request.headers[HttpHeaders.acceptEncodingHeader];
    final controller = StreamController<List<int>>();
    unawaited(() async {
      for (final c in chunks) {
        if (holdStream != null && !holdStream!.isCompleted) {
          await holdStream!.future;
        }
        controller.add(c);
        await Future<void>.delayed(Duration.zero);
      }
      if (streamError != null) {
        controller.addError(streamError!);
      }
      await controller.close();
    }());
    return http.StreamedResponse(
      controller.stream,
      200,
      contentLength: contentLength,
      headers: headers,
    );
  }
}

class _FakeTransport implements ManifestTransport {
  String body;
  _FakeTransport(this.body);
  @override
  Future<String> get(Uri uri, {required Duration timeout}) async => body;
}

String _manifestJson({
  String version = '2.3.1',
  int build = 58,
  String min = '2.0.28',
}) =>
    '''
{
  "schemaVersion": 1,
  "appId": "$_appId",
  "latestVersion": "$version",
  "latestBuildNumber": $build,
  "minimumSupportedVersion": "$min",
  "downloadUrl": "https://updates.example.com/releases/spendsense-$version+$build.apk",
  "releaseNotes": ["Release note for $version"],
  "sha256": "${'a' * 64}",
  "signingCertSha256": "$_cert"
}
''';

void main() {
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('ui013_ota_test');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
    AppColors.applyPalette(AppPalette.pastel);
  });

  group('OTA-01 progress math and rounding', () {
    test('partial 34 MB and 44.7 MB of 67.3 MB APK show true percentages', () {
      const total = 67278104;
      const p34 = DownloadProgress(receivedBytes: 34000000, totalBytes: total);
      expect(p34.percent, 50);
      expect(p34.fraction, closeTo(34000000 / total, 0.0001));
      expect(DownloadProgress.formatDecimalMb(p34.receivedBytes), '34.0 MB');
      expect(DownloadProgress.formatDecimalMb(total), '67.3 MB');

      const p44 = DownloadProgress(receivedBytes: 44700000, totalBytes: total);
      expect(p44.percent, 66);
      expect(DownloadProgress.formatDecimalMb(p44.receivedBytes), '44.7 MB');
    });

    test('never rounds an incomplete transfer up to 100%', () {
      const total = 67278104;
      const near = DownloadProgress(
        receivedBytes: total - 1024,
        totalBytes: total,
        isComplete: false,
      );
      expect(near.percent, 99);
      expect(near.fraction, lessThan(1.0));

      const exactIncomplete = DownloadProgress(
        receivedBytes: total,
        totalBytes: total,
        isComplete: false,
      );
      expect(exactIncomplete.percent, 99);

      const exactComplete = DownloadProgress(
        receivedBytes: total,
        totalBytes: total,
        isComplete: true,
      );
      expect(exactComplete.percent, 100);
      expect(exactComplete.fraction, 1.0);
    });

    test('unknown or inconsistent length falls back to indeterminate', () {
      const unknown = DownloadProgress(receivedBytes: 12000000);
      expect(unknown.fraction, isNull);
      expect(unknown.percent, isNull);

      const bad = DownloadProgress(
        receivedBytes: 46871347,
        totalBytes: 32802904,
        lengthInconsistent: true,
      );
      expect(bad.fraction, isNull);
      expect(bad.percent, isNull);
    });
  });

  group('OTA-01 UpdateService HTTP & encoding handling', () {
    test('requests Accept-Encoding: identity and tracks exact chunks',
        () async {
      final chunks = [
        List<int>.filled(300, 1),
        <int>[], // empty chunk ignored
        List<int>.filled(400, 2),
        List<int>.filled(300, 3),
      ];
      final all = [for (final c in chunks) ...c];
      final sha = sha256.convert(all).toString();
      final client = _CustomResponseClient(
        chunks: chunks,
        contentLength: all.length,
      );
      final service = UpdateService(
        config: _config,
        platform: _FakePlatform(),
        clientFactory: () => client,
      );

      final events = <DownloadProgress>[];
      var verifyingCalls = 0;
      await service.downloadAndVerify(
        _makeManifest(sha: sha),
        destinationDirectory: tempDir,
        onProgress: events.add,
        onVerifying: () => verifyingCalls++,
      );

      expect(client.seenAcceptEncoding, 'identity');
      expect(events.first.receivedBytes, 0);
      expect(
          events.any((e) => e.receivedBytes == 300 && e.percent == 30), isTrue);
      expect(
          events.any((e) => e.receivedBytes == 700 && e.percent == 70), isTrue);
      expect(events.last.receivedBytes, 1000);
      expect(events.last.isComplete, isTrue);
      expect(events.last.percent, 100);
      expect(verifyingCalls, 1);
    });

    test('ignores compressed Content-Length when server returns gzip',
        () async {
      final bytes = List<int>.generate(2000, (i) => i % 256);
      final sha = sha256.convert(bytes).toString();
      final client = _CustomResponseClient(
        chunks: [bytes.sublist(0, 1000), bytes.sublist(1000)],
        contentLength: 900, // compressed wire size < uncompressed body!
        headers: const {'content-encoding': 'gzip'},
      );
      final service = UpdateService(
        config: _config,
        platform: _FakePlatform(),
        clientFactory: () => client,
      );

      final events = <DownloadProgress>[];
      await service.downloadAndVerify(
        _makeManifest(sha: sha),
        destinationDirectory: tempDir,
        onProgress: events.add,
      );

      expect(events.every((e) => e.isEncoded), isTrue);
      expect(events.every((e) => e.totalBytes == null), isTrue);
      expect(events.every((e) => e.percent == null), isTrue);
      expect(events.last.receivedBytes, 2000);
    });

    test('marks lengthInconsistent when received exceeds expected length',
        () async {
      final bytes = List<int>.generate(1500, (i) => i % 256);
      final sha = sha256.convert(bytes).toString();
      final client = _CustomResponseClient(
        chunks: [bytes.sublist(0, 800), bytes.sublist(800)],
        contentLength: 1000, // inconsistent uncompressed claim
      );
      final service = UpdateService(
        config: _config,
        platform: _FakePlatform(),
        clientFactory: () => client,
      );

      final events = <DownloadProgress>[];
      await service.downloadAndVerify(
        _makeManifest(sha: sha),
        destinationDirectory: tempDir,
        onProgress: events.add,
      );

      expect(events.last.lengthInconsistent, isTrue);
      expect(events.last.percent, isNull);
      expect(events.last.isComplete, isFalse);
    });

    test('marks lengthInconsistent when stream closes shorter than length',
        () async {
      final bytes = List<int>.generate(600, (i) => i % 256);
      final sha = sha256.convert(bytes).toString();
      final client = _CustomResponseClient(
        chunks: [bytes],
        contentLength: 1200, // truncated vs header
      );
      final service = UpdateService(
        config: _config,
        platform: _FakePlatform(),
        clientFactory: () => client,
      );

      final events = <DownloadProgress>[];
      await service.downloadAndVerify(
        _makeManifest(sha: sha),
        destinationDirectory: tempDir,
        onProgress: events.add,
      );

      expect(events.last.lengthInconsistent, isTrue);
      expect(events.last.isComplete, isFalse);
    });
  });

  group('OTA-01 UpdateProvider states, cancellation, retry & verification', () {
    test('transitions connecting -> downloading -> verifying -> readyToInstall',
        () async {
      final bytes = List<int>.generate(1024, (i) => i % 256);
      final sha = sha256.convert(bytes).toString();
      final states = <UpdateUiState>[];
      final provider = UpdateProvider(
        service: UpdateService(
          config: _config,
          platform: _FakePlatform(),
          clientFactory: () => _CustomResponseClient(
            chunks: [bytes.sublist(0, 512), bytes.sublist(512)],
            contentLength: bytes.length,
          ),
        ),
        installedVersionLoader: () async =>
            AppVersion.tryParse('2.3.0', buildNumber: 57)!,
        tempDirectoryLoader: () async => tempDir,
      );
      provider.installed = AppVersion.tryParse('2.3.0', buildNumber: 57)!;
      provider.manifest = _makeManifest(sha: sha);
      provider.state = UpdateUiState.available;
      provider.addListener(() => states.add(provider.state));

      await provider.download();

      expect(states.first, UpdateUiState.connecting);
      expect(states, contains(UpdateUiState.downloading));
      expect(states, contains(UpdateUiState.verifying));
      expect(provider.state, UpdateUiState.readyToInstall);
      expect(provider.canInstall, isTrue);
    });

    test(
        'verification failure never reaches readyToInstall and clears progress',
        () async {
      final bytes = List<int>.generate(512, (i) => i % 256);
      final states = <UpdateUiState>[];
      final provider = UpdateProvider(
        service: UpdateService(
          config: _config,
          platform: _FakePlatform(),
          clientFactory: () => _CustomResponseClient(
            chunks: [bytes],
            contentLength: bytes.length,
          ),
        ),
        installedVersionLoader: () async =>
            AppVersion.tryParse('2.3.0', buildNumber: 57)!,
        tempDirectoryLoader: () async => tempDir,
      );
      provider.manifest = _makeManifest(sha: 'b' * 64);
      provider.state = UpdateUiState.available;
      provider.addListener(() => states.add(provider.state));

      await provider.download();

      expect(states, contains(UpdateUiState.verifying));
      expect(states, isNot(contains(UpdateUiState.readyToInstall)));
      expect(provider.state, UpdateUiState.error);
      expect(provider.progress, isNull);
    });

    test('bad signing certificate and stalled stream clear progress and fail',
        () async {
      final bytes = List<int>.generate(256, (i) => i % 256);
      final sha = sha256.convert(bytes).toString();
      final badSigner = UpdateProvider(
        service: UpdateService(
          config: _config,
          platform: _FakePlatform(
            info: const ApkInfo(packageName: _appId, signerSha256: 'deadbeef'),
          ),
          clientFactory: () => _CustomResponseClient(
            chunks: [bytes],
            contentLength: bytes.length,
          ),
        ),
        installedVersionLoader: () async =>
            AppVersion.tryParse('2.3.0', buildNumber: 57)!,
        tempDirectoryLoader: () async => tempDir,
      );
      badSigner.manifest = _makeManifest(sha: sha);
      badSigner.state = UpdateUiState.available;
      await badSigner.download();
      expect(badSigner.state, UpdateUiState.error);
      expect(badSigner.progress, isNull);

      final stalled = UpdateProvider(
        service: UpdateService(
          config: _config,
          platform: _FakePlatform(),
          clientFactory: () => _CustomResponseClient(
            chunks: [bytes.sublist(0, 64)],
            contentLength: bytes.length,
            streamError: const SocketException('connection dropped'),
          ),
        ),
        installedVersionLoader: () async =>
            AppVersion.tryParse('2.3.0', buildNumber: 57)!,
        tempDirectoryLoader: () async => tempDir,
      );
      stalled.manifest = _makeManifest(sha: sha);
      stalled.state = UpdateUiState.available;
      await stalled.download();
      expect(stalled.state, UpdateUiState.error);
      expect(stalled.progress, isNull);
    });

    test('cancellation enters cancelled state and retry succeeds cleanly',
        () async {
      final bytes = List<int>.generate(1024, (i) => i % 256);
      final sha = sha256.convert(bytes).toString();
      final hold = Completer<void>();
      var attempt = 0;

      final provider = UpdateProvider(
        service: UpdateService(
          config: _config,
          platform: _FakePlatform(),
          clientFactory: () {
            attempt++;
            if (attempt == 1) {
              return _CustomResponseClient(
                chunks: [bytes],
                contentLength: bytes.length,
                holdStream: hold,
              );
            }
            return _CustomResponseClient(
              chunks: [bytes],
              contentLength: bytes.length,
            );
          },
        ),
        installedVersionLoader: () async =>
            AppVersion.tryParse('2.3.0', buildNumber: 57)!,
        tempDirectoryLoader: () async => tempDir,
      );
      provider.manifest = _makeManifest(sha: sha);
      provider.state = UpdateUiState.available;

      final first = provider.download();
      await Future<void>.delayed(Duration.zero);
      provider.cancelDownload();
      hold.complete();
      await first;

      expect(provider.state, UpdateUiState.cancelled);
      expect(provider.progress, isNull);

      await provider.download();
      expect(provider.state, UpdateUiState.readyToInstall);
    });

    testWidgets('UpdateScreen renders exact percent and received / total MB',
        (tester) async {
      final provider = UpdateProvider(
        service: UpdateService(
          config: _config,
          platform: _FakePlatform(),
          clientFactory: http.Client.new,
        ),
      );
      provider.installed = AppVersion.tryParse('2.2.0', buildNumber: 56)!;
      provider.manifest = _makeManifest(sha: 'a' * 64);
      provider.state = UpdateUiState.downloading;
      provider.progress = const DownloadProgress(
        receivedBytes: 44400000,
        totalBytes: 67278104,
      );

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: const MaterialApp(home: UpdateScreen()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('65%'), findsOneWidget);
      expect(find.text('44.4 MB / 67.3 MB'), findsOneWidget);
      expect(find.text('Cancel download'), findsOneWidget);
    });
  });

  group('OTA-02 HomeUpdateBanner lifecycle and dismissal', () {
    testWidgets(
        'shows optional update, dismisses, and reappears for newer build',
        (tester) async {
      final transport =
          _FakeTransport(_manifestJson(version: '2.3.1', build: 58));
      final provider = UpdateProvider(
        service: UpdateService(
          config: _config,
          transport: transport,
          platform: _FakePlatform(),
          clientFactory: http.Client.new,
        ),
        installedVersionLoader: () async =>
            AppVersion.tryParse('2.3.0', buildNumber: 57)!,
      );
      await provider.init();

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: const MaterialApp(
            home: Scaffold(body: HomeUpdateBanner()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byKey(const Key('home-update-banner')), findsOneWidget);
      expect(find.text('Update available · v2.3.1'), findsOneWidget);

      await tester.tap(find.byKey(const Key('home-update-dismiss')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(provider.isBannerDismissed, isTrue);
      expect(provider.showHomeBanner, isFalse);

      // Newer version must reappear automatically.
      transport.body = _manifestJson(version: '2.3.2', build: 59);
      await provider.check();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(provider.isBannerDismissed, isFalse);
      expect(provider.showHomeBanner, isTrue);
      expect(find.text('Update available · v2.3.2'), findsOneWidget);

      // Up-to-date removes banner and clears persisted dismissal.
      provider.installed = AppVersion.tryParse('2.3.2', buildNumber: 59)!;
      await provider.check();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(provider.showHomeBanner, isFalse);
    });

    testWidgets('required update cannot be dismissed', (tester) async {
      final provider = UpdateProvider(
        service: UpdateService(
          config: _config,
          transport: _FakeTransport(
            _manifestJson(version: '2.4.0', build: 60, min: '2.4.0'),
          ),
          platform: _FakePlatform(),
          clientFactory: http.Client.new,
        ),
        installedVersionLoader: () async =>
            AppVersion.tryParse('2.3.0', buildNumber: 57)!,
      );
      await provider.init();

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: const MaterialApp(
            home: Scaffold(body: HomeUpdateBanner()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Update required'), findsOneWidget);
      expect(find.byKey(const Key('home-update-dismiss')), findsNothing);
      await provider.dismissBanner();
      expect(provider.showHomeBanner, isTrue);
    });
  });
}
