import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../providers/auto_sync_controller.dart';
import '../providers/transaction_provider.dart';
import '../services/auto_sync_settings.dart';
import '../services/email/gmail_email_source.dart';
import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../widgets/app_background.dart';
import '../widgets/app_button.dart';
import '../widgets/app_page_route.dart';
import '../widgets/app_squish_switch.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/glass_card.dart';
import '../widgets/icon_well.dart';
import '../widgets/sms_import_prompt.dart';
import 'email_import_screen.dart';

/// Settings screen for configurable automatic financial-message sync (SMS and
/// Gmail) backed by foreground timers, resume catch-up, and Android WorkManager.
class AutoSyncSettingsScreen extends StatefulWidget {
  const AutoSyncSettingsScreen({super.key});

  @override
  State<AutoSyncSettingsScreen> createState() => _AutoSyncSettingsScreenState();
}

class _AutoSyncSettingsScreenState extends State<AutoSyncSettingsScreen> {
  final _gmailSource = GmailEmailSource();
  bool _gmailConnected = false;
  bool _smsGranted = false;

  @override
  void initState() {
    super.initState();
    _refreshSourceReadiness();
  }

  Future<void> _refreshSourceReadiness() async {
    final gmailConsent = await _gmailSource.hasConsent();
    var smsOk = false;
    try {
      smsOk = (await Permission.sms.status).isGranted;
    } catch (_) {
      smsOk = false;
    }
    if (!mounted) return;
    setState(() {
      _gmailConnected = gmailConsent;
      _smsGranted = smsOk;
    });
  }

