import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../utils/category_style.dart';
import '../utils/formatters.dart';
import 'app_donut_chart.dart';
import 'app_svg_icon.dart';
import 'category_spending_bars.dart';
import 'glass_card.dart';

/// The dashboard's "Spending by category" surface.
///
/// * In **Pastel × Liquid** mode (UI-006), displays the colorful 2-column
///   category grid from `SpendSense-Pastel.html` (with SVG icons, white `%`
///   pills, bold tabular amounts and "Show all N categories"), paired with a
///   one-tap toggle to switch into the interactive [AppDonutChart] view.
/// * In existing Liquid palettes, retains the exact [CategorySpendingBars]
///   composition strip and ranked rows.
class CategoryBreakdownCard extends StatefulWidget {
  /// Category name → spending in paise.
  final Map<String, int> totalsMinor;

  /// Rows/cards shown before "Show all".
  final int collapsedRows;

  /// Optional callback when the user drills down on a category.
  final ValueChanged<String>? onCategoryTap;

  /// Respects privacy hide-amounts state when supplied.
  final bool hidden;

  const CategoryBreakdownCard({
    super.key,
    required this.totalsMinor,
    this.collapsedRows = 5,
    this.onCategoryTap,
    this.hidden = false,
  });

  @override
  State<CategoryBreakdownCard> createState() => _CategoryBreakdownCardState();
}

class _CategoryBreakdownCardState extends State<CategoryBreakdownCard> {
  bool _expanded = false;
  bool _showDonut = false;
  String? _selected;

