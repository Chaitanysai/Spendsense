import 'package:flutter/material.dart';

import '../services/voice_payment/contacts_bridge.dart';
import '../services/voice_payment/upi_intent_bridge.dart';
import '../services/voice_payment/voice_command_parser.dart';
import '../services/voice_payment/voice_payment_controller.dart';
import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../utils/money_parser.dart';
import '../widgets/app_background.dart';
import '../widgets/app_button.dart';
import '../widgets/glass_card.dart';
import '../widgets/icon_well.dart';
import '../widgets/page_entry.dart';
import '../widgets/app_svg_icon.dart';

/// Voice payment flow: collects and confirms who, how much and which UPI ID,
/// then hands a `upi://pay` intent to a UPI app.
///
/// SpendSense never completes or verifies a payment; the app's answer is only
/// read conservatively.
class VoicePaymentScreen extends StatefulWidget {
  const VoicePaymentScreen(
      {super.key, this.contacts, this.voiceInput, this.upi});

  static const routeName = '/voice-payment';

  /// Injectable for tests. Defaults to the real Android contacts bridge.
  final ContactsBridge? contacts;

  /// Optional speech source. No speech engine ships with the app, so when this
  /// is null the screen offers typed commands only.
  final VoiceInputSource? voiceInput;

  /// Injectable for tests. Defaults to the real Android intent bridge.
  final UpiIntentBridge? upi;

  @override
  State<VoicePaymentScreen> createState() => _VoicePaymentScreenState();
}

class _VoicePaymentScreenState extends State<VoicePaymentScreen> {
  late final VoicePaymentController _c;
  final _command = TextEditingController();

