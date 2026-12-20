import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/display_theme_renderer.dart';
import '../../services/splash_motion_preferences.dart';
import '../../services/display_sync.dart';
import '../../services/splash_templates.dart';
import '../../services/theme_service.dart';
import '../shared/text_style_cache.dart';
import 'giving_template.dart';
import 'splash_ambient_animation.dart';

/// Stage-side gold. The splash always sits on a dark projector theme, so its
/// ornament must not follow the operator UI's light-theme accent (which is a
/// darker amber tuned for white surfaces).
const Color _stageGold = Color(0xFFF59E0B);
const Color _stageGoldLight = Color(0xFFFBBF24);

/// Single render path for the church splash screen, shared by the TV projector,
/// the live-monitor preview, the Settings preview and the Media template cards.
///
/// Everything scales from [nameFontSize] so the same widget works fullscreen
/// (68px+ on the projector) and as a 14px thumbnail in the media grid.
class ChurchSplashView extends StatelessWidget {
  final ChurchSplashInfo logo;
  final String fontFamily;
  final double nameFontSize;
  final double taglineFontSize;
  final double emblemSize;
  final bool fullscreenPhoto;
  final double zoom;

  /// Continuous soothing motion (style + intensity chosen in Settings →
  /// Church Splash Screen). Off by default so thumbnails, cue tiles and
  /// editor previews stay static; enable on the projector and monitor.
  final bool animate;

  /// The surface this splash is projected onto, in the splash's own coordinate
  /// space — the projector window, or the monitor's 720x405 / 1920x1080 stage.
  ///
  /// Only the whole-splash travel styles need it (the projector lays this
  /// widget out inside a FittedBox, i.e. with unbounded constraints, so the
  /// splash cannot see its own screen). Null falls back to the constraints.
  final Size? stageSize;

  const ChurchSplashView({
    super.key,
    required this.logo,
    this.fontFamily = 'segoe',
    this.nameFontSize = 40,
    this.taglineFontSize = 16,
    this.emblemSize = 100,
    this.fullscreenPhoto = false,
    this.zoom = 1.0,
    this.animate = false,
    this.stageSize,
  });

  /// Templates that contain an emblem element (cross / badge).
  /// For others, emblem-targeted styles fall back to a gentle breathe on
  /// the whole splash so text-only templates still animate.
  static const _emblemTemplates = {
    'cross_clean',
    'crest_diamond',
    'emblem',
    'badge',
  };

  /// The motion style configured on the splash info. Emblem-targeted
  /// styles fall back to Breathe when the active template has no emblem.
  SplashMotionStyle get _motionStyle {
    final s = SplashMotionStyle.fromId(logo.animation);
    final emblemTargeted =
        s == SplashMotionStyle.emblemPulse || s == SplashMotionStyle.heartbeat;
    if (emblemTargeted && !_emblemTemplates.contains(logo.template)) {
      return SplashMotionStyle.breathe;
    }
    return s;
  }

  /// Amplitude multiplier straight from the splash info (0 = static, up to
  /// 2.2 at the deck's "Max" step). Negative or NaN values fall back to 1.
  double get _motionIntensity {
    final v = logo.animationIntensity;
    if (v.isNaN || v < 0) return 1.0;
    return v.clamp(kSplashMinIntensity, kSplashMaxIntensity);
  }

  @override
  Widget build(BuildContext context) {
    Widget view = _buildTemplate(context);

    final intensity = _motionIntensity;
    if (animate && intensity > 0) {
      final style = _motionStyle;
      final emblemTargeted =
          style == SplashMotionStyle.emblemPulse ||
          style == SplashMotionStyle.heartbeat;
      if (!emblemTargeted) {
        view = SplashAmbientAnimation(
          style: style,
          intensity: intensity,
          stageSize: stageSize,
          child: view,
        );
      }
    }
    return view;
  }

  /// Wraps an emblem/cross element in the transform-only emblem
  /// motion when the configured style targets the emblem; returns it
  /// untouched otherwise.
  Widget _emblemMotion(Widget child) {
    if (!animate || _motionIntensity <= 0) return child;
    final style = _motionStyle;
    if (style != SplashMotionStyle.emblemPulse &&
        style != SplashMotionStyle.heartbeat) {
      return child;
    }
    return SplashEmblemMotion(
      style: style,
      intensity: _motionIntensity,
      child: child,
    );
  }