  @override
  void didUpdateWidget(covariant CategoryBreakdownCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final selected = _selected;
    if (selected != null &&
        !widget.totalsMinor.entries
            .any((e) => e.key == selected && e.value > 0)) {
      _selected = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (AppColors.isPastelPalette) {
      return _buildPastelView(context);
    }
    return _buildLiquidView(context);
  }

  Widget _buildPastelView(BuildContext context) {
    final entries = widget.totalsMinor.entries
        .where((e) => e.value > 0)
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = entries.fold<int>(0, (s, e) => s + e.value);

    if (entries.isEmpty || total <= 0) {
      return GlassCard(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Text('No spending to chart yet', style: AppText.body(context)),
      );
    }

    final count = entries.length;
    final defaultShown = count >= 4 ? 4 : count;
    final shown = _expanded ? entries : entries.take(defaultShown).toList();
    final canExpand = count > defaultShown;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Compact view toggle: colorful grid cards ↔ interactive AppDonutChart
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _ModeChip(
              label: 'Cards',
              selected: !_showDonut,
              onTap: () => setState(() => _showDonut = false),
            ),
            const SizedBox(width: 6),
            _ModeChip(
              label: 'Donut',
              selected: _showDonut,
              onTap: () => setState(() => _showDonut = true),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (_showDonut)
          GlassCard(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: AppDonutChart(
              slices: [
                for (final e in entries)
                  DonutCategorySlice(
                    label: e.key,
                    amountMinor: e.value,
                    color: AppPastel.categoryChartColor(e.key),
                  ),
              ],
              totalLabel: 'Spent',
              hidden: widget.hidden,
              selectedLabel: _selected,
              onSelect: (next) => setState(() => _selected = next),
              onDrillDown: widget.onCategoryTap,
            ),
          )
        else ...[
          Column(
            children: [
              for (var i = 0; i < shown.length; i += 2) ...[
                if (i > 0) const SizedBox(height: 10),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _PastelCategoryCard(
                          category: shown[i].key,
                          amountMinor: shown[i].value,
                          totalMinor: total,
                          hidden: widget.hidden,
                          onTap: widget.onCategoryTap == null
                              ? () => setState(() => _selected =
                                  _selected == shown[i].key
                                      ? null
                                      : shown[i].key)
                              : () => widget.onCategoryTap!(shown[i].key),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: i + 1 < shown.length
                            ? _PastelCategoryCard(
                                category: shown[i + 1].key,
                                amountMinor: shown[i + 1].value,
                                totalMinor: total,
                                hidden: widget.hidden,
                                onTap: widget.onCategoryTap == null
                                    ? () => setState(() => _selected =
                                        _selected == shown[i + 1].key
                                            ? null
                                            : shown[i + 1].key)
                                    : () => widget
                                        .onCategoryTap!(shown[i + 1].key),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          if (canExpand)
            Align(
              alignment: Alignment.center,
              child: TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  foregroundColor: AppColors.textPrimary(context),
                ),
                child: Text(
                  _expanded ? 'Show fewer' : 'Show all $count categories',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildLiquidView(BuildContext context) {
    final entries =
        widget.totalsMinor.entries.where((e) => e.value > 0).toList();
    final total = entries.fold<int>(0, (s, e) => s + e.value);
    final count = entries.length;
    final canExpand = count > widget.collapsedRows;
    final selected = _selected;

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Spent this cycle',
                      style: AppText.overline(context).copyWith(fontSize: 9.5),
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        widget.hidden
                            ? '₹ ••••'
                            : Formatters.currency.format(total),
                        style: AppText.amount(
                          context,
                          size: 24,
                          letterSpacing: -0.6,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt(context),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(color: AppColors.border(context)),
                ),
                child: Text(
                  count == 1 ? '1 category' : '$count categories',
                  style: AppText.weight(AppText.label(context), FontWeight.w700)
                      .copyWith(
                    fontSize: 10,
                    color: AppColors.textSecondary(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          CategorySpendingBars(
            totalsMinor: widget.totalsMinor,
            maxRows: _expanded ? count : widget.collapsedRows,
            selectedCategory: selected,
            showComposition: count > 1,
            onSelect: (next) => setState(() => _selected = next),
            onShowAll: canExpand && !_expanded
                ? () => setState(() => _expanded = true)
                : null,
          ),
          if (canExpand && _expanded) ...[
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => setState(() => _expanded = false),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: AppColors.brandInk(context),
                ),
                child: Text(
                  'Show less',
                  style: AppText.weight(AppText.label(context), FontWeight.w700)
                      .copyWith(
                    fontSize: 11.5,
                    color: AppColors.brandInk(context),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final bg = selected
        ? (dark ? AppColors.navSelectedFillFor(true) : AppColors.filledBrand)
        : AppColors.surfaceColor(context);
    final fg = selected
        ? (dark
            ? AppColors.navSelectedInkFor(true)
            : AppColors.resolveInk(Colors.white, bg))
        : AppColors.textSecondary(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '$label view',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: selected && !dark
                ? null
                : Border.all(
                    color: selected && dark
                        ? AppColors.brandBright.withValues(alpha: 0.35)
                        : AppColors.border(context),
                  ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

class _PastelCategoryCard extends StatelessWidget {
  final String category;
  final int amountMinor;
  final int totalMinor;
  final bool hidden;
  final VoidCallback? onTap;

  const _PastelCategoryCard({
    required this.category,
    required this.amountMinor,
    required this.totalMinor,
    required this.hidden,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final surface = dark
        ? AppColors.darkSurfaceAlt
        : AppPastel.categorySurface(category);
    final ink = dark ? AppColors.textPrimary(context) : AppPastel.inkOn(surface);
    final labelInk = dark
        ? AppColors.textSecondary(context)
        : ink.withValues(alpha: 0.9);
    final wellBg = AppPastel.categoryDarkWell(category);
    final wellInk = dark
        ? AppColors.resolveInk(
            Color.lerp(AppPastel.categoryChartColor(category), Colors.white, 0.25) ??
                Colors.white,
            wellBg,
          )
        : ink;
    final svg = CategoryStyle.svgFor(category);
    final pct = totalMinor > 0 ? amountMinor * 100.0 / totalMinor : 0.0;
    final pctLabel = hidden ? '••%' : (pct > 0 && pct < 1 ? '<1%' : '${pct.round()}%');
    final amountLabel =
        hidden ? '₹ ••••' : Formatters.currency.format(amountMinor);

    return Semantics(
      button: onTap != null,
      label: '$category, $amountLabel, $pctLabel',
      excludeSemantics: true,
      child: Material(
        color: surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: dark ? BorderSide(color: AppColors.borderDark) : BorderSide.none,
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
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: wellBg,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Center(
                          child: svg != null
                              ? AppSvgIcon(svg, size: 18, color: wellInk)
                              : AppGlyphIcon(
                                  CategoryStyle.icon(category),
                                  size: 18,
                                  color: wellInk,
                                ),
                        ),
                      )
                    else if (svg != null)
                      AppSvgIcon(svg, size: 22, color: ink)
                    else
                      AppGlyphIcon(
                        CategoryStyle.icon(category),
                        size: 22,
                        color: ink,
                      ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: dark
                            ? AppColors.darkSurfaceElevated
                            : AppPastel.pillFill,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        pctLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: dark
                              ? AppColors.textPrimary(context)
                              : AppPastel.pillInk,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  category,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: labelInk,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    amountLabel,
                    maxLines: 1,
                    style: AppText.amount(
                      context,
                      size: 20,
                      weight: FontWeight.w800,
                      color: ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