  @override
  void initState() {
    super.initState();
    _c = VoicePaymentController(
      contacts: widget.contacts ?? ContactsBridge(),
      voiceInput: widget.voiceInput,
      upi: widget.upi ?? UpiIntentBridge(),
    )..addListener(_onChange);
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_onChange);
    _c.dispose();
    _command.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _command.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    _c.submit(text);
  }

  void _startOver() {
    _command.clear();
    _c.reset();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffold(context),
      appBar: AppBar(
        title: const Text('Prepare a payment'),
        backgroundColor: Colors.transparent,
        actions: [
          if (_c.phase != VoicePaymentPhase.empty &&
              _c.phase != VoicePaymentPhase.cancelled)
            TextButton(
              onPressed: _c.cancel,
              child: const Text('Cancel'),
            ),
        ],
      ),
      body: AppBackground(
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.lg,
              AppSpacing.page,
              AppSpacing.xxl + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: PageEntrance(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Banner(),
                  const SizedBox(height: AppSpacing.xl),
                  if (_c.phase == VoicePaymentPhase.confirmed)
                    _Done(c: _c, onNew: _startOver)
                  else if (_c.phase == VoicePaymentPhase.cancelled)
                    _Cancelled(
                        onNew: _startOver, uncertain: _c.cancellationUncertain)
                  else ...[
                    _CommandCard(
                      controller: _command,
                      c: _c,
                      onSubmit: _submit,
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    _body(),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    switch (_c.phase) {
      case VoicePaymentPhase.empty:
        return _Message(
          icon: _c.canListen ? Icons.mic_none_rounded : Icons.edit_note_rounded,
          title: 'Say or type a payment',
          body: 'Try "send 500 to Rahul for lunch". We find the contact, '
              'then you add and confirm their UPI ID.',
        );
      case VoicePaymentPhase.listening:
        return _Message(
          icon: Icons.graphic_eq_rounded,
          title: 'Listening',
          body: 'Say who to pay and how much.',
          busy: true,
        );
      case VoicePaymentPhase.parsing:
        return _Message(
          icon: Icons.edit_note_rounded,
          title: 'Reading your command',
          busy: true,
        );
      case VoicePaymentPhase.lookingUp:
        return _Message(
          icon: Icons.person_search_rounded,
          title: 'Looking up "${_c.recipientQuery}"',
          body: 'Searching your contacts for this name only.',
          busy: true,
        );
      case VoicePaymentPhase.invalidCommand:
        return _Message(
          icon: Icons.report_gmailerrorred_rounded,
          title: "That command can't be used",
          body: _issueText(_c.issues),
          actionLabel: 'Edit command',
          onAction: _c.reset,
        );
      case VoicePaymentPhase.permissionDenied:
        return _Message(
          icon: Icons.contacts_outlined,
          title: 'Contacts access is off',
          body: _c.permissionPermanentlyDenied
              ? 'Turn on Contacts for SpendSense in Settings to find '
                  '"${_c.recipientQuery}", or continue with the name only.'
              : 'Allow Contacts to find "${_c.recipientQuery}", or continue '
                  'with the name only.',
          actionLabel: _c.permissionPermanentlyDenied
              ? 'Open settings'
              : 'Allow contacts',
          onAction:
              _c.permissionPermanentlyDenied ? _c.openSettings : _c.retryLookup,
          secondaryLabel: 'Use name only',
          onSecondary: _c.useTypedRecipient,
        );
      case VoicePaymentPhase.noMatch:
        return _Message(
          icon: Icons.person_off_outlined,
          title: 'No contact named "${_c.recipientQuery}"',
          body: 'Check the spelling, or continue with this name and enter '
              'their UPI ID yourself.',
          actionLabel: 'Use "${_c.recipientQuery}"',
          onAction: _c.useTypedRecipient,
          secondaryLabel: 'Edit command',
          onSecondary: _c.reset,
        );
      case VoicePaymentPhase.error:
        return _Message(
          icon: Icons.error_outline_rounded,
          title: "Couldn't complete the lookup",
          body: 'Nothing was saved. Try again, or continue with the name only.',
          actionLabel: 'Try again',
          onAction: _c.recipientQuery.isEmpty ? _c.reset : _c.retryLookup,
          secondaryLabel: _c.recipientQuery.isEmpty ? null : 'Use name only',
          onSecondary: _c.recipientQuery.isEmpty ? null : _c.useTypedRecipient,
        );
      case VoicePaymentPhase.selectContact:
        return _ContactList(c: _c);
      case VoicePaymentPhase.details:
        return _Details(key: const ValueKey('details'), c: _c);
      case VoicePaymentPhase.cancelled:
      case VoicePaymentPhase.confirmed:
        return const SizedBox.shrink();
    }
  }

  static String _issueText(List<VoiceCommandIssue> issues) {
    if (issues.contains(VoiceCommandIssue.notPaymentCommand)) {
      return 'This does not look like a payment. Try "send 500 to Rahul".';
    }
    if (issues.contains(VoiceCommandIssue.missingAmount) &&
        issues.contains(VoiceCommandIssue.missingRecipient)) {
      return 'Add an amount and who to pay, like "send 500 to Rahul".';
    }
    if (issues.contains(VoiceCommandIssue.missingRecipient)) {
      return 'Say who to pay, like "send 500 to Rahul".';
    }
    if (issues.contains(VoiceCommandIssue.ambiguousRecipient)) {
      return 'More than one person was named. Name a single recipient.';
    }
    if (issues.contains(VoiceCommandIssue.amountTooLarge)) {
      return 'That amount is above the ₹1,00,000 limit. Use a smaller amount.';
    }
    if (issues.contains(VoiceCommandIssue.unsupportedCurrency)) {
      return 'Only rupees are supported. Say the amount in rupees.';
    }
    if (issues.contains(VoiceCommandIssue.ambiguousAmount)) {
      return 'More than one amount was found. Say a single amount.';
    }
    if (issues.contains(VoiceCommandIssue.noteTooLong)) {
      return 'The note is too long. Keep it under '
          '${VoiceCommandParser.maxNoteLength} characters.';
    }
    if (issues.contains(VoiceCommandIssue.missingAmount) ||
        issues.contains(VoiceCommandIssue.invalidAmount)) {
      return 'The amount is missing or invalid. Say it like "500" or "249.50".';
    }
    return 'Edit the command and try again.';
  }
}

// ── Pieces ─────────────────────────────────────────────────────────────────

class _Banner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconWell(icon: Icons.fact_check_outlined, color: AppColors.azure),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              'You check the details here, then your UPI app opens. No payment '
              'is started until you pay there, and SpendSense never sees your '
              'UPI PIN.',
              style: AppText.bodySmall(context)
                  .copyWith(color: AppColors.textPrimary(context)),
            ),
          ),
        ],
      ),
    );
  }
}

