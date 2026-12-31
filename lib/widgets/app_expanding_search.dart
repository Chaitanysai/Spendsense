// SS-COMP-002 — AppExpandingSearch
// Adapted for native Flutter/Dart from UI Stacks "expanding-search"
// (https://uistacks.dev/r/expanding-search), licensed under the MIT License:
// Copyright (c) 2026 UI Stacks / Meya Lab Studio.
// See docs/THIRD_PARTY_NOTICES.md for the full license text.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/app_colors.dart';
import '../utils/app_icons.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import 'app_svg_icon.dart';

/// Edge that stays anchored as [AppExpandingSearch] expands.
enum ExpandingSearchSide {
  /// Icon stays on the left; field expands right.
  start,

  /// Icon/pill right edge stays anchored; field expands left.
  end,
}

/// Compact round search trigger that expands smoothly into a rounded pill
/// search input, wired directly to the caller's existing search callbacks.
///
/// Guarantees:
/// * Strictly clamps expanded width to available layout width (no overflow).
/// * Maintains >= 48dp touch target when folded and for close/clear action.
/// * Focuses input on open and returns focus to button on Escape or close.
/// * Optional `/` physical keyboard shortcut is strictly ignored while another
///   editable text input is focused.
/// * Respects reduced motion.
/// * Zero external requests or duplicate data stores.
class AppExpandingSearch extends StatefulWidget {
  /// Controlled query text (optional). When omitted, internal state tracks it.
  final String? query;

  /// Optional external controller for callers that need direct clearing/reset.
  final TextEditingController? controller;

  /// Controlled expanded state (optional).
  final bool? expanded;

  /// Initial expanded state when uncontrolled.
  final bool initiallyExpanded;

  /// Callback fired on every text change. Closing clears the query and invokes
  /// `onChanged('')`.
  final ValueChanged<String>? onChanged;

  /// Callback fired on keyboard submit with trimmed query.
  final ValueChanged<String>? onSubmitted;

  /// Callback fired when expanded/collapsed state changes.
  final ValueChanged<bool>? onExpandedChanged;

  /// Desired maximum width when expanded (clamped to available constraints).
  final double maxWidth;

  /// Collapsed button size and expanded pill height (visual).
  final double height;

  /// Anchor edge during expansion.
  final ExpandingSearchSide side;

  /// Placeholder hint text.
  final String placeholder;

  /// Optional match count displayed inside the pill while query is non-empty.
  final int? resultCount;

  /// Custom formatter for [resultCount].
  final String Function(int count)? resultCountLabel;

  /// Shows a compact progress indicator in place of the search glyph.
  final bool loading;

  /// Disables interaction.
  final bool disabled;

  /// Accessible label for the trigger button and input field.
  final String semanticLabel;

  /// Enables global `/` shortcut on physical keyboards when no text input is
  /// currently focused.
  final bool enableSlashShortcut;

  const AppExpandingSearch({
    super.key,
    this.query,
    this.controller,
    this.expanded,
    this.initiallyExpanded = false,
    this.onChanged,
    this.onSubmitted,
    this.onExpandedChanged,
    this.maxWidth = 280,
    this.height = 44,
    this.side = ExpandingSearchSide.end,
    this.placeholder = 'Search…',
    this.resultCount,
    this.resultCountLabel,
    this.loading = false,
    this.disabled = false,
    this.semanticLabel = 'Search',
    this.enableSlashShortcut = true,
  });

  @override
  State<AppExpandingSearch> createState() => _AppExpandingSearchState();
}

class _AppExpandingSearchState extends State<AppExpandingSearch> {
  late TextEditingController _controller;
  bool _ownsController = false;
  final FocusNode _inputFocus =
      FocusNode(debugLabel: 'AppExpandingSearchInput');
  final FocusNode _triggerFocus =
      FocusNode(debugLabel: 'AppExpandingSearchTrigger');
  bool _internalExpanded = false;
  bool _listeningToKeys = false;

  bool get _isExpanded => widget.expanded ?? _internalExpanded;
  String get _text => widget.query ?? _controller.text;

  @override
  void initState() {
    super.initState();
    _internalExpanded = widget.initiallyExpanded;
    if (widget.controller != null) {
      _controller = widget.controller!;
    } else {
      _controller = TextEditingController(text: widget.query ?? '');
      _ownsController = true;
    }
    _attachShortcutListener();
  }

  void _attachShortcutListener() {
    if (widget.enableSlashShortcut && !_listeningToKeys) {
      HardwareKeyboard.instance.addHandler(_handleGlobalKey);
      _listeningToKeys = true;
    } else if (!widget.enableSlashShortcut && _listeningToKeys) {
      HardwareKeyboard.instance.removeHandler(_handleGlobalKey);
      _listeningToKeys = false;
    }
  }

