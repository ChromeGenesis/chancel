import 'package:flutter/material.dart';
import '../shared/text_style_cache.dart';

import '../../services/theme_service.dart';

/// Glass Chip for tags, presets, and recent selections.
class GlassChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final Widget? icon;

  /// Renders [icon] alone, dropping the text and tightening the padding.
  /// For filter rows that must stay on one line in a narrow column: the word
  /// is the first thing that has to go, not the whole chip.
  ///
  /// Requires [icon] and a [tooltip] — an icon-only chip with no text needs
  /// both a hover hint and a semantics label to say what it is, which is what
  /// [tooltip] provides.
  final bool iconOnly;

  /// Hover hint. Also supplies the accessibility label, so it is required in
  /// practice whenever [iconOnly] is set.
  final String? tooltip;

  const GlassChip({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.icon,
    this.iconOnly = false,
    this.tooltip,
  }) : assert(
          !iconOnly || icon != null,
          'An icon-only chip has nothing to render without an icon',
        );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final bg = isSelected
        ? colors.goldPrimary.withAlpha(45)
        : colors.border.withAlpha(15);

    final border = isSelected
        ? colors.goldPrimary
        : colors.border.withAlpha(25);

    final textCol = isSelected ? colors.goldPrimary : colors.textSecondary;

    final chip = MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          clipBehavior: Clip.antiAlias,
child: Container(
              // Uniform height across every chip. Without it an icon-only chip
              // is shorter than a labelled one (no text line box) and sits a
              // couple of pixels off its neighbours in a row.
              constraints: const BoxConstraints(minHeight: 26),
              padding: EdgeInsets.symmetric(
                horizontal: iconOnly ? 7 : 10,
                vertical: 5,
              ),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border, width: 1.0),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  IconTheme(
                    data: IconThemeData(color: textCol, size: 13),
                    child: icon!,
                  ),
                  if (!iconOnly) const SizedBox(width: 4),
                ],
                if (!iconOnly)
                  Text(
                    label,
                    style: OutfitStyle.get(
                      fontSize: 11,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.w500,
                      color: textCol,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    if (tooltip == null) return chip;
    return Tooltip(message: tooltip!, child: chip);
  }
}

/// Glass segmented selector for Theme Switcher (Dark / Light / System) & multi-choice toggles.
class GlassSegmentedControl<T> extends StatelessWidget {
  final T selectedValue;
  final Map<T, Widget> children;
  final ValueChanged<T> onValueChanged;

  const GlassSegmentedControl({
    super.key,
    required this.selectedValue,
    required this.children,
    required this.onValueChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Container(
      padding: const EdgeInsets.all(3.0),
      decoration: BoxDecoration(
        color: colors.surfaceGlass,
        borderRadius: BorderRadius.circular(10.0),
        border: Border.all(
          color: colors.borderSubtle,
          width: 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: children.entries.map((entry) {
          final isSelected = entry.key == selectedValue;
          return GestureDetector(
            onTap: () => onValueChanged(entry.key),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7.0),
              clipBehavior: Clip.antiAlias,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isDark ? colors.goldPrimary : colors.textGold)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(7.0),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: colors.goldGlow,
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: IconTheme(
                  data: IconThemeData(
                    color: isSelected
                        ? colors.scaffoldBackground
                        : colors.textSecondary,
                    size: 15,
                  ),
                  child: DefaultTextStyle(
                    style: OutfitStyle.get(
                      color: isSelected
                          ? colors.scaffoldBackground
                          : colors.textSecondary,
                      fontSize: 11,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.w500,
                    ),
                    child: entry.value,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

