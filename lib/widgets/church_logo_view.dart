import 'dart:io';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/display_theme_renderer.dart';
import '../services/logo_templates.dart';
import '../services/theme_service.dart';
import 'first_bank_giving_template.dart';
import 'shared/text_style_cache.dart';

/// Single render path for the church logo screen, shared by the TV projector,
/// the live-monitor preview, the Settings preview and the Media template cards.
///
/// Everything scales from [nameFontSize] so the same widget works fullscreen
/// (68px+ on the projector) and as a 14px thumbnail in the media grid.
class ChurchLogoView extends StatelessWidget {
  final ChurchLogoInfo logo;
  final String fontFamily;
  final double nameFontSize;
  final double taglineFontSize;
  final double emblemSize;

  /// When true, the photo template fills the available area edge to edge
  /// (used by the projector) instead of the fixed-width 16:9 card used in
  /// previews and thumbnails. Non-photo templates are unaffected.
  final bool fullscreenPhoto;

  /// Extra scale applied to the full-bleed photo (operator Ctrl+/Ctrl−).
  /// Ignored by non-photo templates and card previews.
  final double zoom;

  const ChurchLogoView({
    super.key,
    required this.logo,
    this.fontFamily = 'segoe',
    this.nameFontSize = 40,
    this.taglineFontSize = 16,
    this.emblemSize = 100,
    this.fullscreenPhoto = false,
    this.zoom = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    final template = logoTemplateById(logo.template);

    // Blank template: a full-bleed photo when one is set (no branding
    // overlay — the photo is the content), otherwise nothing but the themed
    // background.
    if (template.id == 'blank') {
      if (logo.hasPhoto) {
        return _PhotoTemplate(
          logo: logo,
          fontFamily: fontFamily,
          nameFontSize: nameFontSize,
          taglineFontSize: taglineFontSize,
          fullscreen: fullscreenPhoto,
          overlay: false,
          zoom: zoom,
        );
      }
      return const SizedBox.shrink();
    }

    // The photo template needs a photo; without one it gracefully falls back
    // to the classic emblem so a fresh install never shows a blank screen.
    if (template.id == 'photo' && logo.hasPhoto) {
      return _PhotoTemplate(
        logo: logo,
        fontFamily: fontFamily,
        nameFontSize: nameFontSize,
        taglineFontSize: taglineFontSize,
        fullscreen: fullscreenPhoto,
        zoom: zoom,
      );
    }

    switch (template.id) {
      case 'photo':
      case 'emblem':
        return _emblem(context);
      case 'minimal':
      case 'clean':
        return _minimal(context);
      case 'badge':
        return _badge(context);
      case 'welcome':
        return _welcome(context);
      case 'giving':
        return FirstBankGivingTemplate(
          nameFontSize: nameFontSize,
          taglineFontSize: taglineFontSize,
        );
      case 'cross':
        return _cross(context);
      default:
        return _emblem(context);
    }
  }

  // ── Template layouts ─────────────────────────────────────────────────────

  Widget _emblem(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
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
        SizedBox(height: emblemSize * 0.24),
        _name(context),
        SizedBox(height: nameFontSize * 0.18),
        _tagline(context),
      ],
    );
  }

  Widget _minimal(BuildContext context) {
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

  Widget _badge(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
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
        SizedBox(height: emblemSize * 0.24),
        _name(context),
        SizedBox(height: nameFontSize * 0.18),
        _tagline(context),
      ],
    );
  }

  Widget _cross(BuildContext context) {
    final barWidth = emblemSize * 0.16;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: emblemSize * 0.92,
          height: emblemSize * 0.92,
          child: Stack(
            children: [
              Center(
                child: Container(
                  width: barWidth,
                  height: emblemSize * 0.92,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFD97706), Color(0xFFFBBF24)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    borderRadius: BorderRadius.circular(barWidth / 2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.amber.withAlpha(89),
                        blurRadius: 26,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                ),
              ),
              Center(
                child: Container(
                  width: emblemSize * 0.92,
                  height: barWidth,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFD97706), Color(0xFFFBBF24)],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                    borderRadius: BorderRadius.circular(barWidth / 2),
                  ),
                ),
              ),
            ],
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
    final badgeLabel = logo.tagline.isNotEmpty ? logo.tagline.toUpperCase() : 'WELCOME TO MCFAN';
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
              Icon(Icons.celebration_outlined, color: colors.goldPrimary, size: taglineFontSize * 1.2),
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
        if (logo.tagline.isNotEmpty && logo.tagline.toUpperCase() != badgeLabel) ...[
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

/// Photo template. In card/preview mode it's a 16:9 image card with the
/// church name overlaid at the bottom over a dark scrim; in fullscreen
/// (projector) mode the photo fills the window edge to edge with no overlay.
/// [overlay] can be turned off explicitly (the Blank template) so a photo
/// shows clean without branding even in previews.
class _PhotoTemplate extends StatelessWidget {
  final ChurchLogoInfo logo;
  final String fontFamily;
  final double nameFontSize;
  final double taglineFontSize;
  final bool fullscreen;
  final bool overlay;
  final double zoom;

  const _PhotoTemplate({
    required this.logo,
    required this.fontFamily,
    required this.nameFontSize,
    required this.taglineFontSize,
    this.fullscreen = false,
    this.overlay = true,
    this.zoom = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    // Full-bleed mode (projector): the photo fills the whole window edge to
    // edge. BoxFit.cover scales the image up until the shorter side fills
    // the window, cropping only what doesn't fit — so a flyer or photo never
    // sits letterboxed with black bars. The name/tagline overlay is dropped
    // here: the image itself is the content (a designed flyer already carries
    // its own branding).
    if (fullscreen) {
      return LayoutBuilder(
        builder: (context, constraints) {
          return Stack(
            fit: StackFit.expand,
            children: [
              // Transform.scale zooms around the centre: >1 crops in, <1
              // letterboxes — the operator's Ctrl+/Ctrl− view of the image.
              Transform.scale(
                scale: zoom,
                child: Image.file(
                  File(logo.imagePath),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _photoFallback(context),
                ),
              ),
            ],
          );
        },
      );
    }

    final width = (nameFontSize * 9.5).clamp(320.0, 1180.0);
    final height = width * 9 / 16;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(width * 0.03),
          child: SizedBox(
            width: width,
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.file(
                  File(logo.imagePath),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _photoFallback(context),
                ),
                // Dark scrim at the bottom keeps the overlay text legible
                // over bright photo areas (skipped when overlay is off).
                if (overlay) ...[
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.45, 1.0],
                        colors: [
                          Colors.transparent,
                          Colors.black.withAlpha(235),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: height * 0.07,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          logo.name,
                          textAlign: TextAlign.center,
                          style: DisplayThemeRenderer.getTextStyle(
                            fontSize: nameFontSize * 0.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            fontFamily: fontFamily,
                            lineHeight: 1.15,
                          ),
                        ),
                        SizedBox(height: taglineFontSize * 0.5),
                        Text(
                          logo.tagline.toUpperCase(),
                          textAlign: TextAlign.center,
                          style: OutfitStyle.get(
                            fontSize: taglineFontSize * 0.72,
                            letterSpacing: taglineFontSize * 0.2,
                            fontWeight: FontWeight.bold,
                            color: context.colors.goldPrimary,
                            shadows: const [
                              Shadow(
                                offset: Offset(0, 2),
                                blurRadius: 8,
                                color: Colors.black87,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Shown when the stored photo file no longer exists (e.g. it was deleted
  /// on disk) — a graceful placeholder instead of a broken image.
  Widget _photoFallback(BuildContext context) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1F2937), Color(0xFF111827), Color(0xFF030712)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: const Center(
        child: Icon(
          Icons.broken_image_outlined,
          size: 64,
          color: Colors.white38,
        ),
      ),
    );
  }
}
