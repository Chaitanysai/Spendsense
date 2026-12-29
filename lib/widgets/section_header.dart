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
              excludeSemantics: true,
              child: Pressable(
                onTap: onAction,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: 44,
                    minWidth: 44,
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
                          if (actionLabel != null)
                            const SizedBox(width: 2),
                          // UI-003: the ubiquitous trailing chevron paints
                          // from the bundled SVG family; any other glyph
                          // keeps its Material rendering (and test address).
                          if (actionIcon == Icons.chevron_right_rounded ||
                              actionIcon ==
                                  Icons.keyboard_arrow_right_rounded)
                            AppSvgIcon(
                              AppIcons.cheveronRight,
                              size: 16,
                              color: AppColors.brandInk(context),
                            )
                          else
                            AppGlyphIcon(
                              actionIcon!,
                              size: 16,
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
