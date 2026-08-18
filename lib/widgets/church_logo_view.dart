import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/models.dart';
import '../services/display_theme_renderer.dart';
import '../services/logo_templates.dart';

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

  const ChurchLogoView({
    super.key,
    required this.logo,
    this.fontFamily = 'segoe',
    this.nameFontSize = 40,
    this.taglineFontSize = 16,
    this.emblemSize = 100,
    this.fullscreenPhoto = false,
  });

  @override
  Widget build(BuildContext context) {
    final template = logoTemplateById(logo.template);

    // The photo template needs a photo; without one it gracefully falls back
    // to the classic emblem so a fresh install never shows a blank screen.
    if (template.id == 'photo' && logo.hasPhoto) {
      return _PhotoTemplate(
        logo: logo,
        fontFamily: fontFamily,
        nameFontSize: nameFontSize,
        taglineFontSize: taglineFontSize,
        fullscreen: fullscreenPhoto,
      );
    }

    switch (template.id) {
      case 'photo':
      case 'emblem':
        return _emblem(context);
      case 'minimal':
        return _minimal(context);
      case 'badge':
        return _badge(context);
      case 'banner':
        return _banner(context);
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
              colors: [Colors.transparent, Color(0xFFF59E0B), Colors.transparent],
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

  Widget _banner(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: nameFontSize * 0.7,
            vertical: nameFontSize * 0.16,
          ),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFB45309), Color(0xFFF59E0B), Color(0xFFD97706)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(nameFontSize * 0.16),
            boxShadow: [
              BoxShadow(
                color: Colors.amber.withAlpha(76),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Text(
            logo.name,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: nameFontSize,
              fontWeight: FontWeight.w900,
              color: const Color(0xFF0A0A0A),
            ),
          ),
        ),
        SizedBox(height: nameFontSize * 0.24),
        _tagline(context),
      ],
    );
  }

  Widget _cross(BuildContext context) {
    final barWidth = emblemSize * 0.16;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Both beams centered in the same box, overlapped via Stack.
        SizedBox(
          width: emblemSize * 0.92,
          height: emblemSize * 0.92,
          child: Stack(
            children: [
              Center(
                // Vertical beam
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
                // Horizontal beam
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
    return Text(
      logo.tagline.toUpperCase(),
      textAlign: TextAlign.center,
      style: GoogleFonts.outfit(
        fontSize: taglineFontSize,
        letterSpacing: taglineFontSize * 0.28,
        fontWeight: FontWeight.bold,
        color: const Color(0xFFF59E0B),
        shadows: const [
          Shadow(
            offset: Offset(0, 2),
            blurRadius: 8,
            color: Colors.black87,
          ),
        ],
      ),
    );
  }
}

/// Photo template: a 16:9 image card with the church name overlaid at the
/// bottom over a dark scrim, so the photo reads cleanly on the projector.
class _PhotoTemplate extends StatelessWidget {
  final ChurchLogoInfo logo;
  final String fontFamily;
  final double nameFontSize;
  final double taglineFontSize;
  final bool fullscreen;

  const _PhotoTemplate({
    required this.logo,
    required this.fontFamily,
    required this.nameFontSize,
    required this.taglineFontSize,
    this.fullscreen = false,
  });

  @override
  Widget build(BuildContext context) {
    // Full-bleed mode (projector): the photo fills the whole screen edge to
    // edge. The image is shown as large as possible without cropping
    // (BoxFit.contain), so a 16:9 flyer fills a 16:9 screen completely while
    // a differently-shaped image letterboxes instead of losing content.
    // The bottom scrim + name/tagline overlay are kept from the card design.
    if (fullscreen) {
      return LayoutBuilder(
        builder: (context, constraints) {
          // Scale the 1180px-card overlay proportions to this window so the
          // name/tagline stay proportionate to the image at any screen size.
          final ratio = (constraints.maxWidth / 1180.0).clamp(0.5, 2.2).toDouble();
          return Stack(
            fit: StackFit.expand,
            children: [
              Image.file(
                File(logo.imagePath),
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => _photoFallback(context),
              ),
              // Dark scrim at the bottom keeps the overlay text legible
              // over bright photo areas.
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
                bottom: constraints.maxHeight * 0.07,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      logo.name,
                      textAlign: TextAlign.center,
                      style: DisplayThemeRenderer.getTextStyle(
                        fontSize: nameFontSize * 0.5 * ratio,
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
                      style: GoogleFonts.outfit(
                        fontSize: taglineFontSize * 0.72 * ratio,
                        letterSpacing: taglineFontSize * 0.2,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFFF59E0B),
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
                // over bright photo areas.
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
                        style: GoogleFonts.outfit(
                          fontSize: taglineFontSize * 0.72,
                          letterSpacing: taglineFontSize * 0.2,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFFF59E0B),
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
        child: Icon(Icons.broken_image_outlined, size: 64, color: Colors.white38),
      ),
    );
  }
}
