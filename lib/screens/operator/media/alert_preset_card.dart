import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// Card showing alert preset metadata with 1-click broadcast & edit actions.
///
/// The footer carries only the edit action (the whole card broadcasts on tap),
/// so [isCurrent] shows up as the card's own selection styling rather than as
/// a caption.
///
/// Icon and color mappings have been moved to [AlertItem.iconForName] and
/// [AlertItem.colorForStyle] — this widget only renders, it no longer
/// owns the mapping logic.
class AlertPresetCard extends StatelessWidget {
  final AlertItem preset;
  final bool isCurrent;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  /// Optional "schedule this alert for later" action, and whether one of this
  /// preset's schedules is already pending.
  final VoidCallback? onSchedule;
  final bool isScheduled;

  const AlertPresetCard({
    super.key,
    required this.preset,
    required this.isCurrent,
    required this.onTap,
    required this.onEdit,
    this.onSchedule,
    this.isScheduled = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accentColor = AlertItem.colorForStyle(preset.style);

    return Semantics(
      button: true,
      label: 'Broadcast ${preset.category} alert. ${preset.text}',
      onTap: onTap,
      child: InteractiveCardShell(
        isSelected: isCurrent,
        onTap: onTap,
        accentColor: accentColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header Tag ──────────────────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                PresetCategoryTag(
                  color: accentColor,
                  label: preset.category,
                  icon: AlertItem.iconForName(preset.iconName),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.repeat_rounded,
                      size: 11,
                      color: isCurrent ? accentColor : colors.textMuted,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      preset.loopCount == 0 ? '∞' : '${preset.loopCount}x',
                      style: OutfitStyle.get(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: isCurrent ? accentColor : colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),

            // ── Alert Message Snippet ───────────────────────────────
            const SizedBox(height: 10),
            Text(
              preset.text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: OutfitStyle.get(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.35,
                color: colors.textPrimary,
              ),
            ),
            const Spacer(),

            // ── Bottom Action Row ───────────────────────────────────
            PresetCardFooter(
              accentColor: accentColor,
              onEdit: onEdit,
              onSchedule: onSchedule,
              isScheduled: isScheduled,
            ),
          ],
        ),
      ),
    );
  }
}
