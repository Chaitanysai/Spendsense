import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/update_config.dart';
import '../models/update_manifest.dart';
import '../services/update_platform.dart';
import '../services/update_service.dart';

enum UpdateUiState {
  idle,
  checking,
  upToDate,
  available,
  connecting,
  downloading,
  verifying,
  readyToInstall,
  installing,
  cancelled,
  error,
}

/// Drives the update screen and Home update banner. All network/IO work is
/// delegated to [UpdateService]; this class owns UI state, duplicate-operation
/// guards, optional-update banner dismissal persistence, and cancellation.
class UpdateProvider extends ChangeNotifier {
  static const String _dismissedKeyPref = 'ota_dismissed_update_key';

  final UpdateService service;
  final Future<AppVersion> Function() installedVersionLoader;
  final Future<Directory> Function() tempDirectoryLoader;

  UpdateUiState state = UpdateUiState.idle;
  AppVersion? installed;
  UpdateManifest? manifest;
  UpdateCheckStatus? lastStatus;
  String? message;
  DownloadProgress? progress;
  File? downloadedFile;
  String? _dismissedUpdateKey;

  CancelToken? _cancelToken;
  bool _busy = false;
  bool _disposed = false;
  int? _lastNotifiedPercent;
  DateTime? _lastProgressNotifyAt;

  UpdateProvider({
    UpdateService? service,
    this.installedVersionLoader = _loadInstalledVersion,
    this.tempDirectoryLoader = getTemporaryDirectory,
  }) : service = service ??
            UpdateService(
              config: UpdateConfig.fromEnvironment(),
              platform: const MethodChannelUpdatePlatform(),
            );

