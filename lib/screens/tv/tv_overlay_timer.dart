import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../widgets/glass_widgets.dart';
import 'tv_alert_ticker.dart';

/// A countdown that floats in a screen corner *over* the live content.
///
/// Painted as a sibling of the content slot in the projector's Stack, never
/// inside it. That is the whole reason slide proportions survive: the content
/// column (its padding, `FittedBox` fit, `ConstrainedBox` width and the
/// per-content font scaling in `tv_display_screen`) is byte-for-byte what it
/// is without a timer, so scripture lyric sizes and line wrapping cannot
/// change because a clock appeared. The overlay lives entirely in the corner
/// margin the projector already reserves — the 56/40 px frame padding plus the
/// 1680 px content cap — i.e. the one part of the frame that never carries
/// text.
///
/// Sizing is derived from the short screen side rather than spammed in fixed
/// pixels, so a 4K projector and a 1280×720 confidence feed get the same
/// *proportional* timer.
class TvOverlayTimer extends StatelessWidget {
  final OverlayTimer timer;

  /// Monitor-pane rendering: fixed compact metrics instead of
  /// screen-relative ones (the pane scales a 720×405 stage with a FittedBox,
  /// so the pane's own pixel budget is what matters).
  final bool isPreview;

  /// Extra distance from the bottom edge. The live alert lower-third owns
  /// that band, so a bottom-docked timer is lifted clear of it.
  final double bottomInset;

  /// Test seam: wall clock in ms. Production leaves this null and every
  /// calculation reads [DateTime.now].
  final int Function()? clockMs;

  const TvOverlayTimer({
    super.key,
    required this.timer,
    this.isPreview = false,
    this.bottomInset = 0,
    this.clockMs,
  });

  /// Alignment for [OverlayCorner], in one place so the projector and the
  /// operator's corner picker can never disagree.
  static Alignment alignmentOf(OverlayCorner corner) {
    switch (corner) {
      case OverlayCorner.topLeft:
        return Alignment.topLeft;
      case OverlayCorner.topRight:
        return Alignment.topRight;
      case OverlayCorner.bottomLeft:
        return Alignment.bottomLeft;
      case OverlayCorner.bottomRight:
        return Alignment.bottomRight;
    }
  }

  /// How far a bottom-docked timer must sit above the alert lower-third while
  /// one is on air, so two overlays never fight for the same band. SSOT for
  /// the projector and the confidence monitor, which each used to spell out
  /// the ticker's height by hand. Blackout needs no case here: the projector
  /// returns a black frame before any of this is built.
  static double bottomInsetFor({
    required OverlayTimer timer,
    required bool alertOnAir,
    required bool isPreview,
    double stageHeight = 0,
  }) => timer.corner.isBottom && alertOnAir
      ? TvAlertTicker.heightOf(isPreview: isPreview, stageHeight: stageHeight)
      : 0.0;

  @override
  Widget build(BuildContext context) {
    return CountdownTicker(
      timer: timer,
      clockMs: clockMs,
      builder: (context, remaining) => _buildFrame(context, remaining),
    );
  }

  Widget _buildFrame(BuildContext context, int remaining) {
    final isFinished = remaining <= 0;
    final isOvertime = remaining < 0 && timer.countUpWhenFinished;
    final displaySec = isFinished ? remaining.abs() : remaining;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isPreview = this.isPreview;
        // Screen-relative metrics for the projector; fixed compact ones for
        // the monitor pane.
        final shortSide = constraints.biggest.shortestSide;
        // Monitor-pane metrics are tuned for the ~300 px-wide preview box:
        // big enough to read there, small enough that the pill still covers
        // the same corner fraction of the frame it covers on the wall. The
        // fullscreen preview pop-out passes isPreview:false and therefore
        // shows true projector proportions.
        final double digitsSize = isPreview
            ? 11.0
            : (shortSide * 0.052).clamp(22.0, 104.0);
        final double titleSize = isPreview
            ? 6.0
            : (digitsSize * 0.28).clamp(11.0, 30.0);
        final double padH = isPreview ? 6.0 : digitsSize * 0.40;
        final double padV = isPreview ? 4.0 : digitsSize * 0.24;
        final double radius = isPreview ? 6.0 : digitsSize * 0.28;
        final double barHeight = isPreview
            ? 2.0
            : (digitsSize * 0.07).clamp(2.0, 7.0);
        final double barWidth = isPreview ? 44.0 : digitsSize * 2.6;
        final double margin = isPreview
            ? 6.0
            : (shortSide * 0.026).clamp(14.0, 48.0);

        final accent = isOvertime
            ? const Color(0xFFFF5252)
            : (isFinished ? const Color(0xFF4ADE80) : Colors.white);
        final total = timer.totalSeconds > 0 ? timer.totalSeconds : 1;
        final progress = (remaining.clamp(0, total) / total).clamp(0.0, 1.0);

        final timeStr =
            '${isOvertime ? '+' : ''}${formatDurationMs(displaySec * 1000)}';

        final digits = FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            timeStr,
            maxLines: 1,
            style: OutfitStyle.get(
              fontSize: digitsSize,
              fontWeight: FontWeight.w800,
              letterSpacing: isPreview ? 0.5 : digitsSize * 0.04,
              color: accent,
              shadows: [
                if (!isPreview)
                  Shadow(
                    color: Colors.black.withAlpha(220),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
              ],
            ),
          ),
        );
        Widget body = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (timer.title.isNotEmpty) ...[
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: barWidth),
                child: Text(
                  timer.title.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OutfitStyle.get(
                    fontSize: titleSize,
                    fontWeight: FontWeight.w700,
                    letterSpacing: isPreview ? 0.6 : titleSize * 0.12,
                    color: accent.withAlpha(215),
                  ),
                ),
              ),
              SizedBox(height: padV * 0.45),
            ],
            SizedBox(width: barWidth, child: digits),
            SizedBox(height: isPreview ? 4 : digitsSize * 0.20),
            // Progress rail — at-a-glance "how much is left" without reading
            // the digits from the back of the room.
            Container(
              width: barWidth,
              height: barHeight,
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(38),
                borderRadius: BorderRadius.circular(barHeight),
              ),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: progress,
                child: Container(
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(barHeight),
                  ),
                ),
              ),
            ),
          ],
        );

        if (timer.style == OverlayTimerStyle.scrim) {
          // Scrim panel: guarantees contrast for the digits over a full-bleed
          // photo or a pale lyric slide, where bare text washes out.
          body = Container(
            padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
            decoration: BoxDecoration(
              color: Colors.black.withAlpha(isPreview ? 150 : 172),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: Colors.white.withAlpha(28),
                width: isPreview ? 0.8 : 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(120),
                  blurRadius: isPreview ? 4 : 18,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: body,
          );
        }

        return Padding(
          padding: EdgeInsets.only(
            left: margin,
            right: margin,
            top: margin,
            bottom: margin + bottomInset,
          ),
          child: Align(
            alignment: alignmentOf(timer.corner),
            child: RepaintBoundary(
              child: Semantics(
                label: 'Overlay timer ${timer.title}: $timeStr',
                child: body,
              ),
            ),
          ),
        );
      },
    );
  }
}
