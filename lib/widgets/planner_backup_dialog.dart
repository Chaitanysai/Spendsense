import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../providers/planner_provider.dart';

class PlannerBackupDialog extends StatefulWidget {
  final PlannerProvider planner;
  const PlannerBackupDialog(this.planner, {super.key});
  @override
  State<PlannerBackupDialog> createState() => _PlannerBackupDialogState();
}

class _PlannerBackupDialogState extends State<PlannerBackupDialog> {
  final pass = TextEditingController(),
      confirm = TextEditingController(),
      data = TextEditingController();
  bool restore = false, busy = false, done = false;
  String? error;
  @override
  void dispose() {
    pass.dispose();
    confirm.dispose();
    data.dispose();
    super.dispose();
  }

  Future<void> run() async {
    if (busy) return;
    if (pass.text.trim().length < 12 ||
        (!restore && pass.text != confirm.text)) {
      setState(
          () => error = 'Use at least 12 characters and check the passphrase.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (restore) {
        await widget.planner.restorePlanner(data.text, pass.text);
      } else {
        final result = await widget.planner.exportPlanner(pass.text);
        if (!mounted) return;
        data.text = result;
      }
      if (mounted) {
        pass.clear();
        confirm.clear();
        setState(() => done = true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = widget.planner.hasLoadError
            ? 'Restore incomplete. Reopen SpendSense to recover.'
            : 'Check the passphrase and backup. The operation could not finish.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: !busy,
      child: AlertDialog(
          title: const Text('Encrypted planner backup'),
          scrollable: true,
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            if (!done) ...[
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Restore from backup'),
                  value: restore,
                  onChanged: busy
                      ? null
                      : (v) => setState(() {
                            restore = v;
                            error = null;
                            data.clear();
                            pass.clear();
                            confirm.clear();
                          })),
              Text(restore
                  ? 'Restore replaces bills, category budgets, alert thresholds and hidden bills. Transactions stay unchanged.'
                  : 'Save the encrypted text and your passphrase separately. A lost passphrase cannot be recovered. Transactions are backed up separately.'),
              if (restore)
                TextField(
                    controller: data,
                    enabled: !busy,
                    maxLines: 3,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration:
                        const InputDecoration(labelText: 'Encrypted backup')),
              for (final c in [pass, if (!restore) confirm])
                TextField(
                    controller: c,
                    enabled: !busy,
                    maxLength: 256,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    enableIMEPersonalizedLearning: false,
                    decoration: InputDecoration(
                        labelText: c == pass
                            ? 'Passphrase (12+ characters)'
                            : 'Confirm passphrase')),
              if (error != null) Text(error!),
              if (busy) const LinearProgressIndicator(),
            ] else if (restore)
              const Text('Planner restored.')
            else ...[
              const Text(
                  'Copy this encrypted backup and save it somewhere safe.'),
              TextField(controller: data, readOnly: true, maxLines: 3),
              TextButton(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: data.text));
                    if (mounted) {
                      setState(() => error = 'Encrypted backup copied.');
                    }
                  },
                  child: const Text('Copy encrypted backup')),
              if (error != null) Text(error!),
            ]
          ]),
          actions: [
            TextButton(
                onPressed: busy ? null : () => Navigator.pop(context),
                child: Text(done ? 'Done' : 'Cancel')),
            if (!done)
              FilledButton(
                  onPressed: busy ? null : run,
                  child: Text(restore ? 'Replace planner' : 'Create backup'))
          ]));
}