  static Future<AppVersion> _loadInstalledVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final build = int.tryParse(info.buildNumber) ?? 0;
      return AppVersion.tryParse(info.version, buildNumber: build) ??
          AppVersion(
            major: 0,
            minor: 0,
            patch: 0,
            buildNumber: build,
          );
    } catch (_) {
      return const AppVersion(major: 0, minor: 0, patch: 0, buildNumber: 0);
    }
  }

  bool get isConfigured => service.config.isConfigured;
  bool get isBusy => _busy;
  bool get canInstall => downloadedFile != null;
  bool get isRequiredUpdate => lastStatus == UpdateCheckStatus.required;

  String? get _currentUpdateKey {
    final m = manifest;
    if (m == null) return null;
    return '${m.latest.versionName}+${m.latest.buildNumber}';
  }

  /// True when the user dismissed this exact optional update version+build.
  /// Required updates are never dismissible, and a newer release automatically
  /// shows again because its key differs.
  bool get isBannerDismissed {
    if (isRequiredUpdate) return false;
    final key = _currentUpdateKey;
    return key != null && _dismissedUpdateKey == key;
  }

  /// Whether the Home update banner should be displayed.
  bool get showHomeBanner {
    final m = manifest;
    if (m == null) return false;
    final current = installed;
    if (current != null && !m.latest.isNewerThan(current)) {
      return false;
    }
    return switch (state) {
      UpdateUiState.available => !isBannerDismissed,
      UpdateUiState.connecting ||
      UpdateUiState.downloading ||
      UpdateUiState.verifying ||
      UpdateUiState.readyToInstall =>
        true,
      _ => false,
    };
  }

  /// Dismisses the Home banner for the currently offered optional update only.
  Future<void> dismissBanner() async {
    if (isRequiredUpdate) return;
    final key = _currentUpdateKey;
    if (key == null || _dismissedUpdateKey == key) return;
    _dismissedUpdateKey = key;
    _notify();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_dismissedKeyPref, key);
    } catch (_) {
      // Dismissal still applies for the active session.
    }
  }

  /// Loads persisted dismissal state and installed version, then performs one
  /// silent check when an update channel is configured. Never blocks startup.
  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _dismissedUpdateKey = prefs.getString(_dismissedKeyPref);
    } catch (_) {
      // Optional preference; safe to ignore when storage is unavailable.
    }
    installed = await installedVersionLoader();
    _notify();
    if (isConfigured) {
      await check(silent: true);
    }
  }

  Future<void> check({bool silent = false}) async {
    if (_busy && !silent) return;
    if (_busy) return;
    _busy = true;
    state = UpdateUiState.checking;
    message = null;
    _notify();

    final installedVersion = installed ?? await installedVersionLoader();
    installed = installedVersion;

    // A service is allowed to throw for reasons the UI has no vocabulary for
    // (a platform channel that is missing, a programming error). If that
    // escapes, `_busy` stays true and every later check is silently rejected,
    // so the failure has to be absorbed here and surfaced as an error state.
    final UpdateCheckResult result;
    try {
      result = await service.checkForUpdates(installed: installedVersion);
    } catch (_) {
      state = UpdateUiState.error;
      message = 'The update check failed. Try again.';
      _busy = false;
      _notify();
      return;
    }
    lastStatus = result.status;
    manifest = result.manifest;
    message = result.message;

    switch (result.status) {
      case UpdateCheckStatus.notConfigured:
        state = UpdateUiState.idle;
        break;
      case UpdateCheckStatus.upToDate:
        state = UpdateUiState.upToDate;
        progress = null;
        downloadedFile = null;
        await _clearDismissedKey();
        break;
      case UpdateCheckStatus.optional:
      case UpdateCheckStatus.required:
        state = UpdateUiState.available;
        break;
      case UpdateCheckStatus.invalidManifest:
      case UpdateCheckStatus.networkError:
        state = UpdateUiState.error;
        break;
    }

    _busy = false;
    _notify();
  }

  Future<void> download() async {
    final available = manifest;
    if (_busy || available == null) return;
    _busy = true;
    state = UpdateUiState.connecting;
    progress = null;
    _lastNotifiedPercent = null;
    _lastProgressNotifyAt = null;
    message = null;
    downloadedFile = null;
    _cancelToken = CancelToken();
    _notify();

    try {
      final temp = await tempDirectoryLoader();
      final file = await service.downloadAndVerify(
        available,
        destinationDirectory: temp,
        cancelToken: _cancelToken,
        onProgress: (p) {
          final prev = progress;
          // Ignore stale/duplicate progress callbacks that report fewer bytes
          // than already received during the same active transfer.
          if (prev != null &&
              p.receivedBytes < prev.receivedBytes &&
              !p.lengthInconsistent) {
            return;
          }
          if (prev != null &&
              p.receivedBytes == prev.receivedBytes &&
              p.totalBytes == prev.totalBytes &&
              p.isComplete == prev.isComplete &&
              p.lengthInconsistent == prev.lengthInconsistent) {
            return;
          }
          progress = p;
          if (state == UpdateUiState.connecting) {
            state = UpdateUiState.downloading;
          }
          final now = DateTime.now();
          final pct = p.percent;
          final shouldNotify = p.isComplete ||
              p.lengthInconsistent ||
              _lastProgressNotifyAt == null ||
              pct != _lastNotifiedPercent ||
              now.difference(_lastProgressNotifyAt!) >=
                  const Duration(milliseconds: 80);
          if (shouldNotify) {
            _lastNotifiedPercent = pct;
            _lastProgressNotifyAt = now;
            _notify();
          }
        },
        onVerifying: () {
          state = UpdateUiState.verifying;
          _notify();
        },
      );
      downloadedFile = file;
      state = UpdateUiState.readyToInstall;
    } on UpdateCancelled {
      progress = null;
      _lastNotifiedPercent = null;
      _lastProgressNotifyAt = null;
      state = UpdateUiState.cancelled;
      message = 'Download cancelled. You can start it again whenever you are ready.';
    } on UpdateDownloadException catch (e) {
      progress = null;
      _lastNotifiedPercent = null;
      _lastProgressNotifyAt = null;
      state = UpdateUiState.error;
      message = e.message;
    } catch (_) {
      progress = null;
      _lastNotifiedPercent = null;
      _lastProgressNotifyAt = null;
      state = UpdateUiState.error;
      message = 'The update could not be downloaded. Try again.';
    } finally {
      _busy = false;
      _cancelToken = null;
      _notify();
    }
  }

  Future<void> _clearDismissedKey() async {
    if (_dismissedUpdateKey == null) return;
    _dismissedUpdateKey = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_dismissedKeyPref);
    } catch (_) {
      // Safe to ignore.
    }
  }

  void cancelDownload() {
    _cancelToken?.cancel();
  }

  Future<void> install() async {
    final file = downloadedFile;
    if (_busy || file == null) return;
    _busy = true;
    state = UpdateUiState.installing;
    message = null;
    _notify();

    try {
      await service.install(file);
      message = 'The Android installer was opened. Follow its prompts.';
      state = UpdateUiState.readyToInstall;
    } on UpdateInstallException catch (e) {
      message = e.message;
      state = UpdateUiState.readyToInstall;
    } catch (_) {
      message = 'The installer could not be opened.';
      state = UpdateUiState.readyToInstall;
    } finally {
      _busy = false;
      _notify();
    }
  }

  Future<bool> hasInstallPermission() => service.canInstallPackages();

  Future<void> requestInstallPermission() =>
      service.openInstallPermissionSettings();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelToken?.cancel();
    super.dispose();
  }
}
