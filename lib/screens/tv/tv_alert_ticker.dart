import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../widgets/glass_widgets.dart';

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

  /// Height of the band this ticker owns, in projector or preview pixels.
  ///
  /// Other lower-third overlays (the corner countdown) have to stay clear of
  /// it, so the number is published here rather than re-typed at each of those
  /// call sites — two of which had already drifted into bare 34/64 px literals.
  ///
  /// On the projector the band scales with the stage: a fixed 64 px strip was
  /// unreadable from the back row on a 1080p or 4K screen. [stageHeight] is the
  /// projector's logical height; the preview keeps its compact fixed metrics.
  static double heightOf({required bool isPreview, double stageHeight = 0}) {
    if (isPreview) return 34.0;
    final basis = stageHeight > 0 ? stageHeight : 720.0;
    return (basis * 0.14).clamp(72.0, 240.0);
  }

  @override
  State<TvAlertTicker> createState() => _TvAlertTickerState();
}

class _TvAlertTickerState extends State<TvAlertTicker>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  int _completedLoops = 0;
  double _measuredTextWidth = 0.0;
  double _lastContainerWidth = 0.0;

  /// Every TextPainter created by [_setupMarquee]; disposed all at once in
  /// [dispose] since marquee re-setup creates a fresh measurement each time.
  final List<TextPainter> _measurementPainters = [];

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

  double _bandHeightFor(BuildContext context) => TvAlertTicker.heightOf(
    isPreview: widget.isPreview,
    stageHeight: MediaQuery.sizeOf(context).height,
  );

  double _textSizeFor(BuildContext context) =>
      widget.isPreview ? 13.0 : _bandHeightFor(context) * 0.44;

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

    final fontSize = _textSizeFor(context);
    final textStyle = OutfitStyle.get(
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.5,
    );

    // Only the latest measurement is ever read — release the previous
    // painters here so re-measures (width changes, #45's per-text updates)
    // don't accumulate a native laid-out paragraph each until dispose.
    for (final painter in _measurementPainters) {
      painter.dispose();
    }
    _measurementPainters.clear();

    final textPainter = TextPainter(
      text: TextSpan(text: widget.alert.text, style: textStyle),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    _measurementPainters.add(textPainter);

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
    // _setupMarquee re-runs on width changes and alert updates, so every
    // measurement TextPainter it created must be released here.
    for (final painter in _measurementPainters) {
      painter.dispose();
    }
    _measurementPainters.clear();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AlertThemeColors.forStyle(widget.alert.style);
    final isPreview = widget.isPreview;
    final height = _bandHeightFor(context);
    final iconSize = isPreview ? 14.0 : height * 0.36;
    final badgeFontSize = isPreview ? 10.5 : height * 0.20;
    final textFontSize = _textSizeFor(context);
    final badgePadH = isPreview ? 10.0 : height * 0.28;
    final badgePadV = isPreview ? 4.0 : height * 0.08;
    final badgeGap = isPreview ? 6.0 : height * 0.07;
    final borderWidth = isPreview ? 1.2 : (height * 0.018).clamp(2.0, 4.0);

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
            top: BorderSide(color: colors.border, width: borderWidth),
          ),
        ),
        child: Row(
          children: [
            // ── Left Badge Pill ─────────────────────────────────────────
            Container(
              height: double.infinity,
              padding: EdgeInsets.symmetric(
                horizontal: badgePadH,
                vertical: badgePadV,
              ),
              decoration: BoxDecoration(color: colors.badgeBg),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    AlertItem.iconForName(widget.alert.iconName),
                    size: iconSize,
                    color: colors.badgeText,
                  ),
                  SizedBox(width: badgeGap),
                  Text(
                    widget.alert.category.toUpperCase(),
                    style: OutfitStyle.get(
                      fontSize: badgeFontSize,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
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

                  // RepaintBoundary contains the 60 fps marquee repaint to
                  // this band's layer — without it every frame repaints the
                  // entire (4K) screen: background, content, watermark.
                  return RepaintBoundary(
                    child: ClipRect(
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
                            style: OutfitStyle.get(
                              fontSize: textFontSize,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                              color: colors.textColor,
                              shadows: [
                                Shadow(
                                  color: Colors.black.withAlpha(220),
                                  blurRadius: isPreview ? 3 : height * 0.05,
                                  offset: Offset(
                                    0,
                                    isPreview ? 1.5 : height * 0.012,
                                  ),
                                ),
                              ],
                            ),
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
