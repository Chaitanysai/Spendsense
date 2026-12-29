import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/transaction_model.dart';
import '../providers/period_provider.dart';
import '../providers/transaction_provider.dart';
import '../services/sound_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../utils/budget_math.dart';
import '../utils/category_style.dart';
import '../utils/money_parser.dart';
import '../widgets/amount_hero_field.dart';
import '../widgets/app_button.dart';
import '../widgets/app_sheet.dart';
import '../widgets/category_chip_picker.dart';
import '../widgets/pressable.dart';
import '../widgets/sound_scope.dart';
import '../widgets/transaction_type_toggle.dart';import '../widgets/app_svg_icon.dart';


/// Presents the shared transaction form as a modal sheet.
Future<void> showAddTransactionSheet(
  BuildContext context, {
  TransactionType initialType = TransactionType.expense,
}) {
  return showAppSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (_) =>
        AddTransactionScreen(initialType: initialType, asSheet: true),
  );
}

class AddTransactionScreen extends StatefulWidget {
  const AddTransactionScreen({
    super.key,
    this.initialType = TransactionType.expense,
    this.asSheet = false,
  });

  final TransactionType initialType;
  final bool asSheet;

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  final _amountController = TextEditingController();
  final _merchantController = TextEditingController();
  final _notesController = TextEditingController();

  String _category = 'Food';
  DateTime _selectedDate = DateTime.now();
  bool _saving = false;
  bool _alertDismissed = false;

  String? _amountError;
  late TransactionType _type = widget.initialType;

  bool get _isIncome => _type == TransactionType.income;

