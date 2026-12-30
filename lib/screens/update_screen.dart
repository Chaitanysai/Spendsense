import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/update_provider.dart';
import '../services/update_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../widgets/app_background.dart';
import '../widgets/app_button.dart';
import '../widgets/glass_card.dart';
import '../widgets/section_header.dart';
import '../widgets/app_svg_icon.dart';

/// Settings → Software update.
///
/// Read-only diagnostics plus the three user actions: check, download, install.
/// Nothing here runs automatically except the quiet check the provider already
/// started at app launch; opening this screen never fires a sound cue.
class UpdateScreen extends StatefulWidget {
  const UpdateScreen({super.key});

  @override
  State<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends State<UpdateScreen> {
  @override
  void initState() {
    super.initState();
    // If launch-time check was skipped (no channel configured) or already
    // finished, a manual open is the natural place to refresh. The provider
    // guards against overlapping checks.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<UpdateProvider>();
      if (provider.isConfigured &&
          provider.state == UpdateUiState.idle &&
          !provider.isBusy) {
        provider.check();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<UpdateProvider>();

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Software update')),
      body: AppBackground(
        child: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.md,
              AppSpacing.page,
              AppSpacing.xxxl,
            ),
            children: [
              const SectionHeader(title: 'Installed version'),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      provider.installed == null
                          ? 'Reading version…'
                          : provider.installed!.versionName,
                      style: AppText.display(context),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      provider.installed == null
                          ? 'SpendSense for Android'
                          : 'Build ${provider.installed!.buildNumber} · '
                              'com.example.spendsense',
                      style: AppText.body(context),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _StatusPill(provider: provider),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const SectionHeader(title: 'Update status'),
              _StatusBody(provider: provider),
              if (provider.manifest != null &&
                  (provider.state == UpdateUiState.available ||
                      provider.state == UpdateUiState.cancelled)) ...[
                const SizedBox(height: AppSpacing.xl),
                const SectionHeader(title: "What's new"),
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${provider.manifest!.latest.versionName} '
                        '(build ${provider.manifest!.latest.buildNumber})',
                        style: AppText.title(context),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (provider.manifest!.releaseNotes.isEmpty)
                        Text(
                          'No release notes were provided.',
                          style: AppText.body(context),
                        )
                      else
                        ...provider.manifest!.releaseNotes.map(
                          (note) => Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.xs,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 6,
                                    right: AppSpacing.sm,
                                  ),
                                  child: Container(
                                    width: 5,
                                    height: 5,
                                    decoration: BoxDecoration(
                                      color: AppColors.brand,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child:
                                      Text(note, style: AppText.body(context)),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              const SectionHeader(title: 'How updates are verified'),
              GlassCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppGlyphIcon(
                      Icons.verified_user_outlined,
                      color: AppColors.incomeGreen,
                      size: 22,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Checked twice, then handed to Android',
                            style: AppText.title(context),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'SpendSense downloads the APK over HTTPS, verifies '
                            'its SHA-256, and confirms it is signed by the '
                            'pinned SpendSense release certificate before the '
                            'system installer opens. A failed check deletes the '
                            'file; nothing is installed silently.',
                            style: AppText.body(context),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            'Certificate '
                            '42c8:f876:…:d367',
                            style: AppText.overline(context),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Your transactions stay on this device. Updating does not '
                'uninstall the app, and you can export a backup from Settings '
                'at any time. Removing the app would delete local data.',
                style: AppText.label(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final UpdateProvider provider;

  const _StatusPill({required this.provider});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (provider.state) {
      UpdateUiState.checking => ('Checking…', AppColors.brand),
      UpdateUiState.upToDate => ('Up to date', AppColors.incomeGreen),
      UpdateUiState.available =>
        provider.lastStatus == UpdateCheckStatus.required
            ? ('Required update', AppColors.danger)
            : ('Update available', AppColors.brand),
      UpdateUiState.connecting => ('Connecting…', AppColors.brand),
      UpdateUiState.downloading => ('Downloading…', AppColors.brand),
      UpdateUiState.verifying => ('Verifying…', AppColors.brand),
      UpdateUiState.readyToInstall => (
          'Ready to install',
          AppColors.incomeGreen
        ),
      UpdateUiState.installing => ('Installing…', AppColors.brand),
      UpdateUiState.cancelled => (
          'Cancelled',
          AppColors.textSecondary(context)
        ),
      UpdateUiState.error => ('Update failed', AppColors.danger),
      UpdateUiState.idle => (
          'Not checked yet',
          AppColors.textTertiary(context)
        ),
    };

    return Container(
      constraints: const BoxConstraints(minHeight: 30),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            textAlign: TextAlign.center,
            textHeightBehavior: const TextHeightBehavior(
              applyHeightToFirstAscent: false,
              applyHeightToLastDescent: false,
              leadingDistribution: TextLeadingDistribution.even,
            ),
            style: AppText.label(context).copyWith(
              color: color,
              fontSize: 12.5,
              height: 1.0,
              leadingDistribution: TextLeadingDistribution.even,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusBody extends StatelessWidget {
  final UpdateProvider provider;

  const _StatusBody({required this.provider});

  @override
  Widget build(BuildContext context) {
    switch (provider.state) {
      case UpdateUiState.checking:
        return const _MessageCard(
          icon: Icons.sync_rounded,
          title: 'Checking for updates…',
          body: 'This only takes a moment and never interrupts your work.',
          showSpinner: true,
        );

      case UpdateUiState.idle:
        return _MessageCard(
          icon: Icons.cloud_off_outlined,
          title: provider.isConfigured
              ? 'Check for updates'
              : 'No update channel configured',
          body: provider.isConfigured
              ? 'Tap below to check for a new version.'
              : 'This build was compiled without an update manifest URL, so '
                  'there is nothing to check. Install a release build to '
                  'receive updates.',
          action: provider.isConfigured
              ? AppPrimaryButton(
                  label: 'Check for updates',
                  icon: Icons.refresh_rounded,
                  onPressed: () => provider.check(),
                )
              : null,
        );

      case UpdateUiState.upToDate:
        return _MessageCard(
          icon: Icons.check_circle_outline_rounded,
          title: "You're up to date",
          body: provider.installed == null
              ? 'The latest available version is installed.'
              : 'Version ${provider.installed!.versionName} '
                  '(build ${provider.installed!.buildNumber}) is the latest '
                  'release.',
          action: AppGhostButton(
            label: 'Check again',
            icon: Icons.refresh_rounded,
            onPressed: () => provider.check(),
          ),
        );

      case UpdateUiState.available:
        final manifest = provider.manifest;
        final required = provider.lastStatus == UpdateCheckStatus.required;
        return _MessageCard(
          icon: required ? Icons.warning_amber_rounded : Icons.system_update,
          title: required
              ? 'This version is no longer supported'
              : 'Version ${manifest?.latest.versionName ?? ''} is available',
          body: required
              ? 'Version ${provider.installed?.versionName ?? ''} is below the '
                  'minimum supported version. Update to keep receiving fixes. '
                  'You can keep using the app and export your data from '
                  'Settings at any time — updating never deletes transactions.'
              : 'Download and install the latest SpendSense release. Your data '
                  'stays on this device.',
          tint: required ? AppColors.danger : null,
          action: Column(
            children: [
              if (required) ...[
                const _RequiredNotice(),
                const SizedBox(height: AppSpacing.md),
              ],
              AppPrimaryButton(
                label: 'Download update',
                icon: Icons.download_rounded,
                onPressed: () => provider.download(),
              ),
            ],
          ),
        );

      case UpdateUiState.connecting:
        return _MessageCard(
          icon: Icons.cloud_sync_rounded,
          title: 'Connecting…',
          body: 'Opening a secure HTTPS connection to download the update.',
          indeterminateBar: true,
          action: AppGhostButton(
            label: 'Cancel download',
            icon: Icons.close_rounded,
            onPressed: provider.cancelDownload,
          ),
        );

      case UpdateUiState.downloading:
        final prog = provider.progress;
        final fraction = prog?.fraction;
        return _MessageCard(
          icon: Icons.downloading_rounded,
          title: 'Downloading update…',
          body: _progressBody(prog),
          progress: fraction,
          indeterminateBar: fraction == null,
          progressHeaderLeft:
              prog?.percent != null ? '${prog!.percent}%' : null,
          progressHeaderRight: _progressSizeLabel(prog),
          action: AppGhostButton(
            label: 'Cancel download',
            icon: Icons.close_rounded,
            onPressed: provider.cancelDownload,
          ),
        );

      case UpdateUiState.verifying:
        return const _MessageCard(
          icon: Icons.fingerprint_rounded,
          title: 'Verifying integrity and signature',
          body: 'Checking the SHA-256 digest and the pinned release signing '
              'certificate before enabling installation.',
          showSpinner: true,
        );

      case UpdateUiState.cancelled:
        return _MessageCard(
          icon: Icons.cancel_outlined,
          title: 'Download cancelled',
          body: provider.message ??
              'No partial file was kept. You can download the update again at '
                  'any time.',
          tint: AppColors.textSecondary(context),
          action: AppPrimaryButton(
            label: 'Download again',
            icon: Icons.download_rounded,
            onPressed: () => provider.download(),
          ),
        );

      case UpdateUiState.readyToInstall:
        return _MessageCard(
          icon: Icons.install_mobile_rounded,
          title: 'Update ready to install',
          body: provider.message ??
              'Android will ask you to confirm the install. SpendSense cannot '
                  'install anything without that confirmation.',
          action: AppPrimaryButton(
            label: 'Install update',
            icon: Icons.system_update_alt_rounded,
            onPressed: () => _startInstall(context, provider),
          ),
        );

      case UpdateUiState.installing:
        return const _MessageCard(
          icon: Icons.install_mobile_rounded,
          title: 'Opening the installer…',
          body: 'Follow the prompts from Android to finish the update.',
          showSpinner: true,
        );

      case UpdateUiState.error:
        return _MessageCard(
          icon: Icons.error_outline_rounded,
          title: 'Update check failed',
          body: provider.message ?? 'Something went wrong. Try again.',
          tint: AppColors.danger,
          action: AppPrimaryButton(
            label: provider.manifest == null ? 'Try again' : 'Download again',
            icon: Icons.refresh_rounded,
            onPressed: () {
              if (provider.manifest == null) {
                provider.check();
              } else {
                provider.download();
              }
            },
          ),
        );
    }
  }

  Future<void> _startInstall(
    BuildContext context,
    UpdateProvider provider,
  ) async {
    final allowed = await provider.hasInstallPermission();
    if (!context.mounted) return;
    if (!allowed) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Allow installs from SpendSense'),
          content: const Text(
            'Android requires your permission before any app can install an '
            'APK. Tap Continue, enable "Allow from this source", then come '
            'back and tap Install again.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Not now'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (proceed == true) {
        await provider.requestInstallPermission();
      }
      return;
    }
    await provider.install();
  }

  static String _progressBody(DownloadProgress? progress) {
    if (progress == null) return 'Waiting for update bytes…';
    if (progress.lengthInconsistent) {
      return 'Server reported an inconsistent file size; verifying the full '
          'download after transfer completes.';
    }
    if (progress.isEncoded) {
      return 'Downloading compressed stream — total size will be verified '
          'once transfer finishes.';
    }
    if (progress.totalBytes == null || progress.totalBytes! <= 0) {
      return 'Downloading update (total size not provided by server).';
    }
    return 'Receiving APK over HTTPS. Integrity is verified after transfer '
        'completes.';
  }

  static String _progressSizeLabel(DownloadProgress? progress) {
    if (progress == null) return '0.0 MB';
    final recv = DownloadProgress.formatDecimalMb(progress.receivedBytes);
    final total = progress.totalBytes;
    if (total == null || total <= 0 || progress.lengthInconsistent) {
      return '$recv downloaded';
    }
    return '$recv / ${DownloadProgress.formatDecimalMb(total)}';
  }
}

class _RequiredNotice extends StatelessWidget {
  const _RequiredNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppGlyphIcon(Icons.shield_outlined,
              size: 18, color: AppColors.danger),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'This update is recommended for security. If you choose not to '
              'update now, SpendSense keeps working and your data stays '
              'exportable from Settings.',
              style: AppText.label(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final Widget? action;
  final double? progress;
  final bool indeterminateBar;
  final String? progressHeaderLeft;
  final String? progressHeaderRight;
  final bool showSpinner;
  final Color? tint;

  const _MessageCard({
    required this.icon,
    required this.title,
    required this.body,
    this.action,
    this.progress,
    this.indeterminateBar = false,
    this.progressHeaderLeft,
    this.progressHeaderRight,
    this.showSpinner = false,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    final color = tint ?? AppColors.brand;
    final hasProgressRow =
        progressHeaderLeft != null || progressHeaderRight != null;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppGlyphIcon(icon, color: color, size: 24),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppText.title(context)),
                    const SizedBox(height: AppSpacing.xs),
                    Text(body, style: AppText.body(context)),
                  ],
                ),
              ),
            ],
          ),
          if (hasProgressRow) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                if (progressHeaderLeft != null)
                  Text(
                    progressHeaderLeft!,
                    key: const Key('ota-progress-percent'),
                    style: AppText.amount(
                      context,
                      size: 14,
                      weight: FontWeight.w700,
                      color: AppColors.textPrimary(context),
                    ),
                  ),
                const Spacer(),
                if (progressHeaderRight != null)
                  Flexible(
                    child: Text(
                      progressHeaderRight!,
                      key: const Key('ota-progress-bytes'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption(context).copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: AppColors.textSecondary(context),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          if (progress != null || indeterminateBar) ...[
            if (!hasProgressRow) const SizedBox(height: AppSpacing.md),
            _SmoothDownloadBar(
              target: indeterminateBar ? null : progress,
              color: color,
            ),
          ],
          if (showSpinner) ...[
            const SizedBox(height: AppSpacing.md),
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: AppSpacing.lg),
            action!,
          ],
        ],
      ),
    );
  }
}

/// Smoothly interpolates strictly toward measured download progress without
/// ever animating past [target] or fabricating movement during a stall.
class _SmoothDownloadBar extends StatefulWidget {
  final double? target;
  final Color color;

  const _SmoothDownloadBar({required this.target, required this.color});

  @override
  State<_SmoothDownloadBar> createState() => _SmoothDownloadBarState();
}

class _SmoothDownloadBarState extends State<_SmoothDownloadBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  double _from = 0.0;
  double _to = 0.0;

  @override
  void initState() {
    super.initState();
    final initial = widget.target;
    if (initial != null) {
      _from = initial.clamp(0.0, 1.0);
      _to = _from;
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant _SmoothDownloadBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.target;
    if (next == null) {
      _controller.stop();
      return;
    }
    final clamped = next.clamp(0.0, 1.0);
    if (clamped == _to) return;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    final current = _from + (_to - _from) * _controller.value;
    // Never jump backwards past measured value unless a brand-new download reset.
    _from = clamped < current ? clamped : current;
    _to = clamped;
    if (reduced || _from == _to) {
      _controller.value = 1.0;
    } else {
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.target == null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: LinearProgressIndicator(
          minHeight: 8,
          backgroundColor: widget.color.withValues(alpha: 0.14),
          valueColor: AlwaysStoppedAnimation<Color>(widget.color),
        ),
      );
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final raw = _from +
            (_to - _from) * Curves.easeOutCubic.transform(_controller.value);
        // Never animate beyond the measured target value.
        final value = raw > _to ? _to : raw.clamp(0.0, 1.0);
        return ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: LinearProgressIndicator(
            key: const Key('ota-progress-bar'),
            value: value,
            minHeight: 8,
            backgroundColor: widget.color.withValues(alpha: 0.14),
            valueColor: AlwaysStoppedAnimation<Color>(widget.color),
          ),
        );
      },
    );
  }
}
