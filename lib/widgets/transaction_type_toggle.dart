import 'package:flutter/material.dart';

import '../models/transaction_model.dart';
import '../services/sound_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import 'pressable.dart';import 'app_svg_icon.dart';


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
    final dark = AppColors.isDark(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkSurfaceAlt : AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _segment(
              context,
              label: 'Expense',
              icon: Icons.south_west_rounded,
              selected: !isIncome,
              tint: AppColors.expenseRed,
              onTap: () => onSelect(TransactionType.expense),
            ),
          ),
          Expanded(
            child: _segment(
              context,
              label: 'Income',
              icon: Icons.north_east_rounded,
              selected: isIncome,
              tint: AppColors.incomeGreen,
              onTap: () => onSelect(TransactionType.income),
            ),
          ),
        ],
      ),
    );
  }

  Widget _segment(
    BuildContext context, {
    required String label,
    required IconData icon,
    required bool selected,
    required Color tint,
    required VoidCallback onTap,
  }) {
    final dark = AppColors.isDark(context);
    final isExpense = tint == AppColors.expenseRed;
    final semantic = isExpense
        ? AppColors.expenseColorFor(dark)
        : AppColors.incomeColorFor(dark);
    final selectedBg = dark
        ? semantic.withValues(alpha: 0.18)
        : (AppColors.palette.id == 'pastel'
            ? (isExpense ? AppPastel.coral : AppPastel.mint)
            : Color.alphaBlend(semantic.withValues(alpha: 0.14), AppColors.surface));
    final selectedInk = dark
        ? semantic
        : AppPastel.inkOn(selectedBg);
    final labelInk = selected
        ? selectedInk
        : AppColors.textSecondary(context);

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        sound: SoundEventType.selectionChanged,
        child: AnimatedContainer(
          duration: AppMotion.respect(context, AppMotion.fast),
          curve: AppMotion.easeOut,
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm + 2),
          decoration: BoxDecoration(
            color: selected ? selectedBg : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            boxShadow: selected ? AppShadows.card(context) : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppGlyphIcon(
                icon,
                size: 16,
                color: selected ? selectedInk : AppColors.textTertiary(context),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label(context).copyWith(
                    fontSize: 13,
                    color: labelInk,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
