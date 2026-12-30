import 'package:flutter/material.dart';

import '../services/sound_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_palette.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import 'pressable.dart';
import 'app_svg_icon.dart';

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
    final activeBg = dark
        ? AppColors.resolveInk(AppColors.brandBright, AppColors.darkBackground)
        : AppColors.filledBrand;
    final activeFg = dark
        ? AppPalette.amoledBackground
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
            alignment: Alignment.center,
            constraints: const BoxConstraints(minHeight: 38, minWidth: 60),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: 8,
            ),
            decoration: BoxDecoration(
              color: isSelected ? activeBg : AppColors.surfaceColor(context),
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                color: isSelected ? activeBg : AppColors.border(context),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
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
                  textAlign: TextAlign.center,
                  textHeightBehavior: const TextHeightBehavior(
                    applyHeightToFirstAscent: false,
                    applyHeightToLastDescent: false,
                    leadingDistribution: TextLeadingDistribution.even,
                  ),
                  style: AppText.weight(AppText.label(context), FontWeight.w600)
                      .copyWith(
                    fontSize: 12.5,
                    height: 1.0,
                    leadingDistribution: TextLeadingDistribution.even,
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

/// Compact sliding segmented track with strictly equal segment heights and
/// widths, uniform inset/radius/border, centered labels on both axes, and a
/// single smooth selection capsule that handles rapid toggling and reduced
/// motion cleanly (UI-01).
class SegmentedTrackControl<T> extends StatelessWidget {
  final List<PillSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onSelect;
  final double minSegmentHeight;
  final double horizontalPadding;
  final bool expand;
  final String? semanticsSuffix;

  const SegmentedTrackControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onSelect,
    this.minSegmentHeight = 36,
    this.horizontalPadding = 12,
    this.expand = false,
    this.semanticsSuffix,
  });

  @override
  Widget build(BuildContext context) {
    if (segments.isEmpty) return const SizedBox.shrink();
    final dark = AppColors.isDark(context);
    final selectedIndex = segments
        .indexWhere((s) => s.value == selected)
        .clamp(0, segments.length - 1);
    final trackBg =
        dark ? AppColors.darkSurfaceElevated : AppColors.surfaceMuted;
    final pillBg = dark
        ? AppColors.navSelectedFillFor(true)
        : AppColors.surfaceColor(context);
    final pillBorder = dark
        ? AppColors.brandBright.withValues(alpha: 0.34)
        : AppColors.border(context);
    final selectedFg = dark
        ? AppColors.navSelectedInkFor(true)
        : AppColors.textPrimary(context);
    final idleFg = AppColors.textSecondary(context);
    final duration =
        AppMotion.respect(context, const Duration(milliseconds: 220));
    final alignX = segments.length <= 1
        ? 0.0
        : -1.0 + (2.0 * selectedIndex / (segments.length - 1));

    final track = Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: trackBg,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppColors.border(context), width: 1),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: AnimatedAlign(
                duration: duration,
                curve: AppMotion.easeOut,
                alignment: Alignment(alignX, 0),
                child: FractionallySizedBox(
                  widthFactor: 1 / segments.length,
                  heightFactor: 1.0,
                  child: DecoratedBox(
                    key: const Key('segmented-active-pill'),
                    decoration: BoxDecoration(
                      color: pillBg,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(color: pillBorder, width: 1),
                      boxShadow: dark
                          ? null
                          : [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.06),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (final seg in segments)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: seg.value == selected,
                    label: semanticsSuffix == null
                        ? seg.label
                        : '${seg.label} $semanticsSuffix',
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelect(seg.value),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: minSegmentHeight,
                        ),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: horizontalPadding,
                            vertical: 6,
                          ),
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: duration,
                              curve: AppMotion.easeOut,
                              textHeightBehavior: const TextHeightBehavior(
                                applyHeightToFirstAscent: false,
                                applyHeightToLastDescent: false,
                                leadingDistribution:
                                    TextLeadingDistribution.even,
                              ),
                              style: AppText.weight(
                                AppText.label(context),
                                seg.value == selected
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                              ).copyWith(
                                fontSize: 12,
                                height: 1.0,
                                leadingDistribution:
                                    TextLeadingDistribution.even,
                                color:
                                    seg.value == selected ? selectedFg : idleFg,
                              ),
                              child: Text(
                                seg.label,
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                textHeightBehavior: const TextHeightBehavior(
                                  applyHeightToFirstAscent: false,
                                  applyHeightToLastDescent: false,
                                  leadingDistribution:
                                      TextLeadingDistribution.even,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    return expand ? track : IntrinsicWidth(child: track);
  }
}