  /// A church-supplied logo replaces the layout's cross emblem.
  ///
  /// The image is contained inside the emblem slot so square and wide logos
  /// both fit, and a missing/unreadable file falls back to the cross instead
  /// of leaving the projector blank.
  Widget _logoEmblem({required double size, required Widget fallback}) {
    if (!logo.hasPhoto) return fallback;
    final radius = size * 0.18;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.09),
      decoration: BoxDecoration(
        // A light plaque keeps dark, transparent or navy-backed logos legible
        // on the projector's dark stage. Without it the navy tile vanished
        // and only the small gold glyph inside the icon remained visible.
        color: const Color(0xFFF8F5EE),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: const Color(0xFFF59E0B).withAlpha(150),
          width: (size * 0.03).clamp(1.0, 2.5),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(70),
            blurRadius: size * 0.22,
            offset: Offset(0, size * 0.06),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius * 0.6),
        child: Image.file(
          File(logo.imagePath),
          fit: BoxFit.contain,
          // Decode at twice the slot (down to a sane floor): the same file is
          // drawn at 28 px in a cue tile, 48 px in a template card and up to
          // ~150 px on the projector. Without cacheWidth a phone photo logo
          // decoded at full resolution per surface, filling the image cache and
          // evicting every other thumbnail.
          cacheWidth: (size * 2).round().clamp(64, 1024),
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => fallback,
        ),
      ),
    );
  }

  Widget _buildTemplate(BuildContext context) {
    final template = splashTemplateById(logo.template);

    switch (template.id) {
      case 'horizon':
        return _facade(context);
      case 'twin_spires':
        return _twinSpires(context);
      case 'rose_window':
        return _roseWindow(context);
      case 'arcade':
        return _arcade(context);
      case 'cross_clean':
        return _crossClean(context);
      case 'crest_diamond':
        return _seal(context);
      case 'frame_box':
        return _frameBox(context);
      case 'radiant':
        return _radiant(context);
      case 'bold':
        return _broadcast(context);
      case 'modern_split':
        return _modernSplit(context);
      case 'emblem':
        return _emblem(context);
      case 'badge':
        return _badge(context);
      case 'welcome':
        return _welcome(context);
      case 'giving':
        return GivingTemplate(
          nameFontSize: nameFontSize,
          taglineFontSize: taglineFontSize,
          giving: DisplaySyncService.instance.state.giving,
        );
      default:
        return _facade(context);
    }
  }

  // ── Template layouts ─────────────────────────────────────────────────────

  /// Natural wrap width for splash text, in the stage's own logical pixels.
  ///
  /// A long tagline laid out on one line used to be wider than the screen, so
  /// the fit box scaled the whole lockup DOWN until the name was tiny. Wrapping
  /// the text against the stage lets the name scale UP to the height instead.
  /// 52% leaves room for the editorial rules and emblem beside the words.
  ///
  /// Previews (deck cards, editor tiles) have no stage to measure, so they fall
  /// back to the projector's own ratio of stage width to name size. Without it
  /// a long tagline stretched those lockups until the name shrank below the
  /// surrounding card chrome.
  double get _textWrapWidth {
    final stage = stageSize;
    if (stage == null || stage.width <= 0) {
      return math.max(nameFontSize * 11.5, 120.0);
    }
    return stage.width * 0.52;
  }

  Widget _wrapText(Widget child) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: _textWrapWidth),
      child: child,
    );
  }

  /// The church itself is the picture: a front elevation drawn in fine gold
  /// lines (gable, rose window, arched door, aisles and a cross at the apex),
  /// with the name and tagline set beneath it. No photograph and no generic
  /// icon — the line drawing is the layout's identity and scales with the
  /// stage.
  Widget _facade(BuildContext context) {
    final drawingW = nameFontSize * 3.8;
    final drawingH = drawingW * 0.6;
    return _elevationLayout(
      context,
      drawing: SizedBox(
        width: drawingW,
        height: drawingH,
        child: CustomPaint(
          painter: _ChurchFacadePainter(
            color: _stageGold,
            strokeWidth: (drawingW * 0.006).clamp(1.0, 2.4),
          ),
        ),
      ),
    );
  }

  /// A shared wordmark stack for the line-drawn architectural splash family:
  /// the elevation is the picture, then the church name and tagline beneath.
  Widget _elevationLayout(
    BuildContext context, {
    required Widget drawing,
    double nameGap = 0.24,
    double taglineGap = 0.14,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        drawing,
        SizedBox(height: nameFontSize * nameGap),
        _name(context),
        SizedBox(height: nameFontSize * taglineGap),
        _tagline(context),
      ],
    );
  }

  /// Twin-spire elevation: two belfry towers with crocketed crosses frame a
  /// gabled nave, its rose window and arched door drawn in the same fine gold
  /// line work as Facade.
  Widget _twinSpires(BuildContext context) {
    final drawingW = nameFontSize * 4.1;
    final drawingH = drawingW * 0.62;
    return _elevationLayout(
      context,
      drawing: SizedBox(
        width: drawingW,
        height: drawingH,
        child: CustomPaint(
          painter: _TwinSpiresPainter(
            color: _stageGold,
            strokeWidth: (drawingW * 0.006).clamp(1.0, 2.4),
          ),
        ),
      ),
    );
  }

  /// Gothic pointed-arch elevation: concentric archivolts, a radiating rose
  /// with petal tracery, a lancet pair and pointed door in gold line work.
  Widget _roseWindow(BuildContext context) {
    final drawingW = nameFontSize * 3.5;
    final drawingH = drawingW * 0.72;
    return _elevationLayout(
      context,
      drawing: SizedBox(
        width: drawingW,
        height: drawingH,
        child: CustomPaint(
          painter: _RoseWindowPainter(
            color: _stageGold,
            strokeWidth: (drawingW * 0.006).clamp(1.0, 2.4),
          ),
        ),
      ),
      nameGap: 0.22,
    );
  }

  /// Cloister arcade: five pointed arches between slender columns under a
  /// gabled roofline and a gold cross.
  Widget _arcade(BuildContext context) {
    final drawingW = nameFontSize * 4.1;
    final drawingH = drawingW * 0.5;
    return _elevationLayout(
      context,
      drawing: SizedBox(
        width: drawingW,
        height: drawingH,
        child: CustomPaint(
          painter: _ArcadePainter(
            color: _stageGold,
            strokeWidth: (drawingW * 0.006).clamp(1.0, 2.4),
          ),
        ),
      ),
      nameGap: 0.26,
    );
  }

  Widget _crossClean(BuildContext context) {
    // The cross is the template's identity, not a speck above the name.
    // Size it against the emblem and let the stage fit scale it up with the
    // title, so it still reads in the template thumbnails and from the back.
    final crossH = (emblemSize * 0.72).clamp(26.0, 110.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _emblemMotion(
          _logoEmblem(
            size: crossH,
            fallback: _CrossGlyph(height: crossH, glow: true),
          ),
        ),
        SizedBox(height: nameFontSize * 0.22),
        _name(context),
        Container(
          width: nameFontSize * 2.8,
          height: 2,
          margin: EdgeInsets.symmetric(vertical: nameFontSize * 0.18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [
                Colors.transparent,
                Color(0xFFF59E0B),
                Colors.transparent,
              ],
            ),
            borderRadius: BorderRadius.circular(1),
          ),
        ),
        _tagline(context),
      ],
    );
  }

  /// A church seal, not a crest: two fine concentric rings with radial ticks,
  /// the cross (or the operator's logo) at the centre, and the wordmark set
  /// beside it in a horizontal lockup. The ring reads as an engraved stamp
  /// from the back of the room and gives the name a different axis from the
  /// centred layouts.
  Widget _seal(BuildContext context) {
    final dSize = (emblemSize * 1.16).clamp(44.0, 150.0);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _emblemMotion(
          SizedBox(
            width: dSize,
            height: dSize,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _SealPainter(
                      color: _stageGold,
                      strokeWidth: (dSize * 0.012).clamp(1.0, 2.4),
                    ),
                  ),
                ),
                _logoEmblem(
                  size: dSize * 0.42,
                  fallback: _CrossGlyph(height: dSize * 0.5, glow: true),
                ),
              ],
            ),
          ),
        ),
        SizedBox(width: nameFontSize * 0.5),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _wrapText(
              Text(
                logo.name,
                textAlign: TextAlign.left,
                style: DisplayThemeRenderer.getTextStyle(
                  fontSize: nameFontSize,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  fontFamily: fontFamily,
                  lineHeight: 1.1,
                ),
              ),
            ),
            SizedBox(height: nameFontSize * 0.16),
            Container(
              width: nameFontSize * 1.35,
              height: (nameFontSize * 0.035).clamp(1.5, 3.0),
              color: _stageGold,
            ),
            SizedBox(height: nameFontSize * 0.16),
            _wrapText(
              Text(
                logo.tagline.toUpperCase(),
                textAlign: TextAlign.left,
                style: OutfitStyle.get(
                  fontSize: taglineFontSize,
                  letterSpacing: taglineFontSize * 0.24,
                  fontWeight: FontWeight.w600,
                  color: _stageGoldLight,
                  shadows: const [
                    Shadow(
                      offset: Offset(0, 2),
                      blurRadius: 8,
                      color: Colors.black87,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _frameBox(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: nameFontSize * 0.65,
        vertical: nameFontSize * 0.35,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(60),
        borderRadius: BorderRadius.circular(nameFontSize * 0.22),
        border: Border.all(
          color: const Color(0xFFF59E0B).withAlpha(120),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.amber.withAlpha(40),
            blurRadius: 24,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _name(context),
          Container(
            width: nameFontSize * 2.4,
            height: 1.5,
            margin: EdgeInsets.symmetric(vertical: nameFontSize * 0.18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Colors.transparent,
                  Color(0xFFF59E0B),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          _tagline(context),
        ],
      ),
    );
  }

  Widget _radiant(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: nameFontSize * 6.5,
          height: nameFontSize * 3.2,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                const Color(0xFFF59E0B).withAlpha(45),
                Colors.transparent,
              ],
            ),
          ),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: nameFontSize * 3.4,
              height: 1.5,
              margin: EdgeInsets.only(bottom: nameFontSize * 0.16),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    Color(0xFFFBBF24),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            _name(context),
            Container(
              width: nameFontSize * 3.4,
              height: 1.5,
              margin: EdgeInsets.only(
                top: nameFontSize * 0.16,
                bottom: nameFontSize * 0.16,
              ),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    Color(0xFFFBBF24),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            _tagline(context),
          ],
        ),
      ],
    );
  }

  /// Broadcast ident: a small cross and rule set the eyebrow, the church name
  /// is the largest type in the suite, and the tagline reverses out of a solid
  /// gold band underneath. Gold becomes the background here instead of the
  /// ink, which is what separates this lockup from the other five.
  Widget _broadcast(BuildContext context) {
    final crossH = (nameFontSize * 0.4).clamp(14.0, 38.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _CrossGlyph(height: crossH, color: _stageGold),
            SizedBox(width: nameFontSize * 0.18),
            Container(
              width: nameFontSize * 1.8,
              height: (nameFontSize * 0.035).clamp(1.5, 3.0),
              color: _stageGold.withAlpha(170),
            ),
          ],
        ),
        SizedBox(height: nameFontSize * 0.26),
        _wrapText(
          Text(
            logo.name.toUpperCase(),
            textAlign: TextAlign.left,
            style: DisplayThemeRenderer.getTextStyle(
              fontSize: nameFontSize * 1.14,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              fontFamily: fontFamily,
              lineHeight: 0.98,
            ).copyWith(letterSpacing: nameFontSize * 0.02),
          ),
        ),
        SizedBox(height: nameFontSize * 0.26),
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: nameFontSize * 0.26,
            vertical: nameFontSize * 0.13,
          ),
          decoration: BoxDecoration(
            color: _stageGold,
            borderRadius: BorderRadius.circular(
              (nameFontSize * 0.06).clamp(2.0, 6.0),
            ),
          ),
          child: _wrapText(
            Text(
              logo.tagline.toUpperCase(),
              textAlign: TextAlign.left,
              style: OutfitStyle.get(
                fontSize: taglineFontSize,
                letterSpacing: taglineFontSize * 0.2,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF151006),
                height: 1.2,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _modernSplit(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: (nameFontSize * 0.12).clamp(3.0, 8.0),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFBBF24), Color(0xFFD97706)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.circular(3),
              boxShadow: [
                BoxShadow(color: Colors.amber.withAlpha(100), blurRadius: 12),
              ],
            ),
          ),
          SizedBox(width: nameFontSize * 0.4),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _wrapText(
                Text(
                  logo.name,
                  style: DisplayThemeRenderer.getTextStyle(
                    fontSize: nameFontSize,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    fontFamily: fontFamily,
                    lineHeight: 1.15,
                  ),
                ),
              ),
              SizedBox(height: nameFontSize * 0.15),
              _wrapText(
                Text(
                  logo.tagline.toUpperCase(),
                  style: OutfitStyle.get(
                    fontSize: taglineFontSize * 0.9,
                    letterSpacing: taglineFontSize * 0.22,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFFF59E0B),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _emblem(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _emblemMotion(
          Container(
            width: emblemSize,
            height: emblemSize,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFD97706), Color(0xFFF59E0B)],
                begin: Alignment.bottomLeft,
                end: Alignment.topRight,
              ),
              borderRadius: BorderRadius.circular(emblemSize * 0.28),
              boxShadow: [
                BoxShadow(
                  color: Colors.amber.withAlpha(89),
                  blurRadius: 32,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Center(
              child: _logoEmblem(
                size: emblemSize * 0.64,
                fallback: _CrossGlyph(
                  height: emblemSize * 0.46,
                  color: const Color(0xFF0A0A0A),
                ),
              ),
            ),
          ),
        ),
        SizedBox(height: emblemSize * 0.24),
        _name(context),
        SizedBox(height: nameFontSize * 0.18),
        _tagline(context),
      ],
    );
  }

  Widget _badge(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _emblemMotion(
          Container(
            width: emblemSize,
            height: emblemSize,
            padding: EdgeInsets.all(emblemSize * 0.045),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                colors: [
                  Color(0xFFB45309),
                  Color(0xFFFBBF24),
                  Color(0xFFF59E0B),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.amber.withAlpha(76),
                  blurRadius: 30,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Container(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF0A0A0A),
              ),
              child: Center(
                child: _logoEmblem(
                  size: emblemSize * 0.62,
                  fallback: _CrossGlyph(
                    height: emblemSize * 0.4,
                    color: const Color(0xFFFBBF24),
                  ),
                ),
              ),
            ),
          ),
        ),
        SizedBox(height: emblemSize * 0.24),
        _name(context),
        SizedBox(height: nameFontSize * 0.18),
        _tagline(context),
      ],
    );
  }

  Widget _welcome(BuildContext context) {
    final colors = context.colors;
    final badgeLabel = logo.tagline.isNotEmpty
        ? logo.tagline.toUpperCase()
        : 'WELCOME TO MCFAN';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: nameFontSize * 0.5,
            vertical: nameFontSize * 0.15,
          ),
          decoration: BoxDecoration(
            color: colors.goldPrimary.withAlpha(40),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.goldPrimary.withAlpha(120)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.celebration_outlined,
                color: colors.goldPrimary,
                size: taglineFontSize * 1.2,
              ),
              SizedBox(width: taglineFontSize * 0.4),
              Text(
                badgeLabel,
                style: OutfitStyle.get(
                  fontSize: taglineFontSize * 0.9,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2.0,
                  color: colors.goldPrimary,
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: nameFontSize * 0.3),
        _name(context),
        if (logo.tagline.isNotEmpty &&
            logo.tagline.toUpperCase() != badgeLabel) ...[
          SizedBox(height: nameFontSize * 0.18),
          _tagline(context),
        ],
      ],
    );
  }

  // ── Shared pieces ────────────────────────────────────────────────────────

  Widget _name(BuildContext context) {
    return _wrapText(
      Text(
        logo.name,
        textAlign: TextAlign.center,
        style: DisplayThemeRenderer.getTextStyle(
          fontSize: nameFontSize,
          fontWeight: FontWeight.bold,
          color: Colors.white,
          fontFamily: fontFamily,
          lineHeight: 1.15,
        ),
      ),
    );
  }

  Widget _tagline(BuildContext context) {
    final colors = context.colors;
    return _wrapText(
      Text(
        logo.tagline.toUpperCase(),
        textAlign: TextAlign.center,
        style: OutfitStyle.get(
          fontSize: taglineFontSize,
          letterSpacing: taglineFontSize * 0.28,
          fontWeight: FontWeight.bold,
          color: colors.goldPrimary,
          shadows: const [
            Shadow(offset: Offset(0, 2), blurRadius: 8, color: Colors.black87),
          ],
        ),
      ),
    );
  }
}

