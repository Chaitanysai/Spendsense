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

  /// Explicit semantic pair for direction controls. Ordinary filters use
  /// the active palette's selected treatment.
  final Color? activeSurface;
  final Color? activeInk;

  const PillSegment({
    required this.value,
    required this.label,
    this.icon,
    this.activeSurface,
    this.activeInk,
  });
}

/// Single filter, also used for independently selectable sort and range controls.
class AppFilterPill extends StatelessWidget {
  const AppFilterPill(
      {super.key,
      required this.label,
      required this.isSelected,
      required this.onTap,
      this.icon,
      this.trailing,
      this.activeSurface,
      this.activeInk,
      this.sound = SoundEventType.selectionChanged});
  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final IconData? icon, trailing;
  final Color? activeSurface, activeInk;
  final SoundEventType? sound;
  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final activeBg = activeSurface ??
        (dark
            ? AppColors.resolveInk(
                AppColors.brandBright, AppColors.darkBackground)
            : AppColors.filledBrand);
    final activeFg = activeInk ??
        (dark
            ? AppPalette.amoledBackground
            : AppColors.resolveInk(Colors.white, activeBg));

    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        sound: sound,
        child: Padding(
          padding: const EdgeInsets.symmetric(
              vertical: (AppSpacing.touchTarget - AppSpacing.filterHeight) / 2),
          child: AnimatedContainer(
            duration: AppMotion.respect(context, AppMotion.selection),
            curve: AppMotion.settle,
            alignment: Alignment.center,
            constraints: const BoxConstraints(
                minHeight: AppSpacing.filterHeight,
                minWidth: AppSpacing.filterWidth),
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
                if (icon != null) ...[
                  AppGlyphIcon(
                    icon!,
                    size: AppSpacing.inlineGlyph,
                    color: isSelected
                        ? activeFg
                        : AppColors.textSecondary(context),
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  textAlign: TextAlign.center,
                  textHeightBehavior: AppText.centeredLabel,
                  style: AppText.control(
                    isSelected ? activeFg : AppColors.textSecondary(context),
                    size: 12.5,
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  AppGlyphIcon(trailing!,
                      size: AppSpacing.inlineGlyph,
                      color: isSelected
                          ? activeFg
                          : AppColors.textSecondary(context)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Clean enterprise pill filter bar matching the banking reference direction:
/// a high-contrast active pill alongside quiet secondary pills.
class SegmentedPillBar<T> extends StatelessWidget {
  final List<PillSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onSelect;
  final bool scrollable;
  final SoundEventType? sound;

  const SegmentedPillBar({
    super.key,
    required this.segments,
    required this.selected,
    required this.onSelect,
    this.scrollable = true,
    this.sound = SoundEventType.selectionChanged,
  });

  @override
  Widget build(BuildContext context) {
    Widget buildChip(PillSegment<T> seg) => AppFilterPill(
        label: seg.label,
        icon: seg.icon,
        isSelected: seg.value == selected,
        onTap: () => onSelect(seg.value),
        activeSurface: seg.activeSurface,
        activeInk: seg.activeInk,
        sound: sound);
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
  final bool enabled;
  final String? semanticsSuffix;
  final SoundEventType? sound;

  const SegmentedTrackControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onSelect,
    this.minSegmentHeight = AppSpacing.segmentFace,
    this.horizontalPadding = 12,
    this.expand = false,
    this.enabled = true,
    this.semanticsSuffix,
    this.sound,
  });

  @override
  Widget build(BuildContext context) {
    if (segments.isEmpty) return const SizedBox.shrink();
    final dark = AppColors.isDark(context);
    final selectedIndex = segments
        .indexWhere((s) => s.value == selected)
        .clamp(0, segments.length - 1);
    final active = segments[selectedIndex];
    final trackBg =
        dark ? AppColors.darkSurfaceElevated : AppColors.surfaceMuted;
    final fill = active.activeSurface ??
        (dark
            ? AppColors.navSelectedFillFor(true)
            : AppColors.surfaceColor(context));
    final ink = active.activeInk ??
        (dark
            ? AppColors.navSelectedInkFor(true)
            : AppColors.textPrimary(context));
    final idle = AppColors.textSecondary(context);
    final duration = AppMotion.respect(context, AppMotion.selection);
    final position = segments.length == 1
        ? 0.0
        : -1.0 + 2.0 * selectedIndex / (segments.length - 1);
    final radius = BorderRadius.circular(AppRadius.pill);
    // Hit targets span the full row. Paint the 44dp track and its 36dp
    // face inside it, preserving the same centre when text grows.
    const inset = AppSpacing.segmentInset;
    const gutter = AppSpacing.trackGutter;
    final height = (minSegmentHeight + 2 * (inset + gutter))
        .clamp(AppSpacing.touchTarget, double.infinity)
        .toDouble();
    final track = Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          top: gutter,
          bottom: gutter,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: trackBg,
              borderRadius: radius,
              border: Border.all(color: AppColors.border(context)),
            ),
          ),
        ),
        Positioned.fill(
          left: inset,
          right: inset,
          top: inset + gutter,
          bottom: inset + gutter,
          child: AnimatedAlign(
            duration: duration,
            curve: AppMotion.settle,
            alignment: AlignmentDirectional(position, 0),
            child: FractionallySizedBox(
              widthFactor: 1 / segments.length,
              heightFactor: 1,
              child: DecoratedBox(
                key: const Key('segmented-active-pill'),
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: radius,
                  border: Border.all(
                      color: dark
                          ? ink.withValues(alpha: 0.34)
                          : AppColors.border(context)),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: inset),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            children: [
              for (final seg in segments)
                Expanded(
                  child: Semantics(
                    button: true,
                    enabled: enabled,
                    selected: seg.value == selected,
                    label: semanticsSuffix == null
                        ? seg.label
                        : '${seg.label} $semanticsSuffix',
                    onTap: enabled ? () => onSelect(seg.value) : null,
                    excludeSemantics: true,
                    child: Pressable(
                      borderRadius: radius,
                      sound: sound,
                      onTap: enabled ? () => onSelect(seg.value) : null,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: height,
                          minWidth: AppSpacing.touchTarget,
                        ),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: horizontalPadding,
                            vertical: AppSpacing.sm,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (seg.icon != null) ...[
                                AppGlyphIcon(seg.icon!,
                                    size: AppSpacing.inlineGlyph,
                                    color: seg.value == selected ? ink : idle),
                                const SizedBox(width: AppSpacing.xs),
                              ],
                              Flexible(
                                child: Text(
                                  seg.label,
                                  textAlign: TextAlign.center,
                                  textHeightBehavior: AppText.centeredLabel,
                                  style: AppText.control(
                                      seg.value == selected ? ink : idle,
                                      size: seg.icon == null ? 12 : 13),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    return expand ? track : IntrinsicWidth(child: track);
  }
}
