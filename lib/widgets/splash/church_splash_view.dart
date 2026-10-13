import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/display_theme_renderer.dart';
import '../../services/splash_motion_preferences.dart';
import '../../services/splash_templates.dart';
import '../../services/theme_service.dart';
import '../shared/text_style_cache.dart';
import 'first_bank_giving_template.dart';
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

  /// Templates that contain an emblem element (cross / monogram / badge).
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
    final emblemTargeted = s == SplashMotionStyle.emblemPulse ||
        s == SplashMotionStyle.heartbeat;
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

  /// Wraps an emblem/cross/monogram element in the transform-only emblem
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
        return FirstBankGivingTemplate(
          nameFontSize: nameFontSize,
          taglineFontSize: taglineFontSize,
        );
      default:
        return _clean(context);
    }
  }

  // ── Template layouts ─────────────────────────────────────────────────────

  Widget _clean(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _name(context),
        Container(
          width: nameFontSize * 3.2,
          height: 2,
          margin: EdgeInsets.symmetric(vertical: nameFontSize * 0.2),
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

  Widget _horizon(BuildContext context) {
    final barWidth = nameFontSize * 2.2;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _name(context),
        SizedBox(height: nameFontSize * 0.16),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: barWidth,
              height: 1.5,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.transparent, Color(0xFFF59E0B)],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: nameFontSize * 0.2),
              child: Transform.rotate(
                angle: 0.785398,
                child: Container(
                  width: (nameFontSize * 0.22).clamp(4.0, 12.0),
                  height: (nameFontSize * 0.22).clamp(4.0, 12.0),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.amber.withAlpha(120),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Container(
              width: barWidth,
              height: 1.5,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFF59E0B), Colors.transparent],
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: nameFontSize * 0.16),
        _tagline(context),
      ],
    );
  }

  Widget _crossClean(BuildContext context) {
    final crossH = (emblemSize * 0.55).clamp(24.0, 80.0);
    final crossW = crossH * 0.68;
    final barT = (crossH * 0.12).clamp(2.5, 9.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _emblemMotion(
          SizedBox(
            width: crossW,
            height: crossH,
            child: Stack(
            alignment: Alignment.topCenter,
            children: [
              Container(
                width: barT,
                height: crossH,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFBBF24), Color(0xFFD97706)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  borderRadius: BorderRadius.circular(barT / 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.amber.withAlpha(90),
                      blurRadius: 14,
                    ),
                  ],
                ),
              ),
              Positioned(
                top: crossH * 0.26,
                child: Container(
                  width: crossW,
                  height: barT,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFBBF24), Color(0xFFD97706)],
                    ),
                    borderRadius: BorderRadius.circular(barT / 2),
                  ),
                ),
              ),
            ],
          ),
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
              colors: [Colors.transparent, Color(0xFFF59E0B), Colors.transparent],
            ),
            borderRadius: BorderRadius.circular(1),
          ),
        ),
        _tagline(context),
      ],
    );
  }

  Widget _crestDiamond(BuildContext context) {
    final dSize = (emblemSize * 0.65).clamp(28.0, 90.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _emblemMotion(
          Transform.rotate(
            angle: 0.785398,
            child: Container(
              width: dSize,
              height: dSize,
            decoration: BoxDecoration(
              border: Border.all(
                color: const Color(0xFFF59E0B),
                width: (dSize * 0.05).clamp(1.5, 4.0),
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
            child: Transform.rotate(
              angle: -0.785398,
              child: Center(
                child: Text(
                  logo.monogram,
                  style: TextStyle(
                    fontSize: dSize * 0.5,
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFFFBBF24),
                  ),
                ),
              ),
            ),
          ),
        ),
        ),
        SizedBox(height: nameFontSize * 0.26),
        _name(context),
        SizedBox(height: nameFontSize * 0.15),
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
                colors: [Colors.transparent, Color(0xFFF59E0B), Colors.transparent],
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
                  colors: [Colors.transparent, Color(0xFFFBBF24), Colors.transparent],
                ),
              ),
            ),
            _name(context),
            Container(
              width: nameFontSize * 3.4,
              height: 1.5,
              margin: EdgeInsets.only(top: nameFontSize * 0.16, bottom: nameFontSize * 0.16),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.transparent, Color(0xFFFBBF24), Colors.transparent],
                ),
              ),
            ),
            _tagline(context),
          ],
        ),
      ],
    );
  }

  Widget _bold(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.star_rate_rounded, color: const Color(0xFFFBBF24), size: nameFontSize * 0.4),
            SizedBox(width: nameFontSize * 0.15),
            Icon(Icons.star_rate_rounded, color: const Color(0xFFF59E0B), size: nameFontSize * 0.55),
            SizedBox(width: nameFontSize * 0.15),
            Icon(Icons.star_rate_rounded, color: const Color(0xFFFBBF24), size: nameFontSize * 0.4),
          ],
        ),
        SizedBox(height: nameFontSize * 0.2),
        Text(
          logo.name.toUpperCase(),
          textAlign: TextAlign.center,
          style: DisplayThemeRenderer.getTextStyle(
            fontSize: nameFontSize * 1.1,
            fontWeight: FontWeight.w900,
            color: const Color(0xFFFBBF24),
            fontFamily: fontFamily,
            lineHeight: 1.15,
          ).copyWith(
            letterSpacing: 2.0,
            shadows: [
              Shadow(
                color: Colors.amber.withAlpha(150),
                blurRadius: 18,
              ),
            ],
          ),
        ),
        SizedBox(height: nameFontSize * 0.2),
        Container(
          width: nameFontSize * 4.0,
          height: 2.5,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFD97706), Color(0xFFFBBF24), Color(0xFFD97706)],
            ),
            borderRadius: BorderRadius.circular(1.5),
            boxShadow: [
              BoxShadow(
                color: Colors.amber.withAlpha(120),
                blurRadius: 10,
              ),
            ],
          ),
        ),
        SizedBox(height: nameFontSize * 0.18),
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
                BoxShadow(
                  color: Colors.amber.withAlpha(100),
                  blurRadius: 12,
                ),
              ],
            ),
          ),
          SizedBox(width: nameFontSize * 0.4),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
              SizedBox(height: nameFontSize * 0.15),
              Text(
                logo.tagline.toUpperCase(),
                style: OutfitStyle.get(
                  fontSize: taglineFontSize * 0.9,
                  letterSpacing: taglineFontSize * 0.22,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFFF59E0B),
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
            child: Text(
              logo.monogram,
              style: TextStyle(
                fontSize: emblemSize * 0.54,
                fontWeight: FontWeight.w900,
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
              colors: [Color(0xFFB45309), Color(0xFFFBBF24), Color(0xFFF59E0B)],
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
              child: Text(
                logo.monogram,
                style: TextStyle(
                  fontSize: emblemSize * 0.46,
                  fontWeight: FontWeight.w900,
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
    return Text(
      logo.name,
      textAlign: TextAlign.center,
      style: DisplayThemeRenderer.getTextStyle(
        fontSize: nameFontSize,
        fontWeight: FontWeight.bold,
        color: Colors.white,
        fontFamily: fontFamily,
        lineHeight: 1.15,
      ),
    );
  }

  Widget _tagline(BuildContext context) {
    final colors = context.colors;
    return Text(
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
    );
  }
}

typedef ChurchLogoView = ChurchSplashView;