  void _setType(TransactionType next) {
    if (_type == next) return;
    SoundScope.play(context, SoundEventType.selectionChanged);
    setState(() {
      _type = next;
      _category = next == TransactionType.income ? 'Income' : 'Food';
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isAfter(now) ? now : _selectedDate,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          now.hour,
          now.minute,
        );
      });
    }
  }

  Future<void> _pickCategory() async {
    FocusScope.of(context).unfocus();
    final picked = await showAppSheet<String>(
      context: context,
      backgroundColor: AppColors.surfaceColor(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.lg,
          AppSpacing.page,
          AppSpacing.xxl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SheetGrabber(),
            Text('Choose category', style: AppText.h2(ctx)),
            const SizedBox(height: AppSpacing.md),
            CategoryChipPicker(
              selected: _category,
              onSelect: (c) {
                SoundScope.play(ctx, SoundEventType.selectionChanged);
                Navigator.pop(ctx, c);
              },
            ),
          ],
        ),
      ),
    );
    if (picked != null && mounted && picked != _category) {
      setState(() => _category = picked);
    }
  }

  @override
  void initState() {
    super.initState();
    _amountController.addListener(() {
      setState(() {
        if (_amountError != null) _amountError = null;
      });
    });
    _merchantController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amountController.dispose();
    _merchantController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final txProvider = context.watch<TransactionProvider?>();
    final periodProvider = context.watch<PeriodProvider?>();
    BudgetProgress? budgetProgress;
    if (txProvider != null &&
        periodProvider != null &&
        txProvider.monthlyBudgetMinor > 0) {
      budgetProgress = BudgetProgress(
        spentMinor:
            txProvider.totalExpensesForPeriod(periodProvider.currentPeriod),
        budgetMinor: txProvider.monthlyBudgetMinor,
      );
    }
    final showBudgetAlert = !_isIncome &&
        !_alertDismissed &&
        budgetProgress != null &&
        budgetProgress.hasBudget &&
        budgetProgress.percentUsed >= 50;

    final content = Column(
      mainAxisSize: MainAxisSize.max,
      children: [
        if (widget.asSheet) const _SheetGrabber(),
        Expanded(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              AppSpacing.page,
              widget.asSheet ? AppSpacing.xs : AppSpacing.sm,
              AppSpacing.page,
              AppSpacing.xl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.asSheet) ...[
                  Text(
                    _isIncome ? 'Add income' : 'Add expense',
                    style: AppText.h2(context),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Saved locally to this device',
                    style: AppText.bodySmall(context),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                TransactionTypeToggle(isIncome: _isIncome, onSelect: _setType),
                if (showBudgetAlert) ...[
                  const SizedBox(height: AppSpacing.md),
                  _BudgetAlertBanner(
                    progress: budgetProgress,
                    onDismiss: () => setState(() => _alertDismissed = true),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                AmountHeroField(
                  controller: _amountController,
                  isIncome: _isIncome,
                  errorText: _amountError,
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    if (!_isIncome) ...[
                      Expanded(
                        child: _MetaSelectorPill(
                          icon: CategoryStyle.icon(_category),
                          iconColor: CategoryStyle.color(_category),
                          label: _category,
                          trailingIcon: Icons.keyboard_arrow_down_rounded,
                          onTap: _pickCategory,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    Expanded(
                      child: _MetaSelectorPill(
                        icon: Icons.calendar_today_rounded,
                        iconColor: AppColors.brandInk(context),
                        label: DateFormat('d MMM yyyy').format(_selectedDate),
                        trailingIcon: Icons.keyboard_arrow_down_rounded,
                        onTap: _pickDate,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Text('Merchant', style: AppText.title(context)),
                const SizedBox(height: AppSpacing.xs + 2),
                TextField(
                  controller: _merchantController,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Swiggy, Uber, Reliance',
                    prefixIcon: AppGlyphIcon(Icons.storefront_outlined),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text('Notes', style: AppText.title(context)),
                const SizedBox(height: AppSpacing.xs + 2),
                TextField(
                  controller: _notesController,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  maxLength: 140,
                  buildCounter: (context,
                          {required currentLength,
                          required isFocused,
                          maxLength}) =>
                      null,
                  decoration: const InputDecoration(
                    hintText: 'Optional note or memo',
                    prefixIcon: AppGlyphIcon(Icons.notes_rounded),
                  ),
                ),
                if (!_isIncome) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text('Category', style: AppText.title(context)),
                  const SizedBox(height: AppSpacing.sm),
                  CategoryChipPicker(
                    selected: _category,
                    onSelect: (c) {
                      if (_category == c) return;
                      SoundScope.play(context, SoundEventType.selectionChanged);
                      setState(() => _category = c);
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceColor(context),
            border: Border(
              top: BorderSide(color: AppColors.border(context)),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.sm + 2,
            AppSpacing.page,
            AppSpacing.lg,
          ),
          child: AppPrimaryButton(
            label: _isIncome ? 'Add income' : 'Add expense',
            icon: Icons.check_rounded,
            loading: _saving,
            sound: null,
            onPressed: _amountController.text.trim().isNotEmpty && !_saving
                ? _save
                : null,
          ),
        ),
      ],
    );

    if (!widget.asSheet) {
      return Scaffold(
        backgroundColor: AppColors.scaffold(context),
        appBar: AppBar(
          title: Text('Add transaction', style: AppText.title(context)),
          backgroundColor: Colors.transparent,
        ),
        body: SafeArea(top: false, child: content),
      );
    }

    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final available = MediaQuery.sizeOf(context).height - keyboardInset;
    final cap = available > 0 ? available * 0.92 : double.infinity;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: cap),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surfaceColor(context),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(AppRadius.xl),
                  ),
                  border: Border.all(color: AppColors.border(context)),
                ),
                child: SafeArea(top: false, child: content),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    final int amountMinor;
    try {
      amountMinor = parseRupeesToPaise(_amountController.text);
    } on MoneyParseException {
      setState(() => _amountError = 'Enter a valid amount.');
      SoundScope.play(context, SoundEventType.actionFailed);
      return;
    }
    if (amountMinor <= 0) {
      setState(() => _amountError = 'Enter an amount greater than zero.');
      SoundScope.play(context, SoundEventType.actionFailed);
      return;
    }
    if (_amountError != null) setState(() => _amountError = null);

    final provider = context.read<TransactionProvider>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final sound = SoundScope.maybeOf(context);

    setState(() => _saving = true);

    final tx = TransactionModel(
      id: DateTime.now().toString(),
      amountMinor: amountMinor,
      type: _type,
      merchant: _merchantController.text.trim().isEmpty
          ? 'Manual'
          : _merchantController.text.trim(),
      category: _category,
      paymentMethod: 'Manual',
      date: _selectedDate,
      time: '',
      originalSms: _notesController.text.trim(),
      isExcluded: false,
      source: 'Manual',
    );

    try {
      await provider.addTransaction(tx);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not save. Please try again.')),
      );
      return;
    }

    SoundScope.playOn(sound, SoundEventType.transactionSaved);
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(content: Text(_isIncome ? 'Income added' : 'Expense added')),
    );
    navigator.pop();
  }
}

class _BudgetAlertBanner extends StatelessWidget {
  final BudgetProgress progress;
  final VoidCallback onDismiss;

  const _BudgetAlertBanner({
    required this.progress,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final tone = progress.isOver ? AppColors.expenseRed : AppColors.warning;
    final ink = AppColors.inkOnWash(context, tone);
    final text = progress.isOver
        ? 'You\'ve exceeded your monthly budget (${progress.percentUsed}%)'
        : 'You\'ve spent ${progress.percentUsed}% of your monthly budget';

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.wash(context, tone),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: tone.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          AppGlyphIcon(Icons.info_outline_rounded, size: 17, color: ink),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Budget Alert',
                  style: AppText.label(context).copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
                Text(
                  text,
                  style: AppText.caption(context).copyWith(
                    color: AppColors.textPrimary(context),
                  ),
                ),
              ],
            ),
          ),
          Pressable(
            onTap: onDismiss,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xs),
              child: AppGlyphIcon(
                Icons.close_rounded,
                size: 16,
                color: AppColors.textSecondary(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaSelectorPill extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final IconData? trailingIcon;
  final VoidCallback onTap;

  const _MetaSelectorPill({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
    this.trailingIcon,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceColor(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: AppColors.border(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              AppGlyphIcon(icon, size: 17, color: iconColor),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label(context).copyWith(
                    color: AppColors.textPrimary(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (trailingIcon != null) ...[
                const SizedBox(width: 2),
                AppGlyphIcon(
                  trailingIcon!,
                  size: 18,
                  color: AppColors.textTertiary(context),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetGrabber extends StatelessWidget {
  const _SheetGrabber();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 40,
        height: 4,
        margin:
            const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.sm),
        decoration: BoxDecoration(
          color: AppColors.border(context),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}
