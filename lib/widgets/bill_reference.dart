import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/recurring_plan.dart';

const billLabels = <String, String>{
  'Electricity': 'USC / Consumer number',
  'Broadband': 'Account / Customer ID',
  'Water': 'Consumer number',
  'Gas': 'Consumer ID',
  'Mobile': 'Mobile / Account number',
  'DTH': 'Subscriber ID',
  'Loan / EMI': 'Loan account number',
  'Insurance': 'Policy number',
  'Credit card': 'Masked card reference',
  'Subscription': 'Subscription / Account ID'
};
String referenceLabel(String category) =>
    billLabels[category] ?? 'Reference number';

class BillReference extends StatefulWidget {
  final RecurringPlan plan;
  const BillReference(this.plan, {super.key});
  @override
  State<BillReference> createState() => _BillReferenceState();
}

class _BillReferenceState extends State<BillReference>
    with WidgetsBindingObserver {
  bool visible = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && visible) {
      setState(() => visible = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(referenceLabel(widget.plan.category)),
        Text(visible ? widget.plan.identifier! : '••••••'),
        Wrap(children: [
          TextButton(
              onPressed: () => setState(() => visible = !visible),
              child: Text(visible ? 'Hide' : 'Reveal')),
          if (visible)
            TextButton(
                onPressed: () async {
                  await Clipboard.setData(
                      ClipboardData(text: widget.plan.identifier!));
                  if (context.mounted) {
                    setState(() => visible = false);
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Reference copied')));
                  }
                },
                child: const Text('Copy reference'))
        ])
      ]);
}
