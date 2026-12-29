import 'package:flutter/material.dart';

import '../services/sound_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import 'pressable.dart';import 'app_svg_icon.dart';


class PillSegment<T> {
  final T value;
  final String label;
  final IconData? icon;

  const PillSegment({
    required this.value,
    required this.label,
    this.icon,
  });
}

/// Clean enterprise pill filter bar matching the banking reference direction:
/// a high-contrast active pill alongside quiet secondary pills.
class SegmentedPillBar<T> extends StatelessWidget {
  final List<PillSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onSelect;
  final bool scrollable;

  const SegmentedPillBar({
    super.key,
    required this.segments,
    required this.selected,
    required this.onSelect,
    this.scrollable = true,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final isPastel = AppColors.isPastelPalette;
    final activeBg = isPastel
        ? (dark ? AppPastel.mint : AppPastel.forestGreen)
        : (dark ? AppColors.navAccentFor(true) : AppColors.navyDeep);
    final activeFg = isPastel
        ? (dark ? AppPastel.ink : Colors.white)
        : AppColors.resolveInk(Colors.white, activeBg);

    Widget buildChip(PillSegment<T> seg) {
      final isSelected = seg.value == selected;
      return Semantics(
        button: true,
        selected: isSelected,
        label: seg.label,
        excludeSemantics: true,
        child: Pressable(
          onTap: () => onSelect(seg.value),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          sound: SoundEventType.selectionChanged,
          child: AnimatedContainer(
            duration: AppMotion.respect(context, AppMotion.fast),
            curve: AppMotion.easeOut,
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm + 1,
            ),
            decoration: BoxDecoration(
              color: isSelected ? activeBg : AppColors.surfaceColor(context),
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                color: isSelected ? activeBg : AppColors.border(context),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (seg.icon != null) ...[
                  AppGlyphIcon(
                    seg.icon!,
                    size: 15,
                    color: isSelected
                        ? activeFg
                        : AppColors.textSecondary(context),
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  seg.label,
                  maxLines: 1,
                  softWrap: false,
                  style: AppText.weight(AppText.label(context), FontWeight.w600)
                      .copyWith(
                    fontSize: 12.5,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: isSelected
                        ? activeFg
                        : AppColors.textSecondary(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!scrollable) {
      return Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [for (final s in segments) buildChip(s)],
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (var i = 0; i < segments.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.sm),
            buildChip(segments[i]),
          ],
        ],
      ),
    );
  }
}