class _CommandCard extends StatelessWidget {
  const _CommandCard(
      {required this.controller, required this.c, required this.onSubmit});
  final TextEditingController controller;
  final VoicePaymentController c;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final busy = c.phase == VoicePaymentPhase.parsing ||
        c.phase == VoicePaymentPhase.lookingUp ||
        c.phase == VoicePaymentPhase.listening;
    return GlassCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Payment command', style: AppText.title(context)),
          const SizedBox(height: AppSpacing.md),
          TextField(
            key: const Key('vp_command'),
            controller: controller,
            enabled: !busy,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => onSubmit(),
            decoration: const InputDecoration(
              hintText: 'e.g. send 500 to Rahul',
              prefixIcon: AppGlyphIcon(Icons.record_voice_over_outlined),
            ),
          ),
          if (c.command.isNotEmpty && !busy) ...[
            const SizedBox(height: AppSpacing.md),
            Text('Understood as', style: AppText.caption(context)),
            const SizedBox(height: AppSpacing.xs),
            Text('"${c.command}"',
                key: const Key('vp_recognized'),
                style: AppText.bodyStrong(context)),
          ],
          const SizedBox(height: AppSpacing.lg),
          AppPrimaryButton(
            label: 'Find recipient',
            icon: Icons.search_rounded,
            loading: busy,
            onPressed: busy ? null : onSubmit,
          ),
          if (c.canListen) ...[
            const SizedBox(height: AppSpacing.sm),
            AppGhostButton(
              label: 'Speak instead',
              icon: Icons.mic_rounded,
              onPressed: busy ? null : c.listen,
            ),
          ],
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    this.body,
    this.busy = false,
    this.actionLabel,
    this.onAction,
    this.secondaryLabel,
    this.onSecondary,
  });
  final IconData icon;
  final String title;
  final String? body;
  final bool busy;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconWell(icon: icon, color: AppColors.brandInk(context)),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: Text(title, style: AppText.title(context))),
              if (busy)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          if (body != null) ...[
            const SizedBox(height: AppSpacing.md),
            Text(body!,
                style: AppText.body(context)
                    .copyWith(color: AppColors.textSecondary(context))),
          ],
          if (actionLabel != null) ...[
            const SizedBox(height: AppSpacing.lg),
            AppPrimaryButton(label: actionLabel!, onPressed: onAction),
          ],
          if (secondaryLabel != null) ...[
            const SizedBox(height: AppSpacing.sm),
            AppGhostButton(label: secondaryLabel!, onPressed: onSecondary),
          ],
        ],
      ),
    );
  }
}

class _ContactList extends StatelessWidget {
  const _ContactList({required this.c});
  final VoicePaymentController c;

  @override
  Widget build(BuildContext context) {
    final multiple = c.matches.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          multiple
              ? '${c.matches.length} contacts match "${c.recipientQuery}"'
              : 'One contact matches "${c.recipientQuery}"',
          style: AppText.title(context),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          multiple
              ? 'Choose the person you mean. Nothing is chosen for you.'
              : 'A matching name does not confirm who this is. Select the '
                  'contact to continue.',
          style: AppText.bodySmall(context)
              .copyWith(color: AppColors.textSecondary(context)),
        ),
        const SizedBox(height: AppSpacing.md),
        for (final m in c.matches) ...[
          GlassCard(
            key: Key('vp_contact_${m.id}'),
            onTap: () => c.selectContact(m),
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Semantics(
              button: true,
              label: 'Select ${m.displayName}',
              excludeSemantics: true,
              child: Row(
                children: [
                  IconWell(
                      icon: Icons.person_outline_rounded,
                      color: AppColors.brandInk(context)),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.displayName, style: AppText.bodyStrong(context)),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          m.phones.map((p) => p.masked).join(', '),
                          style: AppText.caption(context).copyWith(
                              color: AppColors.textSecondary(context)),
                        ),
                      ],
                    ),
                  ),
                  const AppGlyphIcon(Icons.chevron_right_rounded),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Text(
            'None of these? Continue with "${c.recipientQuery}" as a typed '
            'name, without a contact.',
            style: AppText.caption(context)
                .copyWith(color: AppColors.textSecondary(context)),
          ),
        ),
        AppGhostButton(
          label: 'Use typed name',
          onPressed: c.useTypedRecipient,
        ),
      ],
    );
  }
}

class _Details extends StatefulWidget {
  const _Details({super.key, required this.c});
  final VoicePaymentController c;

  @override
  State<_Details> createState() => _DetailsState();
}

