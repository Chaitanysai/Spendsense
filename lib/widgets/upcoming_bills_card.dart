import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/bill_detection_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_icons.dart';
import '../utils/app_palette.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../utils/category_style.dart';
import '../utils/formatters.dart';
import 'app_badge.dart';
import 'app_svg_icon.dart';
import 'glass_card.dart';

/// Compact dashboard card surfacing upcoming / overdue / due-soon bills
/// from real detected & planned bills without altering [DashboardSection.ids].
///
/// In **Pastel × Liquid** mode (UI-006), renders the staggered colorful tile
/// grid from `SpendSense-Pastel.html` (wide Lilac lead tile + side-by-side Sky
/// and Peach tiles with white status pills).
class UpcomingBillsCard extends StatelessWidget {
  final List<BillView> bills;
  final VoidCallback onViewAll;

  const UpcomingBillsCard({
    super.key,
    required this.bills,
    required this.onViewAll,
  });

  @override
  Widget build(BuildContext context) {
    final actionable = bills
        .where((b) => b.state != BillState.paid)
        .take(3)
        .toList(growable: false);
    final shown = actionable.isNotEmpty
        ? actionable
        : bills.take(2).toList(growable: false);

    if (shown.isEmpty) {
      if (AppColors.isPastelPalette) {
        final dark = AppColors.isDark(context);
        final tints = AppColors.palette.softTints;
        final leadTint = AppColors.palette.id == 'pastel'
            ? AppPastel.lilac
            : tints[2 % tints.length];
        final cardBg = dark ? AppColors.darkSurfaceAlt : leadTint;
        final ink =
            dark ? AppColors.textPrimary(context) : AppPastel.inkOn(leadTint);
        final subInk = dark
            ? AppColors.textSecondary(context)
            : ink.withValues(alpha: 0.78);
        final iconColor = dark ? AppColors.brandBright : ink;
        return GestureDetector(
          onTap: onViewAll,
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: dark ? Border.all(color: AppColors.borderDark) : null,
            ),
            child: Row(
              children: [
                if (dark)
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.brandBright.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(AppRadius.well),
                    ),
                    child: Center(
                      child: AppSvgIcon(AppIcons.calendar,
                          size: 20, color: iconColor),
                    ),
                  )
                else
                  AppSvgIcon(AppIcons.calendar, size: 22, color: iconColor),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'No upcoming bills due',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Add a recurring bill or sync SMS to track due dates',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: subInk,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: dark ? subInk : ink),
              ],
            ),
          ),
        );
      }

      return GlassCard(
        onTap: onViewAll,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.wash(context, AppColors.brand),
              ),
              child: AppSvgIcon(
                AppIcons.calendar,
                size: AppSpacing.wellGlyph,
                color: AppColors.inkOnWash(context, AppColors.brand),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('No upcoming bills due',
                      style: AppText.bodyStrong(context)),
                  const SizedBox(height: 2),
                  Text(
                    'Add a recurring bill or sync SMS to track due dates',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption(context),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            AppGlyphIcon(
              Icons.chevron_right_rounded,
              color: AppColors.textTertiary(context),
            ),
          ],
        ),
      );
    }

    if (AppColors.isPastelPalette) {
      return _buildPastelGrid(context, shown);
    }

    final border = AppColors.border(context);
    return GlassCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < shown.length; i++) ...[
            _UpcomingBillRow(bill: shown[i], onTap: onViewAll),
            if (i < shown.length - 1)
              Divider(
                height: 1,
                thickness: 1,
                indent: 68,
                endIndent: AppSpacing.lg,
                color: border.withValues(alpha: 0.72),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildPastelGrid(BuildContext context, List<BillView> shown) {
    final first = shown.first;
    final rest = shown.skip(1).toList(growable: false);
    final tints = AppColors.palette.softTints;
    final isPastelId = AppColors.palette.id == 'pastel';
    final leadTint = isPastelId ? AppPastel.lilac : tints[2 % tints.length];
    final sideA = isPastelId ? AppPastel.sky : tints[4 % tints.length];
    final sideB = isPastelId ? AppPastel.peach : tints[3 % tints.length];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PastelBillCard(
          bill: first,
          surface: leadTint,
          wide: true,
          onTap: onViewAll,
        ),
        if (rest.isNotEmpty) ...[
          const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < rest.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: _PastelBillCard(
                      bill: rest[i],
                      surface: i == 0 ? sideA : sideB,
                      wide: false,
                      onTap: onViewAll,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _PastelBillCard extends StatelessWidget {
  final BillView bill;
  final Color surface;
  final bool wide;
  final VoidCallback onTap;

  const _PastelBillCard({
    required this.bill,
    required this.surface,
    required this.wide,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final cardBg = dark ? AppColors.darkSurfaceAlt : surface;
    final ink =
        dark ? AppColors.textPrimary(context) : AppPastel.inkOn(surface);
    final muted =
        dark ? AppColors.textSecondary(context) : ink.withValues(alpha: 0.8);
    final catColor = CategoryStyle.color(bill.category);
    final iconColor = dark
        ? AppColors.resolveInk(catColor, AppColors.darkSurfaceElevated)
        : ink;
    final svg = CategoryStyle.svgFor(bill.category);
    final pillText = bill.state == BillState.paid
        ? _UpcomingBillRow._dueMeta(bill)
        : bill.state.label;
    final statusAccent = switch (bill.state) {
      BillState.paid => AppColors.incomeColor(context),
      BillState.overdue => AppColors.expenseColor(context),
      BillState.dueSoon => AppColors.warningColor(context),
      BillState.upcoming => AppColors.infoColor(context),
    };

    final statusSurface =
        dark ? AppColors.darkSurfaceElevated : AppPastel.pillFill;
    return Semantics(
      button: true,
      onTap: onTap,
      label: '${bill.title}, ${Formatters.currency.format(bill.amountMinor)}, '
          '${_UpcomingBillRow._dueMeta(bill)}',
      excludeSemantics: true,
      child: Material(
        color: cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: dark
              ? const BorderSide(color: AppPalette.amoledBorder)
              : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (dark)
                      Container(
                        width: 28,
                        height: 28,
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                          color: catColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Center(
                          child: svg != null
                              ? AppSvgIcon(svg, size: 15, color: iconColor)
                              : AppGlyphIcon(
                                  CategoryStyle.icon(bill.category),
                                  size: 15,
                                  color: iconColor,
                                ),
                        ),
                      )
                    else ...[
                      if (svg != null)
                        AppSvgIcon(svg, size: 17, color: ink)
                      else
                        AppGlyphIcon(
                          CategoryStyle.icon(bill.category),
                          size: 17,
                          color: ink,
                        ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        children: [
                          Text(
                            bill.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.bodyStrong(context)
                                .copyWith(color: ink),
                          ),
                          if (wide)
                            Container(
                              constraints: const BoxConstraints(
                                  minHeight: AppSpacing.badgeHeight),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.sm),
                              decoration: BoxDecoration(
                                color: statusSurface,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                              ),
                              child: Center(
                                widthFactor: 1,
                                child: Text(
                                  pillText,
                                  textHeightBehavior: AppText.centeredLabel,
                                  style: AppText.control(AppColors.resolveInk(
                                      statusAccent, statusSurface)),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (wide) const SizedBox(width: AppSpacing.touchTarget),
                  ],
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    Formatters.currency.format(bill.amountMinor),
                    maxLines: 1,
                    style: AppText.amount(
                      context,
                      size: 20,
                      weight: FontWeight.w800,
                      color: ink,
                    ),
                  ),
                ),
                if (!wide) ...[
                  const SizedBox(height: 3),
                  Text(
                    _UpcomingBillRow._dueMeta(bill),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UpcomingBillRow extends StatelessWidget {
  final BillView bill;
  final VoidCallback onTap;

  const _UpcomingBillRow({required this.bill, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = CategoryStyle.color(bill.category);
    final svg = CategoryStyle.svgFor(bill.category);
    final tone = switch (bill.state) {
      BillState.paid => AppColors.incomeGreen,
      BillState.overdue => AppColors.expenseRed,
      BillState.dueSoon => AppColors.warning,
      BillState.upcoming => AppColors.brand,
    };

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.wash(context, color),
              ),
              child: svg != null
                  ? AppSvgIcon(
                      svg,
                      size: AppSpacing.wellGlyph,
                      color: AppColors.inkOnWash(context, color),
                    )
                  : AppGlyphIcon(
                      CategoryStyle.icon(bill.category),
                      size: 19,
                      color: AppColors.inkOnWash(context, color),
                    ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bill.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.bodyStrong(context),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          _dueMeta(bill),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.caption(context),
                        ),
                      ),
                      const SizedBox(width: 6),
                      AppBadge(
                        label: bill.state.label,
                        tone: tone,
                        fontSize: 10,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              Formatters.currency.format(bill.amountMinor),
              style: AppText.amount(context, size: 14.5),
            ),
          ],
        ),
      ),
    );
  }

  static String _dueMeta(BillView bill) {
    final due = bill.dueDate;
    if (due == null) return bill.category;
    final fmt = DateFormat('d MMM');
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(due.year, due.month, due.day);
    final diff = dueDay.difference(today).inDays;

    if (bill.state == BillState.paid) {
      return 'Paid · ${fmt.format(bill.matchedPayment?.date ?? due)}';
    }
    if (diff < 0) {
      final overdue = -diff;
      return 'Was due ${fmt.format(due)} · ${overdue}d overdue';
    }
    if (diff == 0) return 'Due today';
    if (diff == 1) return 'Due tomorrow';
    return 'Due ${fmt.format(due)} · $diff days left';
  }
}
