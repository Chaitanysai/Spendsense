import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/update_provider.dart';
import '../screens/update_screen.dart';
import '../services/update_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import 'app_page_route.dart';
import 'app_svg_icon.dart';

/// Compact floating top notification overlay for available/active OTA updates.
///
/// Backed by the existing [UpdateProvider] without displacing Home dashboard
/// sections. Optional `available` notices slide down smoothly, display a thin
/// 5-second animated countdown line, and auto-dismiss **locally** when the
/// timer expires so the update remains discoverable in Settings (never calls
/// [UpdateProvider.dismissBanner] on timeout). Explicit tap/swipe dismissal
/// persists dismissal for the current version+build only; newer versions show
/// again automatically, and required updates remain non-dismissible.
class HomeUpdateBanner extends StatefulWidget {
  /// Duration an optional update toast stays visible before auto-dismissing.
  static const Duration autoDismissDuration = Duration(seconds: 5);

  const HomeUpdateBanner({super.key});

  @override
  State<HomeUpdateBanner> createState() => _HomeUpdateBannerState();
}

class _HomeUpdateBannerState extends State<HomeUpdateBanner>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    reverseDuration: const Duration(milliseconds: 220),
  );
  late final Animation<double> _curved = CurvedAnimation(
    parent: _entrance,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  late final AnimationController _countdown = AnimationController(
    vsync: this,
    duration: HomeUpdateBanner.autoDismissDuration,
  );

  /// Keys that expired via the 5-second timer during this session (never
  /// persisted as permanent dismissals in [UpdateProvider]).
  final Set<String> _expiredKeys = <String>{};

  String? _activeKey;
  bool _visible = false;
  bool _shouldCountDown = false;
  bool _isRequired = false;
  bool _appPaused = false;
  bool _pointerDown = false;
  bool _a11yPause = false;
  bool _tickerActive = true;
  bool _didSyncInitial = false;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _countdown.addStatusListener(_onCountdownStatus);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final paused = state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden;
    if (paused == _appPaused) return;
    _appPaused = paused;
    _updateCountdownPlayback();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _countdown.removeStatusListener(_onCountdownStatus);
    _countdown.dispose();
    _entrance.dispose();
    super.dispose();
  }

  void _onCountdownStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    final key = _activeKey;
    if (key == null || !_shouldCountDown || _isRequired || !mounted) return;
    setState(() {
      _expiredKeys.add(key);
      _shouldCountDown = false;
      _animateVisibility(false);
    });
  }

  void _updateCountdownPlayback() {
    if (!_visible || !_shouldCountDown || _isRequired) {
      if (_countdown.isAnimating) _countdown.stop();
      return;
    }
    final hold = _appPaused || _pointerDown || _a11yPause || !_tickerActive;
    if (hold) {
      if (_countdown.isAnimating) _countdown.stop();
    } else if (!_countdown.isAnimating && _countdown.value < 1.0) {
      _countdown.forward();
    }
  }

  void _animateVisibility(bool show) {
    if (show == _visible) return;
    _visible = show;
    if (_reduced) {
      _entrance.value = show ? 1.0 : 0.0;
    } else if (show) {
      _entrance.forward(from: 0.0);
    } else {
      _entrance.reverse();
    }
    _updateCountdownPlayback();
  }

  String? _toastKeyFor(UpdateProvider? update) {
    final m = update?.manifest;
    if (update == null || m == null) return null;
    final group = switch (update.state) {
      UpdateUiState.available =>
        update.isRequiredUpdate ? 'required' : 'available',
      UpdateUiState.connecting ||
      UpdateUiState.downloading ||
      UpdateUiState.verifying =>
        'active',
      UpdateUiState.readyToInstall => 'ready',
      _ => 'none',
    };
    return '${m.latest.versionName}+${m.latest.buildNumber}:$group';
  }

  void _syncWithProvider(UpdateProvider? update) {
    final providerWantsShow = update?.showHomeBanner ?? false;
    final key = providerWantsShow ? _toastKeyFor(update) : null;
    final isRequired = update?.isRequiredUpdate ?? false;
    final shouldCountDown =
        key != null && !isRequired && update!.state == UpdateUiState.available;

    // A previously auto-expired optional key stays hidden for this session
    // while provider state stays un-dismissed (Settings remains available).
    final effectiveShow =
        providerWantsShow && key != null && !_expiredKeys.contains(key);

    if (!_didSyncInitial) {
      _didSyncInitial = true;
      _activeKey = effectiveShow ? key : null;
      _isRequired = isRequired;
      _shouldCountDown = effectiveShow && shouldCountDown;
      _visible = effectiveShow;
      if (effectiveShow) {
        _entrance.value = _reduced ? 1.0 : 0.0;
        if (!_reduced) _entrance.forward(from: 0.0);
        if (_shouldCountDown) {
          _countdown.value = 0.0;
          _updateCountdownPlayback();
        } else {
          _countdown.stop();
          _countdown.value = 0.0;
        }
      } else {
        _entrance.value = 0.0;
        _countdown.stop();
        _countdown.value = 0.0;
      }
      return;
    }

    // Same notification key & visibility — never replay on ordinary rebuilds.
    if (effectiveShow && key == _activeKey && _visible) {
      _isRequired = isRequired;
      _shouldCountDown = shouldCountDown;
      _updateCountdownPlayback();
      return;
    }

    if (effectiveShow && key != _activeKey) {
      _activeKey = key;
      _isRequired = isRequired;
      _shouldCountDown = shouldCountDown;
      _countdown.stop();
      _countdown.value = 0.0;
      _visible = false;
      _animateVisibility(true);
      return;
    }

    if (!effectiveShow && _visible) {
      _shouldCountDown = false;
      _animateVisibility(false);
    } else if (!effectiveShow) {
      _activeKey = null;
      _shouldCountDown = false;
      _countdown.stop();
      _countdown.value = 0.0;
    }
  }

  void _manualDismiss(UpdateProvider update, {bool fromSwipe = false}) {
    if (update.isRequiredUpdate) return;
    final key = _activeKey;
    if (key != null) {
      _expiredKeys.add(key);
    }
    _shouldCountDown = false;
    _countdown.stop();
    if (fromSwipe) {
      // Remove Dismissible immediately after swipe completion so Flutter never
      // sees a dismissed Dismissible still mounted in the tree.
      setState(() {
        _visible = false;
        _entrance.value = 0.0;
      });
    } else {
      _animateVisibility(false);
    }
    update.dismissBanner();
  }

  void _openUpdateFlow(BuildContext context) {
    _countdown.stop();
    Navigator.of(context).push(
      AppPageRoute(builder: (_) => const UpdateScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final update = context.watch<UpdateProvider?>();
    _reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    final newA11y = MediaQuery.maybeAccessibleNavigationOf(context) == true;
    final newTicker = TickerMode.valuesOf(context).enabled;
    final a11yChanged = newA11y != _a11yPause;
    final tickerChanged = newTicker != _tickerActive;
    _a11yPause = newA11y;
    _tickerActive = newTicker;

    _syncWithProvider(update);
    if (a11yChanged || tickerChanged) {
      _updateCountdownPlayback();
    }

    final hasManifest = update != null && update.manifest != null;
    if (!hasManifest) return const SizedBox.shrink();

    return AnimatedBuilder(
      animation: _curved,
      builder: (context, child) {
        if (_curved.value == 0.0 && !_visible) {
          return const SizedBox.shrink();
        }
        final t = _curved.value.clamp(0.0, 1.0);
        return IgnorePointer(
          ignoring: !_visible && t < 0.05,
          child: FractionalTranslation(
            translation: Offset(0, (1.0 - t) * -1.15),
            child: Opacity(
              opacity: t,
              child: child,
            ),
          ),
        );
      },
      child: Padding(
        key: const Key('home-update-banner-padding'),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          0,
        ),
        child: Listener(
          onPointerDown: (_) {
            if (!_pointerDown) {
              _pointerDown = true;
              _updateCountdownPlayback();
            }
          },
          onPointerUp: (_) {
            if (_pointerDown) {
              _pointerDown = false;
              _updateCountdownPlayback();
            }
          },
          onPointerCancel: (_) {
            if (_pointerDown) {
              _pointerDown = false;
              _updateCountdownPlayback();
            }
          },
          child: _buildDismissible(context, update),
        ),
      ),
    );
  }

  Widget _buildDismissible(BuildContext context, UpdateProvider update) {
    final canDismiss =
        !update.isRequiredUpdate && update.state == UpdateUiState.available;
    final toast = _TopUpdateToast(
      update: update,
      countdown: _countdown,
      showCountdown: _shouldCountDown && !_isRequired,
      onPrimaryAction: () => _openUpdateFlow(context),
      onDismiss: canDismiss ? () => _manualDismiss(update) : null,
    );
    if (!canDismiss) return toast;

    return Dismissible(
      key: ValueKey('dismiss-${_activeKey ?? 'update'}'),
      direction: DismissDirection.up,
      onDismissed: (_) => _manualDismiss(update, fromSwipe: true),
      child: toast,
    );
  }
}

