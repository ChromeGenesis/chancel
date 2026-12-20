import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Selectable motion styles for the church splash screen.
///
/// Every style is TRANSFORM-ONLY — translation, scale, rotation, opacity of
/// the existing pixels. No glow, no color animation, no background change:
/// the splash looks exactly like the static version, it just moves.
///
/// Amplitudes below are at intensity 1.0 ("Med"); the deck's Amount scale
/// multiplies them up to 2.2x ("Max"), so every style stays clearly visible
/// on the projector at its default setting.
enum SplashMotionStyle {
  /// Emblem (cross/badge) scales ±7% on a slow sine.
  emblemPulse('emblem_pulse', 'Emblem Pulse', 'Emblem swells and rests'),

  /// Emblem double-thump like a heartbeat: two firm swells, then a rest.
  heartbeat('heartbeat', 'Heartbeat', 'Emblem beats like a heartbeat'),

  /// Whole splash floats up and down ±12px on a slow sine.
  float('float', 'Gentle Float', 'Whole splash drifts up and down'),

  /// Whole splash swells ±3.5% — slow, clearly visible breathing.
  breathe('breathe', 'Breathe', 'Whole splash slowly swells and rests'),

  /// Whole splash rocks ±1° around center like a slow pendulum sway.
  sway('sway', 'Soft Sway', 'Gentle rocking sway'),

  /// Whole splash traces a small horizontal figure-eight (Lissajous).
  drift('drift', 'Slow Drift', 'Wanders a small lazy loop'),

  /// Whole splash wanders the screen at constant speed, snapping direction
  /// like a TV standby logo bouncing off the edges.
  bounce('bounce', 'Screen Bounce', 'Bounces off the screen edges');

  final String id;
  final String label;
  final String description;
  const SplashMotionStyle(this.id, this.label, this.description);

  static SplashMotionStyle fromId(String? id) {
    for (final s in SplashMotionStyle.values) {
      if (s.id == id) return s;
    }
    return SplashMotionStyle.emblemPulse;
  }
}

/// Continuous, motion-only animation wrapper for the church splash.
///
/// Applies the selected [style] at [intensity] (0 = static, 1 = full)
/// to the whole splash; emblem-targeted styles scale from the center.
class SplashAmbientAnimation extends StatefulWidget {
  final Widget child;
  final SplashMotionStyle style;

  /// Amplitude multiplier: 0 disables motion, 1 is the reference amplitude,
  /// and the deck's Amount scale runs past it (up to 2.2 at "Max").
  final double intensity;

  /// The surface the splash is projected onto, in the same coordinate space
  /// as [child] is laid out in.
  ///
  /// [SplashMotionStyle.bounce] needs it because the projector hands this
  /// widget UNBOUNDED constraints: the splash is laid out inside a FittedBox
  /// so one widget can serve a 1080p wall, the monitor's 720/405 preview stage
  /// and a 24px cue thumbnail. "Bounces off the edge" has no meaning without
  /// an edge, and the old fallback (±10px) is what made the bounce look like a
  /// twitch inside an invisible box far smaller than the screen. Callers that
  /// know their stage pass it here; without it the wrapper uses bounded
  /// constraints, then the window.
  final Size? stageSize;

  const SplashAmbientAnimation({
    super.key,
    required this.child,
    this.style = SplashMotionStyle.emblemPulse,
    this.intensity = 1.0,
    this.stageSize,
  });

  @override
  State<SplashAmbientAnimation> createState() => _SplashAmbientAnimationState();
}

