import 'package:flutter/material.dart';

import '../../services/theme_service.dart';
import '../shared/text_style_cache.dart';

/// Reusable numeric stepper with increment/decrement buttons.
///
/// Used in countdown editor, timer modals, and any place that needs
/// a ± control for integer values.
class GlassNumberStepper extends StatelessWidget {
  final String label;
  final int value;
  final int min;
  final int max;
  final int step;
  final ValueChanged<int> onChanged;

  const GlassNumberStepper({
    super.key,
    required this.label,
    required this.value,
    this.min = 0,
    this.max = 9999,
    this.step = 1,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surface.withAlpha(isDark ? 140 : 180),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: colors.border.withAlpha(isDark ? 30 : 20),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: OutfitStyle.get(
              fontSize: 12,
              color: colors.textSecondary,
            ),
          ),
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.remove, size: 16),
                visualDensity: VisualDensity.compact,
                onPressed: value > min
                    ? () => onChanged(value - step)
                    : null,
              ),
              Text(
                value.toString().padLeft(2, '0'),
                style: OutfitStyle.get(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: colors.primary,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add, size: 16),
                visualDensity: VisualDensity.compact,
                onPressed: value < max
                    ? () => onChanged(value + step)
                    : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
