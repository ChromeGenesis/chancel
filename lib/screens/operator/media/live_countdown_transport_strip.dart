import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';

/// Top control strip showing live countdown state, ticking time digits, and transport buttons.
class LiveCountdownTransportStrip extends StatelessWidget {
  final CountdownItem activeCd;
  final bool isRunning;
  final int remainingSec;
  final DisplaySyncService displaySync;

  const LiveCountdownTransportStrip({
    super.key,
    required this.activeCd,
    required this.isRunning,
    required this.remainingSec,
    required this.displaySync,
  });

  Widget _buildQuickAdjustButton(BuildContext context, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(20),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.white.withAlpha(30)),
        ),
        child: Text(
          label,
          style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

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
        border: Border.all(
          color: colors.primary.withAlpha(120),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: colors.goldGlow,
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: isRunning ? colors.live : colors.goldPrimary,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isRunning
                          ? Icons.fiber_manual_record
                          : Icons.pause,
                      size: 10,
                      color: colors.liveBadgeText,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isRunning ? 'LIVE ON AIR' : 'PAUSED',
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      activeCd.title,
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      activeCd.subtitle,
                      style: GoogleFonts.outfit(
                        fontSize: 10.5,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              // Time Digits
              Text(
                formatDurationMs(remainingSec.abs() * 1000),
                style: GoogleFonts.outfit(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: remainingSec < 0
                      ? colors.roseDanger
                      : colors.primary,
                  letterSpacing: 1.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Transport Control Buttons
          Row(
            children: [
              // Play/Pause button
              ElevatedButton.icon(
                icon: Icon(
                  isRunning ? Icons.pause : Icons.play_arrow,
                  size: 16,
                ),
                label: Text(isRunning ? 'Pause' : 'Start'),
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      isRunning ? colors.surfaceVariant : colors.primary,
                  foregroundColor:
                      isRunning ? colors.textPrimary : colors.liveBadgeText,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: displaySync.toggleCountdownPlay,
              ),
              const SizedBox(width: 8),
              // Reset button
              OutlinedButton.icon(
                icon: const Icon(Icons.restart_alt, size: 15),
                label: const Text('Reset'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.textSecondary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: displaySync.resetCountdown,
              ),
              const SizedBox(width: 8),
              // -1m / +1m / +5m
              _buildQuickAdjustButton(
                context,
                '-1m',
                () => displaySync.adjustCountdownSeconds(-60),
              ),
              const SizedBox(width: 4),
              _buildQuickAdjustButton(
                context,
                '+1m',
                () => displaySync.adjustCountdownSeconds(60),
              ),
              const SizedBox(width: 4),
              _buildQuickAdjustButton(
                context,
                '+5m',
                () => displaySync.adjustCountdownSeconds(300),
              ),
              const Spacer(),
              // End / Show Logo
              OutlinedButton.icon(
                icon: Icon(
                  Icons.stop_circle_outlined,
                  size: 15,
                  color: colors.roseDanger,
                ),
                label: Text(
                  'End Countdown',
                  style: TextStyle(color: colors.roseDanger),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(
                    color: colors.roseDanger.withAlpha(120),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: displaySync.showLogo,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
