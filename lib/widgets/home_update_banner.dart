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

/// Compact, theme-aware Home update banner backed by the existing
/// [UpdateProvider]. Never creates a separate update checker, never installs
/// silently, plays one smooth entrance/exit transition without perpetual
/// pulsing or rebuild replays, and respects reduced motion.
class HomeUpdateBanner extends StatefulWidget {
  const HomeUpdateBanner({super.key});

  @override
  State<HomeUpdateBanner> createState() => _HomeUpdateBannerState();
}

class _HomeUpdateBannerState extends State<HomeUpdateBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    reverseDuration: const Duration(milliseconds: 240),
  );
  late final Animation<double> _curved = CurvedAnimation(
    parent: _anim,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  bool _visible = false;
  bool _didSyncInitial = false;

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _syncVisibility(bool shouldShow, bool reduced) {
    if (!_didSyncInitial) {
      _didSyncInitial = true;
      _visible = shouldShow;
      if (shouldShow) {
        if (reduced) {
          _anim.value = 1.0;
        } else {
          _anim.forward(from: 0.0);
        }
      } else {
        _anim.value = 0.0;
      }
      return;
    }
    if (shouldShow == _visible) return;
    _visible = shouldShow;
    if (reduced) {
      _anim.value = shouldShow ? 1.0 : 0.0;
    } else if (shouldShow) {
      _anim.forward();
    } else {
      _anim.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final update = context.watch<UpdateProvider?>();
    final shouldShow = update?.showHomeBanner ?? false;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    _syncVisibility(shouldShow, reduced);

    return AnimatedBuilder(
      animation: _curved,
      builder: (context, child) {
        if (_curved.value == 0.0 && !shouldShow) {
          return const SizedBox.shrink();
        }
        return ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: _curved.value.clamp(0.0, 1.0),
            child: Opacity(
              opacity: _curved.value.clamp(0.0, 1.0),
              child: FractionalTranslation(
                translation: Offset(0, (1 - _curved.value) * -0.18),
                child: child,
              ),
            ),
          ),
        );
      },
      child: update == null || update.manifest == null
          ? const SizedBox.shrink()
          : _BannerCard(update: update),
    );
  }
}

class _BannerCard extends StatelessWidget {
  final UpdateProvider update;

  const _BannerCard({required this.update});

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
        ? AppColors.darkSurface
        : Color.alphaBlend(
            accent.withValues(alpha: 0.08),
            AppColors.surfaceColor(context),
          );
    final Color accentInk =
        AppColors.resolveInk(accent, surface, minContrast: 4.5);
    final Color wellBg = dark
        ? accent.withValues(alpha: 0.16)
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

    final note = isDownloading && update.progress != null
        ? _downloadSubtitle(update.progress!)
        : isVerifying
            ? 'Checking SHA-256 digest and signing certificate'
            : isReady
                ? 'Verified. Ready to open the Android installer.'
                : manifest.releaseNotes.isNotEmpty
                    ? manifest.releaseNotes.first
                    : 'Build ${manifest.latest.buildNumber} is ready to download.';

    void openUpdateFlow() {
      Navigator.of(context).push(
        AppPageRoute(builder: (_) => const UpdateScreen()),
      );
    }

    final canDismiss = !isRequired &&
        update.state == UpdateUiState.available;

    return Padding(
      key: const Key('home-update-banner'),
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Semantics(
        container: true,
        label: '$title. $note',
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(AppRadius.tile),
            border: Border.all(
              color: dark
                  ? accent.withValues(alpha: 0.34)
                  : accent.withValues(alpha: 0.24),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: wellBg,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Center(
                      child: AppGlyphIcon(icon, size: 20, color: accentInk),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.label(context).copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary(context),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          note,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.caption(context).copyWith(
                            color: AppColors.textSecondary(context),
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (isDownloading && update.progress?.fraction != null) ...[
                const SizedBox(height: AppSpacing.sm),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: LinearProgressIndicator(
                    value: update.progress!.fraction!.clamp(0.0, 1.0),
                    minHeight: 4,
                    backgroundColor: accent.withValues(alpha: 0.16),
                    valueColor: AlwaysStoppedAnimation<Color>(accent),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  if (canDismiss)
                    TextButton(
                      key: const Key('home-update-dismiss'),
                      onPressed: () => update.dismissBanner(),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 40),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                        ),
                        foregroundColor: AppColors.textSecondary(context),
                      ),
                      child: const Text(
                        'Later',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  if (update.state == UpdateUiState.available)
                    TextButton(
                      onPressed: openUpdateFlow,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 40),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                        ),
                        foregroundColor: accentInk,
                      ),
                      child: const Text(
                        'Details',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  FilledButton(
                    key: const Key('home-update-action'),
                    onPressed: openUpdateFlow,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                      ),
                      backgroundColor: dark ? accent : AppColors.filledBrand,
                      foregroundColor: dark
                          ? AppColors.darkBackground
                          : AppColors.resolveInk(
                              Colors.white,
                              AppColors.filledBrand,
                            ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                    ),
                    child: Text(
                      primaryLabel,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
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
