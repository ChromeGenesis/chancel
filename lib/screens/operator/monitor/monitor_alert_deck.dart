import 'package:flutter/material.dart';

import '../../../../models/models.dart';
import '../../../../services/display_sync.dart';
import '../../../../services/theme_service.dart';
import '../../../../widgets/alert_editor_modal.dart';
import '../../../../widgets/glass_widgets.dart';

/// Active ticker alert transport deck for the operator monitor.
class MonitorAlertDeck extends StatelessWidget {
  final DisplaySyncService displaySync;
  final AlertItem alert;

  const MonitorAlertDeck({
    super.key,
    required this.displaySync,
    required this.alert,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header: Badge + Category + Speed/Loop Indicators
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                LiveBadge(
                  label: 'ALERT LIVE',
                  color: colors.goldPrimary,
                  textColor: Colors.black,
                  showDot: true,
                  fontSize: 8.5,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  borderRadius: 4,
                  margin: EdgeInsets.zero,
                ),
                const SizedBox(width: 6),
                PresetCategoryTag(
                  color: AlertItem.colorForStyle(alert.style),
                  label: alert.category,
                ),
              ],
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface.withAlpha(isDark ? 100 : 150),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: colors.border.withAlpha(isDark ? 40 : 25),
                    ),
                  ),
                  child: Text(
                    alert.speed.toUpperCase(),
                    style: OutfitStyle.get(
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface.withAlpha(isDark ? 100 : 150),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: colors.border.withAlpha(isDark ? 40 : 25),
                    ),
                  ),
                  child: Text(
                    alert.loopCount == 0 ? '∞ LOOP' : '${alert.loopCount}X',
                    style: OutfitStyle.get(
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),

        // Live text preview snippet
        Text(
          alert.text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: OutfitStyle.get(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: colors.textPrimary,
          ),
        ),

        // Action Transport Buttons
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _AlertDeckPillButton(
              label: 'Edit Alert',
              icon: Icons.edit_outlined,
              color: colors.primary,
              backgroundAlpha: 30,
              borderAlpha: 90,
              onTap: () {
                AlertEditorModal.show(
                  context,
                  initial: alert,
                  onSaveAndBroadcast: (updated) {
                    displaySync.setLiveAlert(updated);
                  },
                );
              },
            ),
            _AlertDeckPillButton(
              label: 'Dismiss',
              icon: Icons.stop_circle_outlined,
              color: colors.roseDanger,
              backgroundAlpha: 35,
              borderAlpha: 120,
              fontWeight: FontWeight.w800,
              onTap: displaySync.dismissAlert,
            ),
          ],
        ),
      ],
    );
  }
}

class _AlertDeckPillButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final int backgroundAlpha;
  final int borderAlpha;
  final FontWeight fontWeight;
  final VoidCallback onTap;

  const _AlertDeckPillButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.backgroundAlpha,
    required this.borderAlpha,
    required this.onTap,
    this.fontWeight = FontWeight.bold,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: color.withAlpha(backgroundAlpha),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withAlpha(borderAlpha)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: OutfitStyle.get(
                fontSize: 9.5,
                fontWeight: fontWeight,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
