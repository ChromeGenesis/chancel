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
      case 'clean':
        return _editorial(context);
      case 'horizon':
        return _facade(context);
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
        return _editorial(context);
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

  /// Editorial masthead: the last word of the name carries the scale, the
  /// words before it become a gold overline, and a full-height rule anchors
  /// the left edge. Splitting the real name gives a two-tier masthead without
  /// inventing a label, and keeps long names from shrinking into one line.
  Widget _editorial(BuildContext context) {
    final parts = _splitName(logo.name);
    final ruleW = (nameFontSize * 0.085).clamp(3.0, 7.0);
    return IntrinsicHeight(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: ruleW,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_stageGoldLight, Color(0xFFB45309)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.circular(ruleW / 2),
              boxShadow: [
                BoxShadow(color: _stageGold.withAlpha(90), blurRadius: 14),
              ],
            ),
          ),
          SizedBox(width: nameFontSize * 0.42),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (parts.lead.isNotEmpty) ...[
                _wrapText(
                  Text(
                    parts.lead.toUpperCase(),
                    textAlign: TextAlign.left,
                    style: OutfitStyle.get(
                      fontSize: taglineFontSize * 1.05,
                      letterSpacing: taglineFontSize * 0.26,
                      fontWeight: FontWeight.w700,
                      color: _stageGold,
                      height: 1.3,
                    ),
                  ),
                ),
                SizedBox(height: nameFontSize * 0.1),
              ],
              _wrapText(
                Text(
                  parts.focus,
                  textAlign: TextAlign.left,
                  style: DisplayThemeRenderer.getTextStyle(
                    fontSize: nameFontSize * 1.12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    fontFamily: fontFamily,
                    lineHeight: 1.02,
                  ),
                ),
              ),
              SizedBox(height: nameFontSize * 0.24),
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
      ),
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: drawingW,
          height: drawingH,
          child: CustomPaint(
            painter: _ChurchFacadePainter(
              color: _stageGold,
              strokeWidth: (drawingW * 0.006).clamp(1.0, 2.4),
            ),
          ),
        ),
        SizedBox(height: nameFontSize * 0.24),
        _name(context),
        SizedBox(height: nameFontSize * 0.14),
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

  /// Splits "Mcfan Sanctuary" into ("Mcfan", "Sanctuary") for the masthead.
  /// A one-word name keeps the whole word as the focus and drops the overline.
  ({String lead, String focus}) _splitName(String value) {
    final name = value.trim();
    final split = name.lastIndexOf(' ');
    if (split <= 0) return (lead: '', focus: name);
    return (lead: name.substring(0, split), focus: name.substring(split + 1));
  }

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