/// Front elevation of a church drawn as thin gold line work: gable, cross,
/// rose window, arched door, side aisles and lancet windows. Deliberately
/// diagrammatic rather than a filled illustration, so it stays crisp from a
/// 40px template thumbnail up to a full projection.
class _ChurchFacadePainter extends CustomPainter {
  const _ChurchFacadePainter({required this.color, required this.strokeWidth});

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Ground line and steps.
    canvas.drawLine(
      Offset(w * 0.02, h * 0.965),
      Offset(w * 0.98, h * 0.965),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.40, h * 0.985),
      Offset(w * 0.60, h * 0.985),
      paint,
    );

    // Nave body and gable.
    final nave = Path()
      ..moveTo(w * 0.30, h * 0.40)
      ..lineTo(w * 0.30, h * 0.94)
      ..moveTo(w * 0.70, h * 0.40)
      ..lineTo(w * 0.70, h * 0.94)
      ..moveTo(w * 0.30, h * 0.40)
      ..lineTo(w * 0.27, h * 0.40)
      ..lineTo(w * 0.50, h * 0.16)
      ..lineTo(w * 0.73, h * 0.40)
      ..lineTo(w * 0.70, h * 0.40);
    canvas.drawPath(nave, paint);

    // Cross at the apex.
    canvas.drawLine(
      Offset(w * 0.50, h * 0.035),
      Offset(w * 0.50, h * 0.145),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.44, h * 0.075),
      Offset(w * 0.56, h * 0.075),
      paint,
    );

    // Rose window.
    final rose = Offset(w * 0.50, h * 0.455);
    canvas.drawCircle(rose, w * 0.05, paint);
    canvas.drawLine(
      Offset(rose.dx, rose.dy - w * 0.035),
      Offset(rose.dx, rose.dy + w * 0.035),
      paint,
    );
    canvas.drawLine(
      Offset(rose.dx - w * 0.035, rose.dy),
      Offset(rose.dx + w * 0.035, rose.dy),
      paint,
    );

    // Arched door.
    final door = Path()
      ..moveTo(w * 0.44, h * 0.94)
      ..lineTo(w * 0.44, h * 0.68)
      ..quadraticBezierTo(w * 0.44, h * 0.565, w * 0.50, h * 0.565)
      ..quadraticBezierTo(w * 0.56, h * 0.565, w * 0.56, h * 0.68)
      ..lineTo(w * 0.56, h * 0.94);
    canvas.drawPath(door, paint);

    // Side aisles and their sloping roofs.
    for (final left in [true, false]) {
      final x0 = left ? 0.16 : 0.70;
      final x1 = left ? 0.30 : 0.84;
      final roofHigh = left ? 0.30 : 0.70;
      final roofLow = left ? 0.16 : 0.84;
      canvas.drawRect(Rect.fromLTRB(w * x0, h * 0.64, w * x1, h * 0.94), paint);
      canvas.drawLine(
        Offset(w * roofLow, h * 0.64),
        Offset(w * roofHigh, h * 0.555),
        paint,
      );
    }

    // Two lancet windows per aisle.
    for (final x in [0.185, 0.235, 0.745, 0.795]) {
      final window = Path()
        ..moveTo(w * x, h * 0.88)
        ..lineTo(w * x, h * 0.735)
        ..quadraticBezierTo(
          w * (x + 0.0125),
          h * 0.695,
          w * (x + 0.025),
          h * 0.735,
        )
        ..lineTo(w * (x + 0.025), h * 0.88);
      canvas.drawPath(window, paint);
    }
  }

  @override
  bool shouldRepaint(_ChurchFacadePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
}

