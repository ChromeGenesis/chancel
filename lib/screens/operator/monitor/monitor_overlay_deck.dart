import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// One overlay currently floating *over* the live output, described in the
/// terms the monitor pane needs to control it.
///
/// Overlays are not content. They ride outside the content slot
/// ([DisplayState.overlayTimer]) and stay on air across verse → song → media
/// transitions — which is exactly why they need a control surface of their
/// own: every deck in `MonitorActiveDeck` controls the slot, and none of them
/// can reach the clock the congregation is watching.
///
/// The pane never talks to an overlay type directly; it renders whatever
/// [activeMonitorOverlays] hands it. A future overlay (a lower-third bug, a
/// message ticker, a scoreboard…) becomes controllable by adding one entry
/// there and nothing else — the strip below already knows how to render a
/// live clock, a hold/reset pair and a dismiss.
class MonitorOverlay {
  /// Stable identity. Drives the strip's key, so swapping one overlay out for
  /// another does not carry the first one's element state into its row.
  final String id;

  final IconData icon;

  /// What *kind* of overlay this is, e.g. `COUNTDOWN`.
  final String label;

  /// Which instance of it, e.g. `Sunday Service · pinned`.
  final String detail;

  /// Live readout when the overlay has a clock; null when it counts nothing
  /// (the strip then shows identity and transport only).
  final LiveCountdown? clock;

  /// Whether the overlay is currently advancing. Drives the play/pause glyph
  /// and the two tooltips that go with it.
  final bool isRunning;

  final VoidCallback onTogglePlay;
  final VoidCallback onReset;
  final VoidCallback onDismiss;

  /// Optional placement/format nudge — the countdown cycles screen corners.
  /// Null for an overlay with nowhere else to go.
  final MonitorOverlayAction? secondary;

  const MonitorOverlay({
    required this.id,
    required this.icon,
    required this.label,
    required this.detail,
    required this.isRunning,
    required this.onTogglePlay,
    required this.onReset,
    required this.onDismiss,
    this.clock,
    this.secondary,
  });
}

/// A secondary overlay action, rendered as one more icon button.
class MonitorOverlayAction {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const MonitorOverlayAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });
}

/// Every overlay on the output right now, in the order the pane should stack
/// its strips.
///
/// This is the single registration point for overlay control: adding an
/// overlay type means appending one block here. Kept a free function so it can
/// be asserted on without pumping a widget.
List<MonitorOverlay> activeMonitorOverlays({
  required DisplayState state,
  required DisplaySyncService displaySync,
}) {
  final overlays = <MonitorOverlay>[];

  // 1. Corner countdown timer.
  final timer = state.overlayTimer;
  if (timer != null) {
    overlays.add(
      MonitorOverlay(
        id: 'overlay_timer_${timer.id}',
        icon: Icons.timer_outlined,
        label: 'COUNTDOWN',
        // Scope matters at a glance: an item-bound timer is about to vanish
        // with the verse it was pinned to, a persistent one is not.
        detail: timer.isGlobal
            ? timer.title
            : '${timer.title} · pinned to this item',
        clock: timer,
        isRunning: timer.isRunning,
        onTogglePlay: displaySync.toggleOverlayTimerPlay,
        onReset: displaySync.resetOverlayTimer,
        onDismiss: displaySync.clearOverlayTimer,
        secondary: MonitorOverlayAction(
          icon: Icons.crop_free,
          tooltip: 'Move to the next corner (now: ${timer.corner.label})',
          onTap: displaySync.cycleOverlayTimerCorner,
        ),
      ),
    );
  }

  return overlays;
}

/// Control strip for the overlays floating over the live output.
///
/// Rendered by `MonitorActiveDeck` *inside* the active-content card, directly
/// above that deck's own transport: the clock painted on the confidence monitor
/// and the buttons that govern it end up in the one card the operator is
/// already working in, right beside the verse/slide transport they drive from.
/// It carries no frame of its own — the hosting card supplies it — because a
/// bordered box inside a bordered card is what made the first, standalone
/// version read as a second deck to go and find.
///
/// Renders nothing at all when no overlay is on air, and `MonitorActiveDeck`
/// then sizes the card exactly as it always did.
class MonitorOverlayDeck extends StatelessWidget {
  final List<MonitorOverlay> overlays;