  Future<bool> _confirmEnableSms() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Enable automatic SMS sync?'),
        content: const Text(
          'SpendSense requests Android\'s read-only SMS permission (READ_SMS) '
          'to scan your inbox on this device for bank and UPI debit alerts.\n\n'
          '• SpendSense does not request RECEIVE_SMS and cannot send or delete SMS.\n'
          '• New records do not store raw SMS message bodies.\n'
          '• Existing transactions and your manual edits are preserved.\n'
          '• Confirmed SMS/Gmail duplicates are not double-counted; ambiguous '
          'matches are retained for review.\n'
          '• You can turn this off or revoke READ_SMS in Android Settings at any time.\n\n'
          'If you opt in to cloud AI parsing separately in SMS parsing AI keys, '
          'low-confidence alerts follow that consent.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Enable SMS sync'),
          ),
        ],
      ),
    );
    return accepted == true;
  }

  Future<bool> _confirmEnableGmail() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Enable automatic Gmail sync?'),
        content: const Text(
          'SpendSense uses Google\'s read-only Gmail scope (gmail.readonly) '
          'to check allowlisted bank sender domains directly on this device.\n\n'
          '• SpendSense cannot send, delete, or modify email.\n'
          '• Raw email bodies are not stored in the encrypted ledger.\n'
          '• Background workers never show interactive sign-in prompts.\n'
          '• If Gmail authorization expires or you are offline, the sync fails '
          'visibly and never marks an empty run as successful.\n'
          '• You can disable or disconnect Gmail at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    return accepted == true;
  }

  Future<void> _toggleSms(AutoSyncController controller, bool next) async {
    if (!next) {
      await controller.setSmsEnabled(false);
      return;
    }
    if (!await _confirmEnableSms()) return;
    if (!mounted) return;
    await controller.setSmsEnabled(true);
    await _refreshSourceReadiness();
    if (!mounted) return;
    final tx = context.read<TransactionProvider>();
    if (!tx.hasSmsScanStartDate) {
      await SmsImportPrompt.show(context);
    }
  }

  Future<void> _toggleGmail(AutoSyncController controller, bool next) async {
    if (!next) {
      await controller.setGmailEnabled(false);
      return;
    }
    if (!await _confirmEnableGmail()) return;
    if (!mounted) return;
    final hasConsent = await _gmailSource.hasConsent();
    if (!mounted) return;
    await controller.setGmailEnabled(true);
    if (!hasConsent && mounted) {
      await Navigator.push(
        context,
        AppPageRoute(builder: (_) => const EmailImportScreen()),
      );
    }
    await _refreshSourceReadiness();
  }

  Future<void> _selectSmsInterval(
    AutoSyncController controller,
    AutoSyncInterval option,
  ) async {
    if (option == AutoSyncInterval.off) {
      await controller.setSmsInterval(AutoSyncInterval.off);
      return;
    }
    if (!controller.config.smsEnabled) {
      if (!await _confirmEnableSms()) return;
    }
    await controller.setSmsInterval(option);
    await _refreshSourceReadiness();
  }

  Future<void> _selectGmailInterval(
    AutoSyncController controller,
    AutoSyncInterval option,
  ) async {
    if (option == AutoSyncInterval.off) {
      await controller.setGmailInterval(AutoSyncInterval.off);
      return;
    }
    if (!controller.config.gmailEnabled) {
      if (!await _confirmEnableGmail()) return;
      if (!mounted) return;
      final hasConsent = await _gmailSource.hasConsent();
      await controller.setGmailInterval(option);
      if (!hasConsent && mounted) {
        await Navigator.push(
          context,
          AppPageRoute(builder: (_) => const EmailImportScreen()),
        );
      }
      await _refreshSourceReadiness();
      return;
    }
    await controller.setGmailInterval(option);
  }

  Future<void> _syncNow(AutoSyncController controller) async {
    if (!controller.config.hasAnySource) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enable SMS or Gmail below before running Sync now.'),
        ),
      );
      return;
    }
    final result = await controller.syncNow();
    await _refreshSourceReadiness();
    if (!mounted) return;
    final message = switch (result.status) {
      AutoSyncStatus.busy => 'Another sync is already running.',
      AutoSyncStatus.succeeded => _successSummary(result),
      AutoSyncStatus.partialFailure =>
        'Sync partially completed. Check the error details below.',
      _ => result.smsError ?? result.gmailError ?? result.status.label,
    };
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _successSummary(AutoSyncRunResult result) {
    final imported =
        (result.smsReport?.imported ?? 0) + (result.gmailReport?.imported ?? 0);
    final dupes = (result.smsReport?.duplicates ?? 0) +
        (result.gmailReport?.duplicates ?? 0);
    if (imported > 0 || dupes > 0) {
      return 'Sync complete · $imported imported, $dupes duplicate(s) skipped';
    }
    return 'Sync complete · no new transactions';
  }

  String _formatTime(DateTime? time) {
    if (time == null) return 'Never';
    return DateFormat('dd MMM yyyy · HH:mm').format(time.toLocal());
  }

  String _formatApproxNext(DateTime? time, AutoSyncInterval effective) {
    if (!effective.isEnabled) return 'Off (manual only)';
    if (time == null) return 'Approx. after next trigger (OS may defer)';
    return 'Approx. ${DateFormat('dd MMM · HH:mm').format(time.toLocal())} '
        '(OS may defer)';
  }

  Color _statusColor(BuildContext context, AutoSyncStatus status) {
    return switch (status) {
      AutoSyncStatus.succeeded => AppColors.incomeGreen,
      AutoSyncStatus.running => AppColors.brandInk(context),
      AutoSyncStatus.idle => AppColors.textSecondary(context),
      AutoSyncStatus.busy => AppColors.warning,
      _ => AppColors.danger,
    };
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AutoSyncController>();
    final config = controller.config;
    final snap = controller.snapshot;
    final statusColor = _statusColor(context, snap.status);
    final smsEffective = config.effectiveSmsInterval;
    final gmailEffective = config.effectiveGmailInterval;

    return Scaffold(
      backgroundColor: AppColors.scaffold(context),
      appBar: AppBar(
        title: const Text('Automatic sync'),
        backgroundColor: Colors.transparent,
      ),
      body: AppBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.sm,
            AppSpacing.page,
            AppSpacing.xxl,
          ),
          children: [
            _sectionLabel(context, 'STATUS & SUMMARY'),
            const SizedBox(height: AppSpacing.sm),
            GlassCard(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: statusColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          snap.status.label,
                          style: AppText.title(context)
                              .copyWith(color: statusColor),
                        ),
                      ),
                      if (controller.isRunning)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _metaRow(
                    context,
                    'Last attempted sync',
                    _formatTime(snap.lastAttemptAt),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  _metaRow(
                    context,
                    'SMS last success',
                    _formatTime(snap.lastSmsSuccessAt),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  _metaRow(
                    context,
                    'Gmail last success',
                    _formatTime(snap.lastGmailSuccessAt),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  _metaRow(
                    context,
                    'Next SMS check',
                    _formatApproxNext(snap.nextSmsApproxAt, smsEffective),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  _metaRow(
                    context,
                    'Next Gmail check',
                    _formatApproxNext(snap.nextGmailApproxAt, gmailEffective),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Divider(height: 1, color: AppColors.divider(context)),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: _statTile(
                          context,
                          'IMPORTED',
                          '${snap.totalImported}',
                        ),
                      ),
                      Expanded(
                        child: _statTile(
                          context,
                          'DUPLICATES',
                          '${snap.totalDuplicates}',
                        ),
                      ),
                      Expanded(
                        child: _statTile(
                          context,
                          'REVIEW',
                          '${snap.totalAmbiguous}',
                        ),
                      ),
                    ],
                  ),
                  if (snap.smsError != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    _errorBox(
                      context,
                      'SMS (${snap.smsStatus.label}): ${snap.smsError}',
                      actionLabel:
                          snap.smsStatus == AutoSyncStatus.permissionDenied
                              ? 'Open app settings'
                              : null,
                      onAction:
                          snap.smsStatus == AutoSyncStatus.permissionDenied
                              ? openAppSettings
                              : null,
                    ),
                  ],
                  if (snap.gmailError != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _errorBox(
                      context,
                      'Gmail (${snap.gmailStatus.label}): ${snap.gmailError}',
                      actionLabel:
                          (snap.gmailStatus == AutoSyncStatus.authExpired ||
                                  snap.gmailStatus ==
                                      AutoSyncStatus.consentRequired ||
                                  snap.gmailError!.contains('Email import'))
                              ? 'Open Email import'
                              : null,
                      onAction:
                          (snap.gmailStatus == AutoSyncStatus.authExpired ||
                                  snap.gmailStatus ==
                                      AutoSyncStatus.consentRequired ||
                                  snap.gmailError!.contains('Email import'))
                              ? () async {
                                  await Navigator.push(
                                    context,
                                    AppPageRoute(
                                      builder: (_) => const EmailImportScreen(),
                                    ),
                                  );
                                  await _refreshSourceReadiness();
                                }
                              : null,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  AppPrimaryButton(
                    label: 'Sync now',
                    icon: Icons.sync_rounded,
                    loading: controller.isRunning,
                    onPressed: controller.isRunning
                        ? null
                        : () => _syncNow(controller),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
            _sectionLabel(context, 'SMS BACKGROUND SYNC'),
            const SizedBox(height: AppSpacing.sm),
            GlassCard(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppSquishSwitchTile(
                    domain: 'sync',
                    contentPadding: EdgeInsets.zero,
                    leading: IconWell(
                      icon: Icons.sms_outlined,
                      color: AppColors.azure,
                    ),
                    title: 'SMS automatic sync',
                    subtitle: _smsGranted
                        ? 'READ_SMS granted · works offline'
                        : 'Requires READ_SMS permission',
                    value: config.smsEnabled && config.enabled,
                    onChanged: (v) => _toggleSms(controller, v),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'SMS frequency · default 1 hour',
                    style: AppText.label(context),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      for (final option in AutoSyncInterval.values)
                        ChoiceChip(
                          key: ValueKey('sms-interval-${option.minutes}'),
                          label: Text(option.shortLabel),
                          selected: smsEffective == option,
                          onSelected: (_) =>
                              _selectSmsInterval(controller, option),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
            _sectionLabel(context, 'GMAIL BACKGROUND SYNC'),
            const SizedBox(height: AppSpacing.sm),
            GlassCard(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppSquishSwitchTile(
                    domain: 'sync',
                    contentPadding: EdgeInsets.zero,
                    leading: IconWell(
                      icon: Icons.mail_outlined,
                      color: AppColors.azure,
                    ),
                    title: 'Gmail automatic sync',
                    subtitle: _gmailConnected
                        ? 'Read-only Gmail consent active · requires network'
                        : 'Requires Gmail read-only consent',
                    value: config.gmailEnabled && config.enabled,
                    onChanged: (v) => _toggleGmail(controller, v),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Gmail frequency · default 1 hour',
                    style: AppText.label(context),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      for (final option in AutoSyncInterval.values)
                        ChoiceChip(
                          key: ValueKey('gmail-interval-${option.minutes}'),
                          label: Text(option.shortLabel),
                          selected: gmailEffective == option,
                          onSelected: (_) =>
                              _selectGmailInterval(controller, option),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
            _sectionLabel(context, 'ANDROID SCHEDULING LIMITS'),
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: AppColors.brand.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(
                  color: AppColors.brand.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppGlyphIcon(
                    Icons.info_outline_rounded,
                    color: AppColors.brand,
                    size: 20,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      'Exact timing and immediate delivery are not guaranteed '
                      'on Android. Background sync uses WorkManager with no '
                      'exact alarms, no permanent notification, no foreground '
                      'service, and no battery-optimization exemption.\n\n'
                      'WorkManager supports background runs when the screen is '
                      'locked, the app process is reclaimed, or the device '
                      'restarts (once storage is unlocked), with a 15-minute '
                      'minimum interval. Android force-stop pauses scheduled '
                      'work until you reopen SpendSense. Doze, App Standby, '
                      'OEM battery savers, network availability (Gmail), and '
                      'expired OAuth tokens may defer or halt background runs.',
                      style: AppText.bodySmall(context).copyWith(height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statTile(BuildContext context, String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.overline(context)),
          const SizedBox(height: 2),
          Text(value, style: AppText.title(context)),
        ],
      );

  Widget _sectionLabel(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.only(left: 2),
        child: Text(text, style: AppText.overline(context)),
      );

  Widget _metaRow(BuildContext context, String label, String value) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: AppText.bodySmall(context)),
          const SizedBox(width: AppSpacing.md),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppText.label(context),
            ),
          ),
        ],
      );

  Widget _errorBox(
    BuildContext context,
    String text, {
    String? actionLabel,
    VoidCallback? onAction,
  }) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.danger.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppColors.danger.withValues(alpha: 0.30)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text,
              style: AppText.bodySmall(context)
                  .copyWith(color: AppColors.danger, height: 1.35),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppSpacing.xs),
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(actionLabel),
              ),
            ],
          ],
        ),
      );
}