/// Twin-spire church elevation with belfry lancets, central rose, arched
/// door and low side aisles. Coordinates are fractions of the paint box so
/// the same drawing stays crisp from a card thumbnail to the projector wall.
class _TwinSpiresPainter extends CustomPainter {
  const _TwinSpiresPainter({required this.color, required this.strokeWidth});

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final ground = Offset(w * 0.02, h * 0.955);
    canvas.drawLine(ground, Offset(w * 0.98, h * 0.955), paint);
    canvas.drawLine(
      Offset(w * 0.32, h * 0.985),
      Offset(w * 0.68, h * 0.985),
      paint,
    );

    // Low side aisles flank the towers and ground the wide drawing.
    for (final left in [true, false]) {
      final xOuter = left ? 0.085 : 0.915;
      final xInner = left ? 0.195 : 0.805;
      final roofOuter = h * 0.65;
      final roofInner = h * 0.56;
      canvas.drawLine(
        Offset(w * xOuter, roofOuter),
        Offset(w * xInner, roofInner),
        paint,
      );
      canvas.drawLine(
        Offset(w * xOuter, roofOuter),
        Offset(w * xOuter, h * 0.955),
        paint,
      );
    }

    // Twin towers and their pointed spires with apex crosses.
    for (final center in [0.27, 0.73]) {
      final half = 0.075;
      final tower = Path()
        ..moveTo(w * (center - half), h * 0.955)
        ..lineTo(w * (center - half), h * 0.37)
        ..lineTo(w * center, h * 0.10)
        ..lineTo(w * (center + half), h * 0.37)
        ..lineTo(w * (center + half), h * 0.955);
      canvas.drawPath(tower, paint);
      canvas.drawLine(
        Offset(w * (center - half), h * 0.37),
        Offset(w * (center + half), h * 0.37),
        paint,
      );

      // Cross at the spire point.
      canvas.drawLine(
        Offset(w * center, h * 0.015),
        Offset(w * center, h * 0.098),
        paint,
      );
      canvas.drawLine(
        Offset(w * (center - 0.035), h * 0.05),
        Offset(w * (center + 0.035), h * 0.05),
        paint,
      );

      // Pointed belfry opening.
      final belfry = Path()
        ..moveTo(w * (center - 0.024), h * 0.61)
        ..lineTo(w * (center - 0.024), h * 0.50)
        ..quadraticBezierTo(
          w * (center - 0.024),
          h * 0.45,
          w * center,
          h * 0.43,
        )
        ..quadraticBezierTo(
          w * (center + 0.024),
          h * 0.45,
          w * (center + 0.024),
          h * 0.50,
        )
        ..lineTo(w * (center + 0.024), h * 0.61)
        ..close();
      canvas.drawPath(belfry, paint);

      // Lower lancet.
      final lancet = Path()
        ..moveTo(w * (center - 0.016), h * 0.86)
        ..lineTo(w * (center - 0.016), h * 0.75)
        ..quadraticBezierTo(
          w * (center - 0.016),
          h * 0.72,
          w * center,
          h * 0.70,
        )
        ..quadraticBezierTo(
          w * (center + 0.016),
          h * 0.72,
          w * (center + 0.016),
          h * 0.75,
        )
        ..lineTo(w * (center + 0.016), h * 0.86)
        ..close();
      canvas.drawPath(lancet, paint);
    }

