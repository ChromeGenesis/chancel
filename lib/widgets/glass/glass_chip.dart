import 'package:flutter/material.dart';
import '../shared/text_style_cache.dart';

import '../../services/theme_service.dart';

/// Glass Chip for tags, presets, and recent selections.
class GlassChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final Widget? icon;

  const GlassChip({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.icon,
  });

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

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          clipBehavior: Clip.antiAlias,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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
                  const SizedBox(width: 4),
                ],
                Text(
                  label,
                  style: OutfitStyle.get(
                    fontSize: 11,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: textCol,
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