  bool _handleGlobalKey(KeyEvent event) {
    if (!mounted || widget.disabled || !widget.enableSlashShortcut) {
      return false;
    }
    if (event is! KeyDownEvent) return false;
    if (event.logicalKey != LogicalKeyboardKey.slash) return false;
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isMetaPressed || keys.isAltPressed) {
      return false;
    }
    // Never steal `/` while another text field owns focus.
    final focused = FocusManager.instance.primaryFocus;
    if (focused != null && focused != _triggerFocus) {
      final ctx = focused.context;
      if (ctx != null &&
          (ctx.widget is EditableText ||
              ctx.findAncestorWidgetOfExactType<EditableText>() != null)) {
        return false;
      }
    }
    if (!_isExpanded) {
      _open();
      return true;
    }
    return false;
  }

  @override
  void didUpdateWidget(covariant AppExpandingSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      if (_ownsController) {
        _controller.dispose();
      }
      if (widget.controller != null) {
        _controller = widget.controller!;
        _ownsController = false;
      } else {
        _controller = TextEditingController(text: widget.query ?? '');
        _ownsController = true;
      }
    }
    if (widget.query != null && widget.query != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.query!,
        selection: TextSelection.collapsed(offset: widget.query!.length),
      );
    }
    if (widget.enableSlashShortcut != oldWidget.enableSlashShortcut) {
      _attachShortcutListener();
    }
  }

  @override
  void dispose() {
    if (_listeningToKeys) {
      HardwareKeyboard.instance.removeHandler(_handleGlobalKey);
    }
    _inputFocus.dispose();
    _triggerFocus.dispose();
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _setExpanded(bool next) {
    if (widget.expanded == null) {
      setState(() => _internalExpanded = next);
    }
    widget.onExpandedChanged?.call(next);
  }

  void _open() {
    if (widget.disabled) return;
    _setExpanded(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isExpanded) {
        _inputFocus.requestFocus();
      }
    });
  }

  void _closeAndClear() {
    final hadText = _text.isNotEmpty;
    _controller.clear();
    if (hadText) {
      widget.onChanged?.call('');
    }
    _setExpanded(false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isExpanded) {
        _triggerFocus.requestFocus();
      }
    });
  }

  String _formatCount(int n) {
    if (widget.resultCountLabel != null) return widget.resultCountLabel!(n);
    if (n == 0) return '0 results';
    return n == 1 ? '1 result' : '$n results';
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    final dark = AppColors.isDark(context);
    final isPastel = AppColors.isPastelPalette;
    final activeBorder =
        isPastel ? AppPastel.focusRing(context) : AppColors.brandInk(context);
    final fill = isPastel
        ? (dark ? AppPastel.darkSurface : AppPastel.lightSurface)
        : AppColors.surfaceColor(context);
    final edgeColor = _isExpanded ? activeBorder : AppColors.border(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxAvail = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : widget.maxWidth;
        final foldedWidth = AppSpacing.touchTarget.clamp(0.0, maxAvail);
        final openWidth = widget.maxWidth.clamp(foldedWidth, maxAvail);
        final targetWidth = _isExpanded ? openWidth : foldedWidth;
        final align = widget.side == ExpandingSearchSide.end
            ? Alignment.centerRight
            : Alignment.centerLeft;

        return Align(
          alignment: align,
          child: Opacity(
            opacity: widget.disabled ? 0.5 : 1.0,
            child: Focus(
              onKeyEvent: (node, event) {
                if (_isExpanded &&
                    event is KeyDownEvent &&
                    event.logicalKey == LogicalKeyboardKey.escape) {
                  _closeAndClear();
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: AnimatedContainer(
                duration: reduced ? Duration.zero : AppMotion.search,
                curve: AppMotion.emphasized,
                width: targetWidth,
                height: widget.height < AppSpacing.touchTarget
                    ? AppSpacing.touchTarget
                    : widget.height,
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                // Paint the stroke over the plate so the full 48 dp remains tappable.
                foregroundDecoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(
                    color: edgeColor,
                    width: _isExpanded ? 1.5 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: _isExpanded
                    ? LayoutBuilder(
                        builder: (context, inner) {
                          if (inner.maxWidth < 110) {
                            return _buildCollapsed(context);
                          }
                          return _buildExpanded(
                              context, inner.maxWidth, reduced);
                        },
                      )
                    : _buildCollapsed(context),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCollapsed(BuildContext context) {
    return Semantics(
      button: true,
      enabled: !widget.disabled,
      label: widget.semanticLabel,
      onTap: widget.disabled ? null : _open,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          focusNode: _triggerFocus,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          onTap: widget.disabled ? null : _open,
          child: Center(
            child: widget.loading
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.brandInk(context),
                    ),
                  )
                : AppSvgIcon(
                    AppIcons.search,
                    size: 18,
                    color: AppColors.textPrimary(context),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildExpanded(
    BuildContext context,
    double openWidth,
    bool reduced,
  ) {
    final trimmed = _text.trim();
    final showCount =
        trimmed.isNotEmpty && widget.resultCount != null && openWidth >= 200;

    return Row(
      children: [
        const SizedBox(width: 14),
        if (widget.loading)
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.brandInk(context),
            ),
          )
        else
          AppSvgIcon(
            AppIcons.search,
            size: 16,
            color: AppColors.textSecondary(context),
          ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: _controller,
            focusNode: _inputFocus,
            enabled: !widget.disabled,
            textInputAction: TextInputAction.search,
            onChanged: (value) {
              setState(() {});
              widget.onChanged?.call(value);
            },
            onSubmitted: (value) => widget.onSubmitted?.call(value.trim()),
            style: AppText.body(context).copyWith(
              color: AppColors.textPrimary(context),
              fontSize: 14,
            ),
            decoration: InputDecoration(
              hintText: widget.placeholder,
              hintStyle: AppText.body(context).copyWith(
                color: AppColors.textTertiary(context),
                fontSize: 14,
              ),
              isDense: true,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              filled: false,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
        if (showCount) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              _formatCount(widget.resultCount!),
              maxLines: 1,
              softWrap: false,
              style: AppText.caption(context).copyWith(
                fontSize: 11.5,
                color: AppColors.textSecondary(context),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 2),
        ],
        Semantics(
          container: true,
          button: true,
          label: 'Close search',
          onTap: widget.disabled ? null : _closeAndClear,
          excludeSemantics: true,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              onTap: widget.disabled ? null : _closeAndClear,
              child: const SizedBox(
                width: AppSpacing.touchTarget,
                height: AppSpacing.touchTarget,
                child: Center(
                  child: AppSvgIcon(AppIcons.close, size: 15),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
