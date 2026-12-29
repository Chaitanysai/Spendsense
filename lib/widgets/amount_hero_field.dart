import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../utils/formatters.dart';
import '../utils/money_parser.dart';
import 'glass_card.dart';import 'app_svg_icon.dart';


/// Amount-first entry surface, shared by Add and Edit.
///
/// Presents a clean, high-contrast banking card with centered formatted
/// preview and an inline numeric input directly beneath it.
class AmountHeroField extends StatelessWidget {
  final TextEditingController controller;
  final bool isIncome;

  /// Inline validation message, shown under the field on the card itself.
  final String? errorText;

  final bool autofocus;

  const AmountHeroField({
    super.key,
    required this.controller,
    required this.isIncome,
    this.errorText,
    this.autofocus = false,
  });

  static String _safePreview(String raw) {
    // Empty input must not display a rupee figure so "nothing entered" and
    // "zero rupees entered" remain distinct.
    if (raw.trim().isEmpty) return '—';
    try {
      return Formatters.currency.format(parseRupeesToPaise(raw));
    } on MoneyParseException {
      return '—';
    }
  }

  @override
  Widget build(BuildContext context) {
    final tone = isIncome ? AppColors.incomeGreen : AppColors.brand;
    final dark = AppColors.isDark(context);
    final preview = _safePreview(controller.text);
    final hasValue = preview != '—';

    return GlassCard(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      radius: AppRadius.xl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: AppColors.wash(context, tone),
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(
              isIncome ? 'AMOUNT IN' : 'AMOUNT OUT',
              style: AppText.overline(context).copyWith(
                fontSize: 10,
                letterSpacing: 1.2,
                color: AppColors.inkOnWash(context, tone),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.center,
            child: Text(
              preview,
              maxLines: 1,
              style: AppText.amount(
                context,
                size: 36,
                weight: FontWeight.w800,
                letterSpacing: -1.0,
                color: hasValue
                    ? (isIncome
                        ? AppColors.inkOnWash(context, AppColors.incomeGreen)
                        : AppColors.textPrimary(context))
                    : AppColors.textTertiary(context),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: controller,
            autofocus: autofocus,
            textAlign: TextAlign.start,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: const [
              AmountInputFormatter(),
            ],
            style: AppText.amount(
              context,
              size: 16,
              weight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              hintText: 'Enter amount',
              filled: true,
              fillColor: dark
                  ? AppColors.darkSurfaceAlt
                  : AppColors.surfaceMuted.withValues(alpha: 0.55),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              prefixIcon: AppGlyphIcon(
                Icons.currency_rupee_rounded,
                size: 19,
                color: AppColors.textSecondary(context),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                borderSide: BorderSide(color: AppColors.border(context)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                borderSide: BorderSide(color: AppColors.border(context)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                borderSide: BorderSide(color: tone, width: 1.6),
              ),
              errorText: errorText,
              errorMaxLines: 2,
            ),
          ),
        ],
      ),
    );
  }
}
