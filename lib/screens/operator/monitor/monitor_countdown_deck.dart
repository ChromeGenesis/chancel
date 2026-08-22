import 'package:flutter/material.dart';

import '../../../../models/models.dart';
import '../../../../services/display_sync.dart';
import '../../../../services/theme_service.dart';
import '../../../../widgets/glass_widgets.dart';

/// Countdown timer transport deck and quick adjustments for the operator monitor.
class MonitorCountdownDeck extends StatelessWidget {
  final DisplaySyncService displaySync;
  final DisplayState state;

  const MonitorCountdownDeck({
    super.key,
    required this.displaySync,
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final cd = state.activeCountdown!;

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Top Bar: Header & Centered Pause / Reset ──
        Row(
          children: [
            // Left: Header
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.timer_outlined, size: 13, color: colors.goldPrimary),
                const SizedBox(width: 5),
                const SectionLabel(
                  'COUNTDOWN',
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ],
            ),
            const Spacer(),

            // Center: Main Transport (Pause/Start & Reset)
            _CountdownActionButton(
              icon: cd.isRunning
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
              label: cd.isRunning ? 'Pause' : 'Start',
              color: cd.isRunning ? colors.goldPrimary : colors.emeraldLive,
              onTap: displaySync.toggleCountdownPlay,
            ),
            const SizedBox(width: 6),
            _CountdownActionButton(
              icon: Icons.restart_alt_rounded,
              label: 'Reset',
              color: colors.textPrimary,
              onTap: displaySync.resetCountdown,
            ),
            const Spacer(),
          ],
        ),

        // ── Bottom Row: Quick Increment & Decrement Buttons ──
        Row(
          children: [
            Expanded(
              child: _CountdownQuickAdjustButton(
                label: '-5m',
                tooltip: 'Subtract 5 minutes',
                onPressed: () => displaySync.adjustCountdownSeconds(-300),
                isNegative: true,
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: _CountdownQuickAdjustButton(
                label: '-1m',
                tooltip: 'Subtract 1 minute',
                onPressed: () => displaySync.adjustCountdownSeconds(-60),
                isNegative: true,
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: _CountdownQuickAdjustButton(
                label: '-30s',
                tooltip: 'Subtract 30 seconds',
                onPressed: () => displaySync.adjustCountdownSeconds(-30),
                isNegative: true,
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: _CountdownQuickAdjustButton(
                label: '+30s',
                tooltip: 'Add 30 seconds',
                onPressed: () => displaySync.adjustCountdownSeconds(30),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: _CountdownQuickAdjustButton(
                label: '+1m',
                tooltip: 'Add 1 minute',
                onPressed: () => displaySync.adjustCountdownSeconds(60),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: _CountdownQuickAdjustButton(
                label: '+5m',
                tooltip: 'Add 5 minutes',
                onPressed: () => displaySync.adjustCountdownSeconds(300),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CountdownActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _CountdownActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: color.withAlpha(25),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withAlpha(80)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 3),
            Text(
              label,
              style: OutfitStyle.get(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CountdownQuickAdjustButton extends StatelessWidget {
  final String label;
  final String tooltip;
  final VoidCallback onPressed;
  final bool isNegative;

  const _CountdownQuickAdjustButton({
    required this.label,
    required this.tooltip,
    required this.onPressed,
    this.isNegative = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = isNegative ? colors.roseDanger : colors.goldPrimary;

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color.withAlpha(25),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withAlpha(70)),
          ),
          child: Text(
            label,
            style: FiraCodeStyle.get(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
            maxLines: 1,
          ),
        ),
      ),
    );
  }
}