class _SplashAmbientAnimationState extends State<SplashAmbientAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  /// Measures the splash content itself, so [SplashMotionStyle.bounce] can
  /// travel the free margin around it exactly — to the screen edge and no
  /// further. Read from a post-frame callback: the first frame has no size to
  /// report, and until then the bounce simply does not move.
  final GlobalKey _contentKey = GlobalKey();
  Size? _contentSize;
  bool _measureScheduled = false;

  bool get _needsMotion =>
      widget.intensity > 0 &&
      widget.style != SplashMotionStyle.emblemPulse &&
      widget.style != SplashMotionStyle.heartbeat;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );
    _syncController();
  }

  @override
  void didUpdateWidget(covariant SplashAmbientAnimation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.style != widget.style ||
        oldWidget.intensity != widget.intensity) {
      _syncController();
    }
  }

  /// A static splash must not keep a 60 Hz ticker alive. The old unconditional
  /// `repeat()` did exactly that whenever the preview passed `animate: true`
  /// with the saved intensity at 0 (the default), burning CPU for no motion.
  void _syncController() {
    if (_needsMotion) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      if (_controller.isAnimating) _controller.stop();
      if (_controller.value != 0) _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _scheduleMeasure() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (!mounted) return;
      final box = _contentKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize || box.size == _contentSize) return;
      setState(() => _contentSize = box.size);
    });
  }

  /// The surface the motion is measured against: an explicit stage if the
  /// caller passed one, else the incoming constraints when they bound the
  /// splash, else the window.
  Size? _stageOf(BuildContext context, BoxConstraints constraints) {
    final stage = widget.stageSize;
    if (stage != null) return stage;
    if (constraints.hasBoundedWidth && constraints.hasBoundedHeight) {
      return Size(constraints.maxWidth, constraints.maxHeight);
    }
    return MediaQuery.maybeSizeOf(context);
  }

  @override
  Widget build(BuildContext context) {
    if (!_needsMotion) {
      // Emblem-targeted styles and intensity 0 don't move the whole
      // splash; the child renders untouched.
      return widget.child;
    }

    final k = widget.intensity;

    // The child is static; only the transform changes each frame. A repaint
    // boundary lets the compositor move a cached layer instead of re-rasterizing
    // the full splash (text + logo) 60 times a second on the software renderer.
    final child = RepaintBoundary(child: widget.child);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        // Phase 0..1 across the 6s loop.
        final t = _controller.value;
        final rad = t * 2 * math.pi;

        switch (widget.style) {
          case SplashMotionStyle.float:
            final dy = math.sin(rad) * 12.0 * k;
            return Transform.translate(offset: Offset(0, dy), child: child);

          case SplashMotionStyle.breathe:
            // The old 0.008 amplitude was sub-pixel in thumbnails, which is
            // why the default clean-template splash looked static (the
            // emblem-pulse style falls back to breathe on text-only
            // templates). ±3.5% at 1.0 reads clearly without distortion.
            final scale = 1.0 + math.sin(rad) * 0.035 * k;
            return Transform.scale(scale: scale, child: child);

          case SplashMotionStyle.sway:
            final angle = math.sin(rad) * 0.0175 * k; // ~±1° max
            return Transform.rotate(angle: angle, child: child);

          case SplashMotionStyle.drift:
            final dx = math.sin(rad) * 12.0 * k;
            final dy = math.sin(rad * 2) * 6.0 * k;
            return Transform.translate(offset: Offset(dx, dy), child: child);

          case SplashMotionStyle.bounce:
            return _bounce(
              elapsedSec: t * 6.0,
              k: k,
              child: KeyedSubtree(key: _contentKey, child: child),
            );

          case SplashMotionStyle.emblemPulse:
          case SplashMotionStyle.heartbeat:
            return child;
        }
      },
    );
  }

  /// TV-standby bounce: constant-speed wander with abrupt direction flips.
  ///
  /// Each axis follows a triangle wave (not a sine) so the splash cruises at
  /// steady speed and snaps around like a DVD logo instead of easing. The two
  /// axes run on different periods (7s / 11s), so edge and corner hits land
  /// somewhere new instead of tracing one loop.
  ///
  /// Travel is the *free margin* around the splash, measured from the content
  /// itself: the splash reaches the edge of [SplashAmbientAnimation.stageSize]
  /// and stops there. Content already wider than its stage (the caller's
  /// FittedBox is scaling it down) keeps a small, safe wobble inside the
  /// projection instead of stopping dead, and until the first measurement
  /// lands the splash simply does not move. The amount setting cannot add
  /// travel past Med — Med already reaches the edge — so it is clamped rather
  /// than allowed to fly the splash off the projection.
  Widget _bounce({
    required double elapsedSec,
    required double k,
    required Widget child,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _scheduleMeasure();

        final stage = _stageOf(context, constraints);
        final content = _contentSize;
        final double travelX;
        final double travelY;
        if (stage == null || content == null) {
          // No stage to bounce inside, or the first frame before the content
          // has been measured: hold still rather than guess an amplitude.
          travelX = 0;
          travelY = 0;
        } else {
          final clampedW = math.min(content.width, stage.width * 0.94);
          final clampedH = math.min(content.height, stage.height * 0.94);
          travelX = math.max(0.0, (stage.width - clampedW) / 2);
          travelY = math.max(0.0, (stage.height - clampedH) / 2);
        }

        final km = math.min(k, 1.0);
        final dx = _triangle(elapsedSec / 7.0) * travelX * km;
        final dy = _triangle(elapsedSec / 11.0 + 0.37) * travelY * km;
        return Transform.translate(offset: Offset(dx, dy), child: child);
      },
    );
  }
}

