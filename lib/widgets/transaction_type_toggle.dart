import 'package:flutter/material.dart';

import '../models/transaction_model.dart';
import '../services/sound_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import 'segmented_pill_bar.dart';

/// Shared by the add sheet and the details screen, so both pick a type the same
/// way: two always-visible segments instead of a dropdown overlay.
class TransactionTypeToggle extends StatelessWidget {
  final bool isIncome;
  final ValueChanged<TransactionType> onSelect;

  const TransactionTypeToggle({
    super.key,
    required this.isIncome,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return SegmentedTrackControl<TransactionType>(
      expand: true,
      sound: SoundEventType.selectionChanged,
      selected: isIncome ? TransactionType.income : TransactionType.expense,
      onSelect: onSelect,
      horizontalPadding: AppSpacing.xs,
      segments: [
        PillSegment(
          value: TransactionType.expense,
          label: 'Expense',
          icon: Icons.south_west_rounded,
          activeSurface: tokens.expenseSurface,
          activeInk: tokens.expenseOnSurface,
        ),
        PillSegment(
          value: TransactionType.income,
          label: 'Income',
          icon: Icons.north_east_rounded,
          activeSurface: tokens.incomeSurface,
          activeInk: tokens.incomeOnSurface,
        ),
      ],
    );
  }
}
