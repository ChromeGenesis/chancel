import 'dart:io';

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

    if (animate) {
      view = SplashAmbientAnimation(
        style: _motionStyle,
        intensity: _motionIntensity,
        stageSize: stageSize,
        child: view,
      );
    }
    return view;
  }

  /// Wraps an emblem/cross element in the transform-only emblem
  /// motion when the configured style targets the emblem; returns it
  /// untouched otherwise.
  Widget _emblemMotion(Widget child) {
    if (!animate) return child;
    return SplashEmblemMotion(
      style: _motionStyle,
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
          filterQuality: FilterQuality.high,
          errorBuilder: (_, _, _) => fallback,
        ),
      ),
    );
  }

  Widget _buildTemplate(BuildContext context) {
    final template = splashTemplateById(logo.template);

    switch (template.id) {
      case 'clean':
        return _clean(context);
      case 'horizon':
        return _horizon(context);
      case 'cross_clean':
        return _crossClean(context);
      case 'crest_diamond':
        return _crestDiamond(context);
      case 'frame_box':
        return _frameBox(context);
      case 'radiant':
        return _radiant(context);
      case 'bold':
        return _bold(context);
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
        return _clean(context);
    }
  }

  // ── Template layouts ─────────────────────────────────────────────────────

  /// Natural wrap width for splash text, in the stage's own logical pixels.
  ///
  /// A long tagline laid out on one line used to be wider than the screen, so
  /// the fit box scaled the whole lockup DOWN until the name was tiny. Wrapping
  /// the text against the stage lets the name scale UP to the height instead.
  /// 52% leaves room for the editorial rules and emblem beside the words.
  double? get _textWrapWidth {
    final stage = stageSize;
    if (stage == null || stage.width <= 0) return null;
    return stage.width * 0.52;
  }

  Widget _wrapText(Widget child) {
    final width = _textWrapWidth;
    if (width == null) return child;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: child,
    );
  }

  /// Editorial lockup: everything hangs off a vertical gold rule on the
  /// left and reads left-aligned. It is the only template that breaks the
  /// centred stack, so the five layouts no longer differ only in the small
  /// ornament between name and tagline.
  Widget _clean(BuildContext context) {
    final colors = context.colors;
    final ruleW = (nameFontSize * 0.1).clamp(3.0, 8.0);
    return IntrinsicHeight(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: ruleW,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFBBF24), Color(0xFFD97706)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.circular(ruleW / 2),
              boxShadow: [
                BoxShadow(color: Colors.amber.withAlpha(100), blurRadius: 12),
              ],
            ),
          ),
          SizedBox(width: nameFontSize * 0.45),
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
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    fontFamily: fontFamily,
                    lineHeight: 1.15,
                  ),
                ),
              ),
              SizedBox(height: nameFontSize * 0.18),
              _wrapText(
                Text(
                  logo.tagline.toUpperCase(),
                  textAlign: TextAlign.left,
                  style: OutfitStyle.get(
                    fontSize: taglineFontSize,
                    letterSpacing: taglineFontSize * 0.28,
                    fontWeight: FontWeight.bold,
                    color: colors.goldPrimary,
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
      ),
    );
  }

  /// The beam is the hero: the name sits above a full-width horizon line
  /// with a glowing diamond pip at its centre, like a sun on the horizon,
  /// and the tagline drops below it. The line is deliberately the widest
  /// element in the lockup — everything else is centred under it.
  Widget _horizon(BuildContext context) {
    final beamW = nameFontSize * 5.6;
    final pip = (nameFontSize * 0.3).clamp(5.0, 20.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _name(context),
        SizedBox(height: nameFontSize * 0.34),
        Stack(
          alignment: Alignment.center,
          children: [
            // Glow band behind the beam so the horizon reads as light
            // spilling along the line, not a 2px rule on black.
            Container(
              width: beamW,
              height: nameFontSize * 0.5,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFFF59E0B).withAlpha(55),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: beamW / 2,
                  height: 2.5,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.transparent, Color(0xFFF59E0B)],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: nameFontSize * 0.14,
                  ),
                  child: Transform.rotate(
                    angle: 0.785398,
                    child: Container(
                      width: pip,
                      height: pip,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFBBF24),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.amber.withAlpha(150),
                            blurRadius: 14,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Container(
                  width: beamW / 2,
                  height: 2.5,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFFF59E0B), Colors.transparent],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        SizedBox(height: nameFontSize * 0.3),
        _tagline(context),
      ],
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

  /// Double-diamond crest: a bold outer diamond ringed by a fine inner
  /// one, gold cross upright at the centre. The name is set letterspaced
  /// uppercase — the only template that changes the name's case and
  /// tracking, which is what separates it from the cross at a glance.
  Widget _crestDiamond(BuildContext context) {
    final dSize = (emblemSize * 0.7).clamp(30.0, 96.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _emblemMotion(
          Stack(
            alignment: Alignment.center,
            children: [
              Transform.rotate(
                angle: 0.785398,
                child: Container(
                  width: dSize,
                  height: dSize,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: const Color(0xFFF59E0B),
                      width: (dSize * 0.05).clamp(1.5, 3.5),
                    ),
                    borderRadius: BorderRadius.circular(dSize * 0.14),
                    color: const Color(0xFF0A0A0A),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.amber.withAlpha(70),
                        blurRadius: 20,
                      ),
                    ],
                  ),
                ),
              ),
              Transform.rotate(
                angle: 0.785398,
                child: Container(
                  width: dSize * 0.7,
                  height: dSize * 0.7,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: const Color(0xFFF59E0B).withAlpha(170),
                      width: 1.2,
                    ),
                    borderRadius: BorderRadius.circular(dSize * 0.1),
                  ),
                ),
              ),
              _logoEmblem(
                size: dSize * 0.58,
                fallback: _CrossGlyph(height: dSize * 0.46, glow: true),
              ),
            ],
          ),
        ),
        SizedBox(height: nameFontSize * 0.32),
        _wrapText(
          Text(
            logo.name.toUpperCase(),
            textAlign: TextAlign.center,
            style: DisplayThemeRenderer.getTextStyle(
              fontSize: nameFontSize,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              fontFamily: fontFamily,
              lineHeight: 1.15,
            ).copyWith(letterSpacing: nameFontSize * 0.09),
          ),
        ),
        SizedBox(height: nameFontSize * 0.16),
        _tagline(context),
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

  /// Marquee: the glowing gold headline is framed top and bottom by
  /// matched rules — a star centred in the top rule, a diamond pip in the
  /// bottom one. The name is the whole design; the tagline sits outside
  /// the frame, the only template that separates the two that way.
  Widget _bold(BuildContext context) {
    final ruleW = nameFontSize * 2.0;

    Widget leftRule() => Container(
      width: ruleW,
      height: 1.5,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.transparent, Color(0xFFF59E0B)],
        ),
      ),
    );

    Widget rightRule() => Container(
      width: ruleW,
      height: 1.5,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFFF59E0B), Colors.transparent],
        ),
      ),
    );

    final pip = (nameFontSize * 0.26).clamp(4.0, 16.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            leftRule(),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: nameFontSize * 0.18),
              child: Icon(
                Icons.star_rate_rounded,
                color: const Color(0xFFFBBF24),
                size: nameFontSize * 0.42,
              ),
            ),
            rightRule(),
          ],
        ),
        SizedBox(height: nameFontSize * 0.24),
        _wrapText(
          Text(
            logo.name.toUpperCase(),
            textAlign: TextAlign.center,
            style:
                DisplayThemeRenderer.getTextStyle(
                  fontSize: nameFontSize * 1.1,
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFFFBBF24),
                  fontFamily: fontFamily,
                  lineHeight: 1.15,
                ).copyWith(
                  letterSpacing: nameFontSize * 0.1,
                  shadows: [
                    Shadow(color: Colors.amber.withAlpha(150), blurRadius: 18),
                  ],
                ),
          ),
        ),
        SizedBox(height: nameFontSize * 0.24),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            leftRule(),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: nameFontSize * 0.18),
              child: Transform.rotate(
                angle: 0.785398,
                child: Container(
                  width: pip,
                  height: pip,
                  decoration: const BoxDecoration(color: Color(0xFFFBBF24)),
                ),
              ),
            ),
            rightRule(),
          ],
        ),
        SizedBox(height: nameFontSize * 0.22),
        _tagline(context),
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
