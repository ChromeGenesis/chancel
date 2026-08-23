import 'package:flutter/material.dart';
import 'text_style_cache.dart';

import '../../services/theme_service.dart';

/// Shared bottom action row used by preset cards (alerts, countdowns, etc.).
///
/// Renders:
/// * A broadcast-status label that reads "Broadcasting Now" while [isCurrent]
///   and "Click to Broadcast" otherwise.
/// * A compact edit icon button on the trailing edge.
///
/// The [accentColor] drives the active label colour; [onEdit] is triggered
/// when the icon button is tapped.
class PresetCardFooter extends StatelessWidget {
  final bool isCurrent;
  final Color accentColor;
  final VoidCallback onEdit;

  const PresetCardFooter({
    super.key,
    required this.isCurrent,
    required this.accentColor,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          isCurrent ? 'Broadcasting Now' : 'Click to Broadcast',
          style: OutfitStyle.get(
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            color: isCurrent ? accentColor : colors.textMuted,
          ),
        ),
        InkWell(
          onTap: onEdit,
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.all(3.0),
            child: Icon(
              Icons.edit_outlined,
              size: 14,
              color: colors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

/// Compact pill-shaped category / style tag used in preset-card headers.
///
/// Renders an optional [icon] followed by [label] in uppercase, all tinted
/// with [color]. Matches the decoration used in [AlertPresetCard] and
/// [CountdownPresetCard].
class PresetCategoryTag extends StatelessWidget {
  final Color color;
  final String label;

  /// Optional leading icon. When omitted only the text label is shown.
  final IconData? icon;

  const PresetCategoryTag({
    super.key,
    required this.color,
    required this.label,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(35),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withAlpha(80), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label.toUpperCase(),
              style: OutfitStyle.get(
                fontSize: 9,
                fontWeight: FontWeight.w800,
                color: color,
                letterSpacing: 0.5,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