  /// Height one overlay's controls add to the hosting card.
  ///
  /// The card sizes itself once, up front, and the strip has to fit inside the
  /// room reserved for it: a few pixels of slack cost nothing, an overflow is
  /// a bug. Kept above the strip's natural height, whatever font metrics the
  /// platform resolves the label and the clock to — `overlay_timer_test.dart`
  /// measures the real, rendered strip against this number.
  static const double stripHeight = 58.0;

  /// Breathing room between the overlay controls and the transport below.
  static const double gap = 8.0;

  /// Total card height needed for [count] overlays stacked over a
  /// [baseHeight] content slot. Zero overlays means the card is untouched.
  static double heightWith({required int count, required double baseHeight}) =>
      count == 0 ? baseHeight : baseHeight + count * stripHeight + gap;

  const MonitorOverlayDeck({super.key, required this.overlays});

  @override
  Widget build(BuildContext context) {
    if (overlays.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;
    return Column(
      // A control bar, not a deck: it must claim exactly the height its strips
      // paint, so it can never grow into the deck transport below it.
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final overlay in overlays)
          _OverlayStrip(key: ValueKey(overlay.id), overlay: overlay),
        // A rule, not a frame: this block shares the active-content card with
        // the deck under it, so it is separated rather than boxed.
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Container(height: 1, color: colors.divider),
        ),
      ],
    );
  }
}

/// One overlay's row: identity and live readout on top, transport below.
///
/// Two slim rows rather than one wide one because the pane is a fixed 330 px —
/// a single row big enough to hit (four 30 px buttons, a clock and a title)
/// does not fit, and shrinking the buttons to make it fit would undo the point
/// of having them mid-service.
class _OverlayStrip extends StatelessWidget {
  final MonitorOverlay overlay;

  const _OverlayStrip({super.key, required this.overlay});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final clock = overlay.clock;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(overlay.icon, size: 12, color: colors.goldPrimary),
            const SizedBox(width: 5),
            SectionLabel(
              overlay.label,
              fontSize: 9,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                overlay.detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OutfitStyle.get(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: colors.textMuted,
                ),
              ),
            ),
            if (clock != null) ...[
              const SizedBox(width: 6),
              _OverlayClock(key: ValueKey(overlay.id), timer: clock),
            ],
          ],
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            PresetCardIconButton(
              icon: overlay.isRunning ? Icons.pause : Icons.play_arrow,
              tooltip: overlay.isRunning ? 'Pause overlay' : 'Resume overlay',
              color: overlay.isRunning
                  ? colors.goldPrimary
                  : colors.emeraldLive,
              onTap: overlay.onTogglePlay,
            ),
            PresetCardIconButton(
              icon: Icons.restart_alt_rounded,
              tooltip: 'Reset to full length (paused)',
              onTap: overlay.onReset,
            ),
            if (overlay.secondary != null)
              PresetCardIconButton(
                icon: overlay.secondary!.icon,
                tooltip: overlay.secondary!.tooltip,
                onTap: overlay.secondary!.onTap,
              ),
            PresetCardIconButton(
              icon: Icons.close_rounded,
              tooltip: 'Dismiss overlay',
              color: colors.roseDanger,
              onTap: overlay.onDismiss,
            ),
          ],
        ),
      ],
    );
  }
}

/// The overlay's live readout, ticking once a second and rebuilding only
/// itself so the rest of the monitor pane is not rebuilt 60 times a minute.
///
/// The heartbeat is [CountdownTicker] — the same one behind the projector's
/// corner overlay and the deck's docked card — so a paused, finished or
/// re-targeted clock reads identically on the wall and on both control
/// surfaces.
class _OverlayClock extends StatelessWidget {
  final LiveCountdown timer;

  const _OverlayClock({super.key, required this.timer});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return CountdownTicker(
      timer: timer,
      builder: (context, remaining) {
        final isOvertime = remaining < 0 && timer.countUpWhenFinished;
        // Overtime is the one state that must not be mistaken for "plenty of
        // time left", so it is the only one that turns red.
        final color = isOvertime
            ? colors.roseDanger
            : (timer.isRunning ? colors.goldPrimary : colors.textSecondary);
        return Text(
          '${isOvertime ? '+' : ''}${formatDurationMs(remaining.abs() * 1000)}',
          style: FiraCodeStyle.get(
            fontSize: 13,
            fontWeight: FontWeight.w900,
            color: color,
            letterSpacing: 0.4,
          ),
        );
      },
    );
  }
}
