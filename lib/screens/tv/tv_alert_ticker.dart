import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/models.dart';

class TvAlertTicker extends StatefulWidget {
  final AlertItem alert;
  final bool isPreview;
  final VoidCallback? onCompleted;

  const TvAlertTicker({
    super.key,
    required this.alert,
    this.isPreview = false,
    this.onCompleted,
  });

  @override
  State<TvAlertTicker> createState() => _TvAlertTickerState();
}

class _TvAlertTickerState extends State<TvAlertTicker>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  int _completedLoops = 0;
  double _measuredTextWidth = 0.0;
  double _lastContainerWidth = 0.0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
    _controller.addStatusListener(_handleAnimationStatus);
  }

  @override
  void didUpdateWidget(TvAlertTicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.alert.id != widget.alert.id ||
        oldWidget.alert.text != widget.alert.text ||
        oldWidget.alert.speed != widget.alert.speed ||
        oldWidget.alert.loopCount != widget.alert.loopCount) {
      _completedLoops = 0;
      _setupMarquee();
    }
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _completedLoops++;
      if (widget.alert.loopCount > 0 &&
          _completedLoops >= widget.alert.loopCount) {
        widget.onCompleted?.call();
      } else {
        _controller.forward(from: 0.0);
      }
    }
  }

  void _setupMarquee() {
    if (!mounted || _lastContainerWidth <= 0) return;

    final fontSize = widget.isPreview ? 10.0 : 20.0;
    final textStyle = GoogleFonts.outfit(
      fontSize: fontSize,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.4,
    );

    final textPainter = TextPainter(
      text: TextSpan(text: widget.alert.text, style: textStyle),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    _measuredTextWidth = textPainter.width;
    final totalDistance = _lastContainerWidth + _measuredTextWidth + 40;

    // Base speed in px/sec
    double baseSpeed = switch (widget.alert.speed) {
      'slow' => widget.isPreview ? 45.0 : 85.0,
      'fast' => widget.isPreview ? 110.0 : 210.0,
      _ => widget.isPreview ? 75.0 : 135.0,
    };

    final durationSeconds = (totalDistance / baseSpeed).clamp(2.0, 60.0);
    _controller.duration = Duration(
      milliseconds: (durationSeconds * 1000).round(),
    );

    _controller.forward(from: 0.0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  IconData _getIconData(String name) {
    switch (name.toLowerCase()) {
      case 'child_care':
      case 'nursery':
        return Icons.child_care;
      case 'directions_car':
      case 'car':
      case 'vehicle':
        return Icons.directions_car;
      case 'notifications_active':
      case 'urgent':
      case 'alarm':
        return Icons.notifications_active;
      case 'volunteer_activism':
      case 'giving':
      case 'tithe':
        return Icons.volunteer_activism;
      case 'favorite':
      case 'heart':
      case 'welcome':
        return Icons.favorite;
      case 'info':
      case 'info_outline':
        return Icons.info_outline;
      case 'church':
        return Icons.church;
      case 'campaign':
      default:
        return Icons.campaign;
    }
  }

  _AlertThemeColors _getThemeColors(String style) {
    switch (style.toLowerCase()) {
      case 'crimson':
      case 'urgent':
      case 'red':
        return const _AlertThemeColors(
          bgStart: Color(0xE62A0808),
          bgEnd: Color(0xF0180404),
          badgeBg: Color(0xFFE53935),
          badgeText: Colors.white,
          border: Color(0x99EF5350),
          textColor: Color(0xFFFFF0F0),
          glow: Color(0x66E53935),
        );
      case 'emerald':
      case 'green':
        return const _AlertThemeColors(
          bgStart: Color(0xE6052014),
          bgEnd: Color(0xF002120B),
          badgeBg: Color(0xFF10B981),
          badgeText: Color(0xFF021E12),
          border: Color(0x9934D399),
          textColor: Color(0xFFF0FDF4),
          glow: Color(0x6610B981),
        );
      case 'midnight':
      case 'blue':
        return const _AlertThemeColors(
          bgStart: Color(0xE60A1428),
          bgEnd: Color(0xF0050A14),
          badgeBg: Color(0xFF38BDF8),
          badgeText: Color(0xFF041829),
          border: Color(0x9938BDF8),
          textColor: Color(0xFFF0F9FF),
          glow: Color(0x6638BDF8),
        );
      case 'purple':
        return const _AlertThemeColors(
          bgStart: Color(0xE61E0B2B),
          bgEnd: Color(0xF0100518),
          badgeBg: Color(0xFFA855F7),
          badgeText: Colors.white,
          border: Color(0x99C084FC),
          textColor: Color(0xFFFAF5FF),
          glow: Color(0x66A855F7),
        );
      case 'amber':
      case 'gold':
      default:
        return const _AlertThemeColors(
          bgStart: Color(0xE6241704),
          bgEnd: Color(0xF0140D02),
          badgeBg: Color(0xFFF59E0B),
          badgeText: Color(0xFF1A1002),
          border: Color(0x99FBBF24),
          textColor: Color(0xFFFFFBEB),
          glow: Color(0x66F59E0B),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = _getThemeColors(widget.alert.style);
    final isPreview = widget.isPreview;
    final height = isPreview ? 27.0 : 54.0;
    final iconSize = isPreview ? 11.0 : 20.0;
    final badgeFontSize = isPreview ? 8.5 : 13.0;
    final textFontSize = isPreview ? 10.0 : 20.0;

    return AnimatedSlide(
      offset: Offset.zero,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      child: Container(
        height: height,
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [colors.bgStart, colors.bgEnd],
          ),
          border: Border(
            top: BorderSide(color: colors.border, width: isPreview ? 1.0 : 1.5),
          ),
        ),
        child: Row(
          children: [
            // ── Left Badge Pill ─────────────────────────────────────────
            Container(
              height: double.infinity,
              padding: EdgeInsets.symmetric(
                horizontal: isPreview ? 8 : 16,
                vertical: isPreview ? 2 : 6,
              ),
              decoration: BoxDecoration(
                color: colors.badgeBg,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _getIconData(widget.alert.iconName),
                    size: iconSize,
                    color: colors.badgeText,
                  ),
                  SizedBox(width: isPreview ? 4 : 8),
                  Text(
                    widget.alert.category.toUpperCase(),
                    style: GoogleFonts.outfit(
                      fontSize: badgeFontSize,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.0,
                      color: colors.badgeText,
                    ),
                  ),
                ],
              ),
            ),

            // ── Marquee Scrolling Area ───────────────────────────────────
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (_lastContainerWidth != constraints.maxWidth) {
                    _lastContainerWidth = constraints.maxWidth;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _setupMarquee();
                    });
                  }

                  return ClipRect(
                    child: AnimatedBuilder(
                      animation: _controller,
                      builder: (context, child) {
                        final totalDistance =
                            _lastContainerWidth + _measuredTextWidth + 40;
                        final currentX =
                            _lastContainerWidth -
                            (_controller.value * totalDistance);

                        return Transform.translate(
                          offset: Offset(currentX, 0),
                          child: child,
                        );
                      },
                      child: OverflowBox(
                        alignment: Alignment.centerLeft,
                        minWidth: 0.0,
                        maxWidth: double.infinity,
                        minHeight: 0.0,
                        maxHeight: double.infinity,
                        child: Text(
                          widget.alert.text,
                          maxLines: 1,
                          softWrap: false,
                          style: GoogleFonts.outfit(
                            fontSize: textFontSize,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.4,
                            color: colors.textColor,
                            shadows: [
                              Shadow(
                                color: Colors.black.withAlpha(200),
                                blurRadius: isPreview ? 2 : 4,
                                offset: const Offset(0, 1),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlertThemeColors {
  final Color bgStart;
  final Color bgEnd;
  final Color badgeBg;
  final Color badgeText;
  final Color border;
  final Color textColor;
  final Color glow;

  const _AlertThemeColors({
    required this.bgStart,
    required this.bgEnd,
    required this.badgeBg,
    required this.badgeText,
    required this.border,
    required this.textColor,
    required this.glow,
  });
}