    // Gabled central nave.
    final nave = Path()
      ..moveTo(w * 0.345, h * 0.955)
      ..lineTo(w * 0.345, h * 0.40)
      ..lineTo(w * 0.50, h * 0.26)
      ..lineTo(w * 0.655, h * 0.40)
      ..lineTo(w * 0.655, h * 0.955);
    canvas.drawPath(nave, paint);

    // Central rose window.
    final rose = Offset(w * 0.50, h * 0.455);
    canvas.drawCircle(rose, w * 0.04, paint);
    canvas.drawLine(
      Offset(rose.dx, rose.dy - w * 0.04),
      Offset(rose.dx, rose.dy + w * 0.04),
      paint,
    );
    canvas.drawLine(
      Offset(rose.dx - w * 0.04, rose.dy),
      Offset(rose.dx + w * 0.04, rose.dy),
      paint,
    );

    // Pointed central door.
    final door = Path()
      ..moveTo(w * 0.44, h * 0.955)
      ..lineTo(w * 0.44, h * 0.76)
      ..quadraticBezierTo(w * 0.44, h * 0.68, w * 0.50, h * 0.63)
      ..quadraticBezierTo(w * 0.56, h * 0.68, w * 0.56, h * 0.76)
      ..lineTo(w * 0.56, h * 0.955);
    canvas.drawPath(door, paint);
  }

  @override
  bool shouldRepaint(_TwinSpiresPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
}