class _TopUpdateToast extends StatelessWidget {
  final UpdateProvider update;
  final Animation<double> countdown;
  final bool showCountdown;
  final VoidCallback onPrimaryAction;
  final VoidCallback? onDismiss;

  const _TopUpdateToast({
    required this.update,
    required this.countdown,
    required this.showCountdown,
    required this.onPrimaryAction,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final manifest = update.manifest!;
    final dark = AppColors.isDark(context);
    final isRequired = update.isRequiredUpdate;
    final isDownloading = update.state == UpdateUiState.downloading ||
        update.state == UpdateUiState.connecting;
    final isVerifying = update.state == UpdateUiState.verifying;
    final isReady = update.state == UpdateUiState.readyToInstall;

    final Color accent = isRequired
        ? AppColors.expenseColor(context)
        : isReady
            ? AppColors.incomeColor(context)
            : AppColors.brandInk(context);
    final Color surface = dark
        ? Color.alphaBlend(
            accent.withValues(alpha: 0.12),
            AppColors.darkSurfaceElevated,
          )
        : Color.alphaBlend(
            accent.withValues(alpha: 0.08),
            AppColors.surfaceColor(context),
          );
    final Color accentInk =
        AppColors.resolveInk(accent, surface, minContrast: 4.5);
    final Color wellBg = dark
        ? accent.withValues(alpha: 0.18)
        : accentInk.withValues(alpha: 0.12);

    final IconData icon = isReady
        ? Icons.install_mobile_rounded
        : isVerifying
            ? Icons.verified_user_outlined
            : isDownloading
                ? Icons.downloading_rounded
                : isRequired
                    ? Icons.warning_amber_rounded
                    : Icons.system_update_rounded;

    final String title;
    final String primaryLabel;
    if (isReady) {
      title = 'Update ready · v${manifest.latest.versionName}';
      primaryLabel = 'Install';
    } else if (isVerifying) {
      title = 'Verifying v${manifest.latest.versionName}…';
      primaryLabel = 'View';
    } else if (isDownloading) {
      final pct = update.progress?.percent;
      title = pct != null
          ? 'Downloading v${manifest.latest.versionName} · $pct%'
          : 'Downloading v${manifest.latest.versionName}…';
      primaryLabel = 'View';
    } else if (isRequired) {
      title = 'Update required · v${manifest.latest.versionName}';
      primaryLabel = 'Update';
    } else {
      title = 'Update available · v${manifest.latest.versionName}';
      primaryLabel = 'Update';
    }

    final String? subtitle = isDownloading && update.progress != null
        ? _downloadSubtitle(update.progress!)
        : isVerifying
            ? 'Checking SHA-256 & signature'
            : isReady
                ? 'Verified · ready to install'
                : isRequired
                    ? 'Required security update'
                    : null;

    final btnBg = dark ? accent : AppColors.filledBrand;
    final btnFg = dark
        ? AppColors.darkBackground
        : AppColors.resolveInk(Colors.white, btnBg);

    return Semantics(
      key: const Key('home-update-banner'),
      container: true,
      liveRegion: true,
      label: subtitle == null ? title : '$title. $subtitle',
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.tile),
          boxShadow: AppShadows.floating(context),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.tile),
          child: Container(
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(AppRadius.tile),
              border: Border.all(
                color: dark
                    ? accent.withValues(alpha: 0.36)
                    : accent.withValues(alpha: 0.24),
                width: 1,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    9,
                    AppSpacing.xs,
                    9,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: wellBg,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Center(
                          child: AppGlyphIcon(
                            icon,
                            size: 17,
                            color: accentInk,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textHeightBehavior: const TextHeightBehavior(
                                applyHeightToFirstAscent: false,
                                applyHeightToLastDescent: false,
                                leadingDistribution:
                                    TextLeadingDistribution.even,
                              ),
                              style: AppText.label(context).copyWith(
                                fontSize: 13,
                                height: 1.0,
                                leadingDistribution:
                                    TextLeadingDistribution.even,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary(context),
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                            if (subtitle != null) ...[
                              const SizedBox(height: 3),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.caption(context).copyWith(
                                  fontSize: 11.5,
                                  height: 1.1,
                                  color: AppColors.textSecondary(context),
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Material(
                        color: btnBg,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        child: InkWell(
                          key: const Key('home-update-action'),
                          onTap: onPrimaryAction,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          child: Container(
                            constraints: const BoxConstraints(
                              minHeight: 32,
                              minWidth: 58,
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Text(
                                  primaryLabel,
                                  maxLines: 1,
                                  softWrap: false,
                                  textAlign: TextAlign.center,
                                  textHeightBehavior: const TextHeightBehavior(
                                    applyHeightToFirstAscent: false,
                                    applyHeightToLastDescent: false,
                                    leadingDistribution:
                                        TextLeadingDistribution.even,
                                  ),
                                  style: AppText.label(context).copyWith(
                                    fontSize: 12.5,
                                    height: 1.0,
                                    leadingDistribution:
                                        TextLeadingDistribution.even,
                                    fontWeight: FontWeight.w700,
                                    color: btnFg,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (onDismiss != null) ...[
                        const SizedBox(width: 2),
                        SizedBox(
                          width: 32,
                          height: 32,
                          child: IconButton(
                            key: const Key('home-update-dismiss'),
                            onPressed: onDismiss,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            tooltip: 'Dismiss',
                            icon: AppGlyphIcon(
                              Icons.close_rounded,
                              size: 16,
                              color: AppColors.textSecondary(context),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (showCountdown)
                  SizedBox(
                    height: 3,
                    child: AnimatedBuilder(
                      animation: countdown,
                      builder: (context, _) {
                        final remaining =
                            (1.0 - countdown.value).clamp(0.0, 1.0);
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            ColoredBox(color: accent.withValues(alpha: 0.14)),
                            FractionallySizedBox(
                              key: const Key('home-update-countdown-bar'),
                              alignment: Alignment.centerLeft,
                              widthFactor: remaining,
                              child: ColoredBox(color: accent),
                            ),
                          ],
                        );
                      },
                    ),
                  )
                else if (isDownloading && update.progress?.fraction != null)
                  SizedBox(
                    height: 3,
                    child: LinearProgressIndicator(
                      value: update.progress!.fraction!.clamp(0.0, 1.0),
                      backgroundColor: accent.withValues(alpha: 0.14),
                      valueColor: AlwaysStoppedAnimation<Color>(accent),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _downloadSubtitle(DownloadProgress p) {
    final recv = DownloadProgress.formatDecimalMb(p.receivedBytes);
    if (p.totalBytes == null || p.totalBytes! <= 0 || p.lengthInconsistent) {
      return '$recv downloaded';
    }
    return '$recv / ${DownloadProgress.formatDecimalMb(p.totalBytes!)}';
  }
}
