import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// Card showing countdown preset metadata with instant broadcast & edit actions.
class CountdownPresetCard extends StatelessWidget {
  final CountdownItem preset;
  final bool isCurrent;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  const CountdownPresetCard({
    super.key,
    required this.preset,
    required this.isCurrent,
    required this.onTap,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isTargetTime = preset.targetTime != null;
    final durationStr = isTargetTime
        ? preset.targetTime!
        : formatDurationMs(preset.totalSeconds * 1000);

    return InteractiveCardShell(
      isSelected: isCurrent,
      onTap: onTap,
      accentColor: colors.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // ── Header Row ──────────────────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              PresetCategoryTag(
                color: colors.primary,
                label: isTargetTime ? 'Target: ${preset.targetTime}' : preset.style,
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isTargetTime) ...[
                    Icon(
                      Icons.schedule_rounded,
                      size: 14,
                      color: isCurrent ? colors.primary : colors.textSecondary,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    durationStr,
                    style: OutfitStyle.get(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: isCurrent ? colors.primary : colors.textPrimary,
                    ),
                  ),
                ],
              ),
            ],
          ),
          // ── Title & Subtitle ────────────────────────────────────
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                preset.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OutfitStyle.get(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                preset.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OutfitStyle.get(
                  fontSize: 10,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
          // ── Bottom Action Row ───────────────────────────────────
          PresetCardFooter(
            isCurrent: isCurrent,
            accentColor: colors.primary,
            onEdit: onEdit,
          ),
        ],
      ),
    );
  }
}