/// Pointed-arch church front with a tracery rose, paired lancets and a
/// central door; all ink is gold line work on the splash backdrop.
class _RoseWindowPainter extends CustomPainter {
  const _RoseWindowPainter({required this.color, required this.strokeWidth});

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawLine(
      Offset(w * 0.02, h * 0.955),
      Offset(w * 0.98, h * 0.955),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.38, h * 0.985),
      Offset(w * 0.62, h * 0.985),
      paint,
    );

    // Outer and inner pointed archivolts.
    final outer = Path()
      ..moveTo(w * 0.155, h * 0.94)
      ..lineTo(w * 0.155, h * 0.47)
      ..quadraticBezierTo(w * 0.155, h * 0.25, w * 0.50, h * 0.04)
      ..quadraticBezierTo(w * 0.845, h * 0.25, w * 0.845, h * 0.47)
      ..lineTo(w * 0.845, h * 0.94);
    canvas.drawPath(outer, paint);

    final inner = Path()
      ..moveTo(w * 0.205, h * 0.94)
      ..lineTo(w * 0.205, h * 0.49)
      ..quadraticBezierTo(w * 0.205, h * 0.31, w * 0.50, h * 0.13)
      ..quadraticBezierTo(w * 0.795, h * 0.31, w * 0.795, h * 0.49)
      ..lineTo(w * 0.795, h * 0.94);
    canvas.drawPath(inner, paint);

    // Low side aisles with sloping roofs.
    for (final left in [true, false]) {
      final xOuter = left ? 0.055 : 0.945;
      final xInner = left ? 0.155 : 0.845;
      canvas.drawLine(
        Offset(w * xOuter, h * 0.70),
        Offset(w * xInner, h * 0.58),
        paint,
      );
      canvas.drawLine(
        Offset(w * xOuter, h * 0.70),
        Offset(w * xOuter, h * 0.955),
        paint,
      );
    }

    // Tracery rose: rings, eight spokes and petal circles.
    final roseCenter = Offset(w * 0.50, h * 0.395);
    final radius = w * 0.105;
    canvas.drawCircle(roseCenter, radius, paint);
    canvas.drawCircle(roseCenter, radius * 0.72, paint);
    canvas.drawCircle(roseCenter, radius * 0.22, paint);
    final tracery = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (strokeWidth * 0.78).clamp(0.8, 2.0)
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final angle = (math.pi * 2 * i) / 8;
      final dx = math.cos(angle);
      final dy = math.sin(angle);
      canvas.drawLine(
        roseCenter + Offset(dx * radius * 0.24, dy * radius * 0.24),
        roseCenter + Offset(dx * radius * 0.98, dy * radius * 0.98),
        tracery,
      );
      canvas.drawCircle(
        roseCenter + Offset(dx * radius * 0.48, dy * radius * 0.48),
        radius * 0.17,
        tracery,
      );
    }

    // Paired lancets below the rose.
    for (final x in [0.33, 0.67]) {
      final lancet = Path()
        ..moveTo(w * (x - 0.03), h * 0.90)
        ..lineTo(w * (x - 0.03), h * 0.76)
        ..quadraticBezierTo(w * (x - 0.03), h * 0.68, w * x, h * 0.64)
        ..quadraticBezierTo(w * (x + 0.03), h * 0.68, w * (x + 0.03), h * 0.76)
        ..lineTo(w * (x + 0.03), h * 0.90);
      canvas.drawPath(lancet, paint);
    }

    // Pointed central door.
    final door = Path()
      ..moveTo(w * 0.435, h * 0.94)
      ..lineTo(w * 0.435, h * 0.80)
      ..quadraticBezierTo(w * 0.435, h * 0.73, w * 0.50, h * 0.68)
      ..quadraticBezierTo(w * 0.565, h * 0.73, w * 0.565, h * 0.80)
      ..lineTo(w * 0.565, h * 0.94);
    canvas.drawPath(door, paint);
  }

  @override
  bool shouldRepaint(_RoseWindowPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
}