/// Triangle wave with period 1 [cycle]: ramps 0 → 1 → 0 → −1 → 0 at
/// constant slope, so motion runs at steady speed with sharp turns.
double _triangle(double cycles) {
  final t = (cycles % 1.0) * 4.0;
  if (t < 1) return t;
  if (t < 3) return 2 - t;
  return t - 4;
}

/// Emblem-targeted pulse: wraps ONLY the cross/badge element.
///
/// [style] selects the motion curve; [intensity] scales the amplitude
/// (0 = static, up to 2.2 at "Max"). Transform-only — the emblem is
/// never recolored.
class SplashEmblemMotion extends StatefulWidget {
  final Widget child;
  final SplashMotionStyle style;
  final double intensity;

  const SplashEmblemMotion({
    super.key,
    required this.child,
    required this.style,
    this.intensity = 1.0,
  });

  @override
  State<SplashEmblemMotion> createState() => _SplashEmblemMotionState();
}

class _SplashEmblemMotionState extends State<SplashEmblemMotion>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  bool get _needsMotion {
    final style = widget.style;
    return widget.intensity > 0 &&
        (style == SplashMotionStyle.emblemPulse ||
            style == SplashMotionStyle.heartbeat);
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );
    _syncController();
  }

  @override
  void didUpdateWidget(covariant SplashEmblemMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.style != widget.style ||
        oldWidget.intensity != widget.intensity) {
      _syncController();
    }
  }

  void _syncController() {
    if (_needsMotion) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      if (_controller.isAnimating) _controller.stop();
      if (_controller.value != 0) _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_needsMotion) return widget.child;
    final style = widget.style;
    final k = widget.intensity;

    // Whole-splash styles don't animate the emblem separately — the
    // wrapper above already moves everything together.
    if (style == SplashMotionStyle.float ||
        style == SplashMotionStyle.breathe ||
        style == SplashMotionStyle.sway ||
        style == SplashMotionStyle.drift ||
        style == SplashMotionStyle.bounce) {
      return widget.child;
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        final rad = t * 2 * math.pi;
        final double scale;

        switch (style) {
          case SplashMotionStyle.emblemPulse:
            // Smooth sine swell: ±7% at 1.0, ±15% at Max.
            scale = 1.0 + math.sin(rad) * 0.07 * k;

          case SplashMotionStyle.heartbeat:
            // lub-dub: two eased swells in the first 40% of the loop,
            // then complete rest — reads as a heartbeat at ~10s period.
            // Loop is 6s, so stretch t to a 12s effective period.
            final ht = (t * 0.5) % 1.0;
            double beat;
            if (ht < 0.12) {
              beat = Curves.easeOut.transform(ht / 0.12); // lub
            } else if (ht < 0.22) {
              beat = Curves.easeInOut.transform((ht - 0.12) / 0.10) * 0.6;
            } else if (ht < 0.34) {
              beat = Curves.easeOut.transform((ht - 0.22) / 0.12); // dub
            } else if (ht < 0.44) {
              beat = Curves.easeInOut.transform((ht - 0.34) / 0.10) * 0.6;
            } else {
              beat = 0.0; // rest
            }
            scale = 1.0 + beat * 0.09 * k;

          default:
            scale = 1.0;
        }

        return Transform.scale(scale: scale, child: widget.child);
      },
    );
  }
}
