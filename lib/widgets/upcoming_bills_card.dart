import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/bill_detection_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_icons.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../utils/category_style.dart';
import '../utils/formatters.dart';
import 'app_badge.dart';
import 'app_svg_icon.dart';
import 'glass_card.dart';

/// Compact dashboard card surfacing upcoming / overdue / due-soon bills
/// from real detected & planned bills without altering [DashboardSection.ids].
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
                  Text('No upcoming bills due', style: AppText.bodyStrong(context)),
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