/// Five-bay cloister arcade under a gabled roofline and cross.
class _ArcadePainter extends CustomPainter {
  const _ArcadePainter({required this.color, required this.strokeWidth});

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawLine(
      Offset(w * 0.02, h * 0.92),
      Offset(w * 0.98, h * 0.92),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.32, h * 0.98),
      Offset(w * 0.68, h * 0.98),
      paint,
    );

    // Gabled roofline and cross.
    final roof = Path()
      ..moveTo(w * 0.06, h * 0.35)
      ..lineTo(w * 0.37, h * 0.35)
      ..lineTo(w * 0.50, h * 0.16)
      ..lineTo(w * 0.63, h * 0.35)
      ..lineTo(w * 0.94, h * 0.35);
    canvas.drawPath(roof, paint);
    canvas.drawLine(
      Offset(w * 0.50, h * 0.015),
      Offset(w * 0.50, h * 0.155),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.455, h * 0.055),
      Offset(w * 0.545, h * 0.055),
      paint,
    );

    // Five pointed arches between slender columns.
    const bayCount = 5;
    const margin = 0.08;
    final bayWidth = (0.92 - margin) / bayCount;
    final columnHalf = 0.012;
    for (var i = 0; i < bayCount; i++) {
      final left = w * (margin + i * bayWidth + columnHalf);
      final right = w * (margin + (i + 1) * bayWidth - columnHalf);
      final center = (left + right) / 2;
      final arch = Path()
        ..moveTo(left, h * 0.90)
        ..lineTo(left, h * 0.58)
        ..quadraticBezierTo(left, h * 0.44, center, h * 0.39)
        ..quadraticBezierTo(right, h * 0.44, right, h * 0.58)
        ..lineTo(right, h * 0.90);
      canvas.drawPath(arch, paint);
    }

    // Capitals and bases tie the arcade together.
    for (var i = 0; i <= bayCount; i++) {
      final x = w * (margin + i * bayWidth);
      canvas.drawLine(
        Offset(x - w * 0.022, h * 0.565),
        Offset(x + w * 0.022, h * 0.565),
        paint,
      );
      canvas.drawLine(
        Offset(x - w * 0.02, h * 0.90),
        Offset(x + w * 0.02, h * 0.90),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ArcadePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
}

/// Engraved church seal: an outer and inner ring with radial ticks, leaving
/// the centre clear for the cross or the operator's logo. Ticks fade at small
/// sizes instead of thickening, so the seal still looks like a stamp in the
/// template grid.
class _SealPainter extends CustomPainter {
  const _SealPainter({required this.color, required this.strokeWidth});

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2 - strokeWidth;
    final ring = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawCircle(center, radius, ring);
    canvas.drawCircle(center, radius * 0.78, ring);

    final tick = Paint()
      ..color = color.withAlpha(185)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (strokeWidth * 0.55).clamp(0.7, 1.4)
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 32; i++) {
      final angle = (math.pi * 2 * i) / 32 - math.pi / 2;
      final long = i % 8 == 0;
      final inner = radius * (long ? 0.83 : 0.87);
      final outer = radius * 0.96;
      canvas.drawLine(
        center + Offset(math.cos(angle) * inner, math.sin(angle) * inner),
        center + Offset(math.cos(angle) * outer, math.sin(angle) * outer),
        tick,
      );
    }
  }

  @override
  bool shouldRepaint(_SealPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
}