class _DetailsState extends State<_Details> {
  late final _amount = TextEditingController(text: widget.c.amountText);
  late final _note = TextEditingController(text: widget.c.note);
  late final _upi = TextEditingController(text: widget.c.upiId);

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    _upi.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final r = c.recipient!;
    final contact = r.contact;
    final status = c.upiStatus;
    final amountErr =
        c.amountText.isEmpty && !_amountTouched ? null : c.amountError;
    final minor = c.amountError == null ? _safePaise(c.amountText) : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Recipient', style: AppText.title(context)),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  IconWell(
                      icon: Icons.person_outline_rounded,
                      color: AppColors.brandInk(context)),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.displayName,
                            key: const Key('vp_recipient_name'),
                            style: AppText.bodyStrong(context)),
                        if (contact != null)
                          for (final p in contact.phones.take(1))
                            Text('Phone ${p.masked}',
                                key: const Key('vp_recipient_phone'),
                                style: AppText.caption(context).copyWith(
                                    color: AppColors.textSecondary(context)))
                        else
                          Text('Typed name, not from your contacts',
                              style: AppText.caption(context).copyWith(
                                  color: AppColors.textSecondary(context))),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'A name or phone number does not prove who owns a UPI ID.',
                style: AppText.caption(context)
                    .copyWith(color: AppColors.textSecondary(context)),
              ),
              const SizedBox(height: AppSpacing.sm),
              AppGhostButton(
                  label: 'Change recipient', onPressed: c.changeRecipient),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        GlassCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Amount', style: AppText.title(context)),
              const SizedBox(height: AppSpacing.md),
              TextField(
                key: const Key('vp_amount'),
                controller: _amount,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                style: AppText.amount(context),
                onChanged: (v) {
                  _amountTouched = true;
                  c.setAmountText(v);
                },
                decoration: InputDecoration(
                  prefixText: '₹ ',
                  errorText: amountErr,
                  errorMaxLines: 2,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text('Note (optional)', style: AppText.title(context)),
              const SizedBox(height: AppSpacing.md),
              TextField(
                key: const Key('vp_note'),
                controller: _note,
                onChanged: c.setNote,
                decoration: InputDecoration(
                  hintText: 'e.g. lunch',
                  errorText: c.noteError,
                  errorMaxLines: 2,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        GlassCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('UPI ID', style: AppText.title(context)),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Enter the ID the recipient gave you. It is never worked out '
                'from their phone number.',
                style: AppText.bodySmall(context)
                    .copyWith(color: AppColors.textSecondary(context)),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                key: const Key('vp_upi'),
                controller: _upi,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                enableSuggestions: false,
                onChanged: c.setUpiId,
                decoration: InputDecoration(
                  hintText: 'name@bank',
                  errorText: status == UpiIdStatus.invalidFormat
                      ? 'This is not a valid UPI ID. Use a form like name@bank.'
                      : null,
                  errorMaxLines: 2,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _UpiStatusChip(status: status),
              if (status == UpiIdStatus.unconfirmed) ...[
                const SizedBox(height: AppSpacing.md),
                AppGhostButton(
                  label: 'Confirm this UPI ID is correct',
                  icon: Icons.check_rounded,
                  onPressed: c.confirmUpiId,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        _Summary(c: c, paise: minor),
      ],
    );
  }

  bool _amountTouched = false;

  static int? _safePaise(String s) {
    try {
      return parseRupeesToPaise(s);
    } on MoneyParseException {
      return null;
    }
  }
}

class _UpiStatusChip extends StatelessWidget {
  const _UpiStatusChip({required this.status});
  final UpiIdStatus status;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, String text, Color tone) = switch (status) {
      UpiIdStatus.none => (
          Icons.help_outline_rounded,
          'No UPI ID entered',
          AppColors.warningColor(context)
        ),
      UpiIdStatus.invalidFormat => (
          Icons.error_outline_rounded,
          'Invalid format',
          AppColors.danger
        ),
      UpiIdStatus.unconfirmed => (
          Icons.warning_amber_rounded,
          'Unverified. Not yet confirmed by you',
          AppColors.warningColor(context)
        ),
      UpiIdStatus.confirmedByUser => (
          Icons.verified_user_outlined,
          'Confirmed by you. Not verified by a bank',
          AppColors.brandInk(context)
        ),
    };
    final ink = AppColors.inkOnWash(context, tone);
    return Container(
      key: Key('vp_upi_status_${status.name}'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: AppColors.wash(context, tone),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: tone.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          AppGlyphIcon(icon, size: AppSpacing.wellGlyph, color: ink),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              text,
              style: AppText.label(context).copyWith(
                color: ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.c, required this.paise});
  final VoicePaymentController c;
  final int? paise;

  @override
  Widget build(BuildContext context) {
    final r = c.recipient!;
    final blockers = c.missingDetails
        .where((m) => !m.startsWith('Tick'))
        .toList(growable: false);
    return GlassCard(
      key: const Key('vp_summary'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Review before you continue', style: AppText.title(context)),
          const SizedBox(height: AppSpacing.md),
          _Row('Recipient', r.displayName),
          if (r.contact != null && r.contact!.phones.isNotEmpty)
            _Row('Phone', r.contact!.phones.first.masked),
          _Row('UPI ID', c.upiId.isEmpty ? 'Not entered' : c.upiId),
          _Row(
              'UPI ID status',
              switch (c.upiStatus) {
                UpiIdStatus.confirmedByUser => 'Confirmed by you',
                UpiIdStatus.unconfirmed => 'Unverified',
                UpiIdStatus.invalidFormat => 'Invalid',
                UpiIdStatus.none => 'Missing',
              }),
          _Row('Amount', paise == null ? 'Not set' : formatPaise(paise!)),
          _Row('Note', c.note.trim().isEmpty ? 'None' : c.note.trim()),
          const SizedBox(height: AppSpacing.sm),
          Divider(height: 1, color: AppColors.border(context)),
          const SizedBox(height: AppSpacing.sm),
          Material(
            type: MaterialType.transparency,
            child: CheckboxListTile(
              key: const Key('vp_ack'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: c.acknowledged,
              onChanged: (v) => c.setAcknowledged(v ?? false),
              title: Text(
                'I checked the recipient, UPI ID and amount.',
                style: AppText.body(context),
              ),
            ),
          ),
          if (blockers.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            for (final b in blockers)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Text('• $b',
                    key: const Key('vp_blocker'),
                    style: AppText.bodySmall(context)
                        .copyWith(color: AppColors.textPrimary(context))),
              ),
          ],
          const SizedBox(height: AppSpacing.md),
          AppPrimaryButton(
            label: 'Confirm details',
            icon: Icons.check_circle_outline_rounded,
            onPressed: c.canConfirm
                ? () {
                    if (!c.canConfirm) return;
                    c.confirm();
                    c.launchPayment();
                  }
                : null,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppGhostButton(label: 'Cancel', onPressed: c.cancel),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Text(label,
                style: AppText.caption(context)
                    .copyWith(color: AppColors.textSecondary(context))),
          ),
          Expanded(child: Text(value, style: AppText.bodyStrong(context))),
        ],
      ),
    );
  }
}

class _Done extends StatelessWidget {
  const _Done({required this.c, required this.onNew});
  final VoicePaymentController c;
  final VoidCallback onNew;

  /// The conservative status line. A classification reason is preferred; with
  /// nothing at all, say plainly that SpendSense itself started nothing.
  String get _status {
    final error = c.launchError;
    if (error != null) return 'No payment has been started. $error';
    final classification = c.launchClassification;
    if (classification != null) return classification.reason;
    return 'No payment was started by SpendSense. Check your bank for any '
        'transaction.';
  }

  @override
  Widget build(BuildContext context) {
    final p = c.prepared;
    final summary = p == null
        ? 'Details are ready.'
        : '${formatPaise(p.amountMinor)} to ${p.recipient.displayName} '
            '(${p.upiId}).';
    return _Message(
      icon: Icons.fact_check_outlined,
      title: 'Details confirmed',
      busy: c.isLaunching,
      body: '$summary\n\n$_status',
      actionLabel: 'Prepare another',
      onAction: onNew,
    );
  }
}

class _Cancelled extends StatelessWidget {
  const _Cancelled({required this.onNew, required this.uncertain});
  final VoidCallback onNew;
  final bool uncertain;

  @override
  Widget build(BuildContext context) {
    return _Message(
      icon: Icons.cancel_outlined,
      title: 'Cancelled',
      body: uncertain
          ? 'A UPI app may already have been opened. Check your bank before '
              'trying again. Contact details were discarded.'
          : 'Nothing was saved or sent. Contact details were discarded.',
      actionLabel: 'Start over',
      onAction: onNew,
    );
  }
}
