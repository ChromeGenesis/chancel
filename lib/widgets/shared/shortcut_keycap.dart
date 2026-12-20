import 'package:flutter/material.dart';

import '../../services/theme_service.dart';
import 'text_style_cache.dart';

/// A compact keycap-style badge for an inline keyboard shortcut.
///
/// Shared by buttons and fields that teach an accelerator without requiring
/// the operator to hover for a tooltip.
class ShortcutKeycap extends StatelessWidget {
  final String label;
  final Color? background;
  final Color? borderColor;
  final Color? textColor;
  final double fontSize;

  const ShortcutKeycap({
    super.key,
    required this.label,
    this.background,
    this.borderColor,
    this.textColor,
    this.fontSize = 10.5,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2.5),
      decoration: BoxDecoration(
        color: background ?? colors.surfaceVariant,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: borderColor ?? colors.borderSubtle),
      ),
      child: Text(
        label,
        maxLines: 1,
        softWrap: false,
        style: OutfitStyle.get(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
          height: 1.0,
          color: textColor ?? colors.textSecondary,
        ),
      ),
    );
  }
}