/// Liturgical cross drawn from two bars, sized by [height].
///
/// Shared by every emblem-bearing splash layout. A cross is a stable piece of
/// church identity; a one-letter monogram is not, and it read as a placeholder
/// in the layout gallery and on the projector.
class _CrossGlyph extends StatelessWidget {
  const _CrossGlyph({required this.height, this.color, this.glow = false});

  final double height;

  /// Solid colour for crosses set on gold. Null uses the gold gradient.
  final Color? color;

  /// Soft amber halo for the gold-on-black crest.
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final width = height * 0.68;
    final barT = (height * 0.12).clamp(2.0, 12.0);
    final bar = BoxDecoration(
      color: color,
      gradient: color == null
          ? const LinearGradient(
              colors: [Color(0xFFFBBF24), Color(0xFFD97706)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            )
          : null,
      borderRadius: BorderRadius.circular(barT / 2),
      boxShadow: glow && color == null
          ? [BoxShadow(color: Colors.amber.withAlpha(90), blurRadius: 14)]
          : null,
    );
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Container(width: barT, height: height, decoration: bar),
          Positioned(
            top: height * 0.26,
            child: Container(width: width, height: barT, decoration: bar),
          ),
        ],
      ),
    );
  }
}

typedef ChurchLogoView = ChurchSplashView;
