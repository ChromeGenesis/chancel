import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/theme_service.dart';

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
        color: isDark
            ? const Color(0xFF0A0A0A).withAlpha(160)
            : Colors.black.withAlpha(15),
        borderRadius: BorderRadius.circular(10.0),
        border: Border.all(
          color: isDark
              ? Colors.white.withAlpha(25)
              : Colors.black.withAlpha(20),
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
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isDark ? colors.goldPrimary : const Color(0xFFD97706))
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
                        ? (isDark ? const Color(0xFF0A0A0A) : Colors.white)
                        : (isDark ? Colors.white70 : const Color(0xFF475569)),
                    size: 15,
                  ),
                  child: DefaultTextStyle(
                    style: GoogleFonts.outfit(
                      color: isSelected
                          ? (isDark ? const Color(0xFF0A0A0A) : Colors.white)
                          : (isDark ? Colors.white70 : const Color(0xFF475569)),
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

/// Custom sleek glass selector dropdown to eliminate standard Material dropdowns.
class GlassSelect<T> extends StatelessWidget {
  final T value;
  final List<GlassSelectItem<T>> items;
  final ValueChanged<T?> onChanged;
  final String? label;
  final Widget? prefixIcon;

  const GlassSelect({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.label,
    this.prefixIcon,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final selectedItem = items.firstWhere(
      (it) => it.value == value,
      orElse: () => items.first,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(
            label!,
            style: GoogleFonts.outfit(
              color: colors.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
        ],
        Theme(
          data: Theme.of(context).copyWith(
            popupMenuTheme: PopupMenuThemeData(
              color: colors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: isDark
                      ? Colors.white.withAlpha(35)
                      : Colors.black.withAlpha(20),
                ),
              ),
              surfaceTintColor: Colors.transparent,
            ),
          ),
          child: PopupMenuButton<T>(
            initialValue: value,
            onSelected: onChanged,
            tooltip: '',
            offset: const Offset(0, 36),
            itemBuilder: (ctx) {
              return items.map((item) {
                final isCurrent = item.value == value;
                return PopupMenuItem<T>(
                  value: item.value,
                  height: 36,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        item.label,
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          color: isCurrent
                              ? colors.goldPrimary
                              : colors.textPrimary,
                          fontWeight: isCurrent
                              ? FontWeight.bold
                              : FontWeight.w500,
                        ),
                      ),
                      if (isCurrent)
                        Icon(Icons.check, size: 14, color: colors.goldPrimary),
                    ],
                  ),
                );
              }).toList();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: colors.inputBackground,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: colors.inputBorder, width: 1.0),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (prefixIcon != null) ...[
                          prefixIcon!,
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            selectedItem.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.outfit(
                              fontSize: 12,
                              color: colors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.unfold_more_rounded,
                    size: 16,
                    color: colors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class GlassSelectItem<T> {
  final T value;
  final String label;

  const GlassSelectItem({required this.value, required this.label});
}
