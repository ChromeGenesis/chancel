import 'dart:async';
import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/display_theme_renderer.dart';
import '../../widgets/glass_widgets.dart';

class TvCountdownRender extends StatefulWidget {
  final DisplayState state;
  final double? calculatedHeaderSize;
  final double? calculatedBodySize;
  final bool isPreview;

  const TvCountdownRender({
    super.key,
    required this.state,
    this.calculatedHeaderSize,
    this.calculatedBodySize,
    this.isPreview = false,
  });

  @override
  State<TvCountdownRender> createState() => _TvCountdownRenderState();
}

class _TvCountdownRenderState extends State<TvCountdownRender> {
  Timer? _ticker;
  String _lastTimeString = '';

  @override
  void initState() {
    super.initState();
    _startTicker();
  }

  @override
  void didUpdateWidget(covariant TvCountdownRender oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.activeCountdown?.isRunning !=
            widget.state.activeCountdown?.isRunning ||
        oldWidget.state.activeCountdown?.targetEpochMs !=
            widget.state.activeCountdown?.targetEpochMs) {
      _startTicker();
    }
  }

  void _startTicker() {
    _ticker?.cancel();
    final cd = widget.state.activeCountdown;
    if (cd != null && cd.isRunning) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    }
  }

  void _onTick() {
    if (!mounted) return;
    final cd = widget.state.activeCountdown;
    if (cd == null || !cd.isRunning) {
      _ticker?.cancel();
      return;
    }
    final remaining = cd.calculateRemainingSeconds();
    // Done and not counting up: the frame can never change again — stop the
    // timer entirely. (A restart arrives via didUpdateWidget → _startTicker.)
    if (remaining <= 0 && !cd.countUpWhenFinished) {
      _ticker?.cancel();
      if (remaining < 0 || _lastTimeString != _displayString(cd)) {
        setState(() => _lastTimeString = _displayString(cd));
      }
      return;
    }
    // Early-out: only rebuild when the rendered string actually changes —
    // identical seconds (or a paused-but-running display) re-layout nothing.
    final timeStr = _displayString(cd);
    if (timeStr != _lastTimeString) {
      setState(() => _lastTimeString = timeStr);
    }
  }

  /// The exact string [build] renders for [cd] right now, so the tick can
  /// compare against the last painted frame without re-running the tree.
  String _displayString(CountdownItem cd) {
    final remaining = cd.calculateRemainingSeconds();
    final isFinished = remaining <= 0;
    final isOvertime = isFinished && cd.countUpWhenFinished && remaining < 0;
    final displaySec = isOvertime
        ? remaining.abs()
        : (remaining < 0 ? 0 : remaining);
    return _formatTime(displaySec, isOvertime: isOvertime);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String _formatTime(int totalSec, {bool isOvertime = false}) {
    final prefix = isOvertime ? '+' : '';
    return '$prefix${formatDurationMs(totalSec.abs() * 1000)}';
  }

  @override
  Widget build(BuildContext context) {
    final cd = widget.state.activeCountdown;
    if (cd == null) return const SizedBox.shrink();

    final remaining = cd.calculateRemainingSeconds();
    final isFinished = remaining <= 0;
    final isOvertime = isFinished && cd.countUpWhenFinished && remaining < 0;
    final displaySec = isOvertime
        ? remaining.abs()
        : (remaining < 0 ? 0 : remaining);
    final timeStr = _formatTime(displaySec, isOvertime: isOvertime);
    _lastTimeString = timeStr;

    final total = cd.totalSeconds > 0 ? cd.totalSeconds : 1;
    final progress = (remaining.clamp(0, total) / total).clamp(0.0, 1.0);

    final isPreview = widget.isPreview;
    final scale = isPreview ? 0.22 : 1.0;

    final headerColor = DisplayThemeRenderer.getHeaderColor(widget.state);
    final accentColor = DisplayThemeRenderer.getPrimaryAccent(widget.state);

    final titleSize = (widget.calculatedHeaderSize ?? (48.0 * scale)).clamp(
      14.0,
      72.0,
    );
    final subtitleSize = (titleSize * 0.46).clamp(10.0, 32.0);
    final digitsSize = isPreview ? 28.0 : 130.0;

    final style = cd.style.toLowerCase();

    // Time text display widget
    final digitsWidget = FittedBox(
      fit: BoxFit.scaleDown,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4.0),
        child: Text(
          timeStr,
          textAlign: TextAlign.center,
          style: OutfitStyle.get(
            fontSize: digitsSize,
            fontWeight: FontWeight.w800,
            letterSpacing: isPreview ? 0.5 : 6.0,
            color: isOvertime
                ? const Color(0xFFFF5252)
                : (isFinished ? const Color(0xFF4ADE80) : Colors.white),
            shadows: [
              Shadow(
                color: isOvertime
                    ? const Color(0xFFFF5252).withAlpha(180)
                    : (isFinished
                          ? const Color(0xFF4ADE80).withAlpha(180)
                          : accentColor.withAlpha(160)),
                blurRadius: isPreview ? 8.0 : 36.0,
                offset: Offset.zero,
              ),
              Shadow(
                color: Colors.black.withAlpha(240),
                blurRadius: isPreview ? 4.0 : 18.0,
                offset: const Offset(0, 4),
              ),
            ],
          ),
        ),
      ),
    );

    // Overtime or Finished status tag
    Widget? statusBadge;
    if (isOvertime) {
      statusBadge = Container(
        margin: EdgeInsets.only(top: isPreview ? 2 : 12),
        padding: EdgeInsets.symmetric(
          horizontal: isPreview ? 6 : 16,
          vertical: isPreview ? 2 : 6,
        ),
        decoration: BoxDecoration(
          color: const Color(0xFFFF5252).withAlpha(40),
          borderRadius: BorderRadius.circular(isPreview ? 4 : 10),
          border: Border.all(
            color: const Color(0xFFFF5252).withAlpha(180),
            width: isPreview ? 0.8 : 1.5,
          ),
        ),
        child: Text(
          'OVERTIME',
          style: OutfitStyle.get(
            fontSize: (subtitleSize * 0.9).clamp(8.0, 20.0),
            fontWeight: FontWeight.w800,
            letterSpacing: isPreview ? 0.8 : 2.0,
            color: const Color(0xFFFF5252),
          ),
        ),
      );
    } else if (isFinished && !cd.isRunning) {
      statusBadge = Container(
        margin: EdgeInsets.only(top: isPreview ? 2 : 12),
        padding: EdgeInsets.symmetric(
          horizontal: isPreview ? 6 : 16,
          vertical: isPreview ? 2 : 6,
        ),
        decoration: BoxDecoration(
          color: const Color(0xFF4ADE80).withAlpha(40),
          borderRadius: BorderRadius.circular(isPreview ? 4 : 10),
          border: Border.all(
            color: const Color(0xFF4ADE80).withAlpha(180),
            width: isPreview ? 0.8 : 1.5,
          ),
        ),
        child: Text(
          cd.endMessage.toUpperCase(),
          style: OutfitStyle.get(
            fontSize: (subtitleSize * 0.9).clamp(8.0, 20.0),
            fontWeight: FontWeight.w800,
            letterSpacing: isPreview ? 0.8 : 2.0,
            color: const Color(0xFF4ADE80),
          ),
        ),
      );
    }

    // 1. Ring / Circular Style
    if (style == 'ring') {
      final ringSize = isPreview ? 124.0 : 520.0;
      final strokeWidth = isPreview ? 4.5 : 18.0;

      return Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (cd.title.isNotEmpty) ...[
            Text(
              cd.title.toUpperCase(),
              textAlign: TextAlign.center,
              maxLines: isPreview ? 1 : null,
              overflow: isPreview
                  ? TextOverflow.ellipsis
                  : TextOverflow.visible,
              style: OutfitStyle.get(
                fontSize: titleSize * 0.85,
                fontWeight: FontWeight.w800,
                letterSpacing: isPreview ? 1.0 : 4.0,
                color: headerColor,
                shadows: [
                  Shadow(
                    color: Colors.black.withAlpha(220),
                    blurRadius: isPreview ? 3 : 12,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
            ),
            SizedBox(height: isPreview ? 2 : 6),
          ],
          if (cd.subtitle.isNotEmpty) ...[
            Text(
              cd.subtitle,
              textAlign: TextAlign.center,
              style: OutfitStyle.get(
                fontSize: subtitleSize,
                fontWeight: FontWeight.w500,
                letterSpacing: isPreview ? 0.6 : 2.0,
                color: Colors.white70,
              ),
            ),
            SizedBox(height: isPreview ? 4 : 18),
          ],
          SizedBox(
            width: ringSize,
            height: ringSize,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: strokeWidth,
                    backgroundColor: Colors.white.withAlpha(30),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isOvertime
                          ? const Color(0xFFFF5252)
                          : (isFinished
                                ? const Color(0xFF4ADE80)
                                : accentColor),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.all(isPreview ? 12.0 : 36.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      digitsWidget,
                      if (statusBadge != null) ...[statusBadge],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    // 2. Sanctuary Royal Church Style
    if (style == 'sanctuary') {
      return Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (cd.title.isNotEmpty) ...[
            Text(
              cd.title.toUpperCase(),
              textAlign: TextAlign.center,
              maxLines: isPreview ? 1 : null,
              overflow: isPreview
                  ? TextOverflow.ellipsis
                  : TextOverflow.visible,
              style: MerriweatherStyle.get(
                fontSize: titleSize * 0.9,
                fontWeight: FontWeight.bold,
                letterSpacing: isPreview ? 1.0 : 4.0,
                color: headerColor,
                shadows: [
                  Shadow(
                    color: Colors.black.withAlpha(220),
                    blurRadius: isPreview ? 3 : 12,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
            ),
            SizedBox(height: isPreview ? 4 : 14),
            Container(
              width: isPreview ? 60 : 260,
              height: isPreview ? 1.2 : 2.5,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    headerColor.withAlpha(220),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            SizedBox(height: isPreview ? 4 : 14),
          ],
          digitsWidget,
          if (cd.subtitle.isNotEmpty) ...[
            SizedBox(height: isPreview ? 4 : 16),
            Text(
              cd.subtitle,
              textAlign: TextAlign.center,
              style: OutfitStyle.get(
                fontSize: subtitleSize * 1.1,
                fontWeight: FontWeight.w600,
                letterSpacing: isPreview ? 0.8 : 3.0,
                color: Colors.white.withAlpha(210),
              ),
            ),
          ],
          SizedBox(height: isPreview ? 6 : 24),
          // Elegant Sanctuary Linear Progress Bar
          Container(
            width: isPreview ? 140 : 540,
            height: isPreview ? 3 : 8,
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(25),
              borderRadius: BorderRadius.circular(isPreview ? 2 : 4),
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: progress,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [accentColor, headerColor]),
                  borderRadius: BorderRadius.circular(isPreview ? 2 : 4),
                  boxShadow: [
                    BoxShadow(
                      color: accentColor.withAlpha(160),
                      blurRadius: isPreview ? 4 : 12,
                    ),
                  ],
                ),
              ),
            ),
          ),
          ?statusBadge,
        ],
      );
    }

    // 3. Minimal Clean Style
    if (style == 'minimal') {
      return Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (cd.title.isNotEmpty) ...[
            Text(
              cd.title,
              textAlign: TextAlign.center,
              maxLines: isPreview ? 1 : null,
              overflow: isPreview
                  ? TextOverflow.ellipsis
                  : TextOverflow.visible,
              style: OutfitStyle.get(
                fontSize: titleSize * 0.75,
                fontWeight: FontWeight.w600,
                letterSpacing: isPreview ? 0.6 : 2.0,
                color: Colors.white70,
              ),
            ),
            SizedBox(height: isPreview ? 2 : 8),
          ],
          digitsWidget,
          if (cd.subtitle.isNotEmpty) ...[
            SizedBox(height: isPreview ? 2 : 8),
            Text(
              cd.subtitle,
              textAlign: TextAlign.center,
              style: OutfitStyle.get(
                fontSize: subtitleSize,
                color: Colors.white38,
                letterSpacing: isPreview ? 0.4 : 1.5,
              ),
            ),
          ],
          ?statusBadge,
        ],
      );
    }

    // 4. Default: Cinematic Glow Style
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (cd.title.isNotEmpty) ...[
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: isPreview ? 8 : 24,
              vertical: isPreview ? 2 : 8,
            ),
            decoration: BoxDecoration(
              color: Colors.black.withAlpha(100),
              borderRadius: BorderRadius.circular(isPreview ? 6 : 14),
              border: Border.all(
                color: headerColor.withAlpha(60),
                width: isPreview ? 0.8 : 1.2,
              ),
            ),
            child: Text(
              cd.title.toUpperCase(),
              textAlign: TextAlign.center,
              maxLines: isPreview ? 1 : null,
              overflow: isPreview
                  ? TextOverflow.ellipsis
                  : TextOverflow.visible,
              style: OutfitStyle.get(
                fontSize: titleSize * 0.8,
                fontWeight: FontWeight.w800,
                letterSpacing: isPreview ? 1.0 : 4.0,
                color: headerColor,
                shadows: [
                  Shadow(
                    color: headerColor.withAlpha(120),
                    blurRadius: isPreview ? 4 : 16,
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: isPreview ? 6 : 20),
        ],
        digitsWidget,
        if (cd.subtitle.isNotEmpty) ...[
          SizedBox(height: isPreview ? 4 : 14),
          Text(
            cd.subtitle,
            textAlign: TextAlign.center,
            style: OutfitStyle.get(
              fontSize: subtitleSize * 1.05,
              fontWeight: FontWeight.w600,
              letterSpacing: isPreview ? 0.6 : 2.5,
              color: Colors.white.withAlpha(220),
            ),
          ),
        ],
        SizedBox(height: isPreview ? 6 : 22),
        // Glow Progress Pill
        Container(
          width: isPreview ? 120 : 440,
          height: isPreview ? 3 : 6,
          decoration: BoxDecoration(
            color: Colors.white.withAlpha(25),
            borderRadius: BorderRadius.circular(isPreview ? 2 : 4),
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: progress,
            child: Container(
              decoration: BoxDecoration(
                color: isOvertime
                    ? const Color(0xFFFF5252)
                    : (isFinished ? const Color(0xFF4ADE80) : accentColor),
                borderRadius: BorderRadius.circular(isPreview ? 2 : 4),
                boxShadow: [
                  BoxShadow(
                    color:
                        (isOvertime
                                ? const Color(0xFFFF5252)
                                : (isFinished
                                      ? const Color(0xFF4ADE80)
                                      : accentColor))
                            .withAlpha(200),
                    blurRadius: isPreview ? 4 : 14,
                  ),
                ],
              ),
            ),
          ),
        ),
        ?statusBadge,
      ],
    );
  }
}
