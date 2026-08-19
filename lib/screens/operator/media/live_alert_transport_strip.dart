import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';
import '../../tv/tv_alert_ticker.dart';

/// Top control strip displaying the currently-active scrolling alert ticker with live controls.
class LiveAlertTransportStrip extends StatelessWidget {
  final AlertItem activeAlert;
  final DisplaySyncService displaySync;
  final VoidCallback onEdit;

  const LiveAlertTransportStrip({
    super.key,
    required this.activeAlert,
    required this.displaySync,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colors.primary.withAlpha(isDark ? 35 : 45),
            colors.surface.withAlpha(isDark ? 160 : 200),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.primary.withAlpha(120), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: colors.goldGlow,
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header Row ──────────────────────────────────────────────
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.live,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.fiber_manual_record,
                      size: 10,
                      color: colors.liveBadgeText,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'ALERT LIVE ON AIR',
                      style: GoogleFonts.outfit(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: colors.liveBadgeText,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.primary.withAlpha(30),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: colors.primary.withAlpha(80)),
                ),
                child: Text(
                  activeAlert.category.toUpperCase(),
                  style: GoogleFonts.outfit(
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                    color: colors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Speed: ${activeAlert.speed.toUpperCase()} · ${activeAlert.loopCount == 0 ? "Continuous" : "${activeAlert.loopCount}x Loop"}',
                style: GoogleFonts.outfit(
                  fontSize: 10.5,
                  color: colors.textSecondary,
                ),
              ),
              const Spacer(),

              // Edit Button
              IconButton(
                icon: const Icon(Icons.edit_outlined, size: 16),
                color: colors.textSecondary,
                tooltip: 'Edit Active Alert',
                onPressed: onEdit,
              ),

              // Dismiss / Stop Button
              OutlinedButton.icon(
                icon: Icon(
                  Icons.stop_circle_outlined,
                  size: 15,
                  color: colors.roseDanger,
                ),
                label: Text(
                  'Dismiss Alert',
                  style: TextStyle(
                    color: colors.roseDanger,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: colors.roseDanger.withAlpha(140)),
                  backgroundColor: colors.roseDanger.withAlpha(20),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: displaySync.dismissAlert,
              ),
            ],
          ),
          const SizedBox(height: 10),

          // ── Realtime Marquee Ticker Preview Box ──────────────────────
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: colors.border.withAlpha(isDark ? 45 : 30),
              ),
            ),
            child: TvAlertTicker(
              key: ValueKey(
                'strip_alert_${activeAlert.id}_${activeAlert.createdAtEpochMs}',
              ),
              alert: activeAlert,
              isPreview: true,
            ),
          ),
        ],
      ),
    );
  }
}
