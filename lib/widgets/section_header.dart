import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_icons.dart';
import '../utils/app_text_styles.dart';
import 'app_svg_icon.dart';
import 'pressable.dart';

/// Section header: a bold title with an optional trailing text action.
///
/// The action is given a full 48dp-high tap target rather than being wrapped
/// tightly around the 11px label it renders.
class SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? actionIcon;

  /// Dashboard sections use the larger editorial title; every other screen
  /// keeps the original compact header.
  final bool large;

  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.actionIcon,
    this.large = false,
  });

  @override
  Widget build(BuildContext context) {
    final hasAction =
        (actionLabel != null || actionIcon != null) && onAction != null;

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs, bottom: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: large ? 2 : 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.h2(context).copyWith(
                fontSize: large ? 19 : 16.5,
                letterSpacing: -0.3,
              ),
            ),
          ),
          if (hasAction)
            Semantics(
              button: true,
              label: actionLabel ?? 'Open',
              onTap: onAction,
              excludeSemantics: true,
              child: Pressable(
                onTap: onAction,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppSpacing.touchTarget,
                    minWidth: AppSpacing.touchTarget,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (actionLabel != null)
                          Text(
                            actionLabel!,
                            style: AppText.weight(
                                    AppText.label(context), FontWeight.w600)
                                .copyWith(
                              fontSize: 13,
                              color: AppColors.brandInk(context),
                            ),
                          ),
                        if (actionIcon != null) ...[
                          if (actionLabel != null) const SizedBox(width: 2),
                          // UI-003: the ubiquitous trailing chevron paints
                          // from the bundled SVG family; any other glyph
                          // keeps its Material rendering (and test address).
                          if (actionIcon == Icons.chevron_right_rounded ||
                              actionIcon == Icons.keyboard_arrow_right_rounded)
                            AppSvgIcon(
                              AppIcons.cheveronRight,
                              size: AppSpacing.inlineGlyph,
                              color: AppColors.brandInk(context),
                            )
                          else
                            AppGlyphIcon(
                              actionIcon!,
                              size: AppSpacing.inlineGlyph,
                              color: AppColors.brandInk(context),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A top-level heading outside a Material app bar. Long names can wrap
/// beside the search affordance without losing the full route name.
class PageHeading extends StatelessWidget {
  final String title;
  const PageHeading(this.title, {super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(title, style: AppText.h1(context), softWrap: true),
      );
}

/// Reserve the entire trigger when closed. Once opened, the field uses the
/// heading's space so it can receive input even with large system text.
class SearchPageHeader extends StatefulWidget {
  const SearchPageHeader(
      {super.key,
      required this.title,
      required this.search,
      this.actions = const []});
  final String title;
  final Widget Function(ValueChanged<bool> onExpandedChanged) search;
  final List<Widget> actions;

  @override
  State<SearchPageHeader> createState() => _SearchPageHeaderState();
}

class _SearchPageHeaderState extends State<SearchPageHeader> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(
        // The field contracts over the heading. Never use its transient
        // animation width to lay out the title one character at a time.
        child: Stack(
          alignment: AlignmentDirectional.centerEnd,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(
                  end: AppSpacing.touchTarget + AppSpacing.sm),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: AnimatedOpacity(
                  opacity: _open ? 0 : 1,
                  duration: AppMotion.respect(context, AppMotion.pressOut),
                  child: PageHeading(widget.title),
                ),
              ),
            ),
            widget.search((open) => setState(() => _open = open)),
          ],
        ),
      ),
      ...widget.actions,
    ]);
  }
}
