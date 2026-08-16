import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/models.dart';

class DisplayThemeRenderer {
  static BoxDecoration getDecorationForMedia(MediaItem media) {
    return getDecorationFromCss(media.cssBackground ?? '', thumb: media.thumb);
  }

  static BoxDecoration getDecorationFromCss(String css, {String? thumb}) {
    final bg = css.toLowerCase();
    final t = (thumb ?? '').toLowerCase();

    // 1. Amber / Cathedral Stained Glass / Golden Sabbath / Tithes
    if (bg.contains('217, 119, 6') ||
        bg.contains('245, 158, 11') ||
        bg.contains('amber') ||
        t == 'amber' ||
        bg.contains('#451a03') ||
        bg.contains('golden')) {
      return const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0.0, -0.4),
          radius: 1.25,
          colors: [
            Color(0xFFD97706), // Amber-600 vivid center
            Color(0xFF92400E), // Amber-800
            Color(0xFF1E1B4B), // Indigo-950
            Color(0xFF020617), // Slate-950
          ],
          stops: [0.0, 0.45, 0.8, 1.0],
        ),
      );
    }

    // 2. Emerald Living Waters / Emerald Grace
    if (bg.contains('#022c22') ||
        bg.contains('16, 185, 129') ||
        bg.contains('emerald') ||
        t == 'emerald' ||
        bg.contains('#064e3b')) {
      return const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0.3, -0.4),
          radius: 1.25,
          colors: [
            Color(0xFF059669), // Emerald-600 vivid
            Color(0xFF065F46), // Emerald-800
            Color(0xFF022C22), // Emerald-950
            Color(0xFF01140E),
          ],
          stops: [0.0, 0.45, 0.8, 1.0],
        ),
      );
    }

    // 3. Royal Burgundy Glory / Crimson Praise
    if (bg.contains('#4c0519') ||
        bg.contains('225, 29, 72') ||
        bg.contains('rose') ||
        t == 'rose' ||
        bg.contains('crimson') ||
        bg.contains('#1f040d') ||
        bg.contains('burgundy')) {
      return const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0.0, -0.3),
          radius: 1.25,
          colors: [
            Color(0xFFBE123C), // Rose-700 vivid
            Color(0xFF881337), // Rose-900
            Color(0xFF4C0519), // Rose-950
            Color(0xFF020617),
          ],
          stops: [0.0, 0.45, 0.8, 1.0],
        ),
      );
    }

    // 4. Midnight Worship Rays / Sky Blue / Navy
    if (bg.contains('56, 189, 248') ||
        bg.contains('#082f49') ||
        bg.contains('blue') ||
        t == 'blue' ||
        bg.contains('navy') ||
        bg.contains('#1e293b')) {
      return const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0.0, -0.5),
          radius: 1.3,
          colors: [
            Color(0xFF0284C7), // Sky-600 vivid
            Color(0xFF0369A1), // Sky-700
            Color(0xFF082F49), // Sky-950
            Color(0xFF020617),
          ],
          stops: [0.0, 0.4, 0.75, 1.0],
        ),
      );
    }

    // 5. Indigo / Welcome Slide / Custom Linear
    if (bg.contains('#1e1b4b') || t == 'indigo' || bg.contains('indigo')) {
      return const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF3730A3), // Indigo-800 vivid
            Color(0xFF1E1B4B), // Indigo-950
            Color(0xFF0F172A), // Slate-900
            Color(0xFF020617), // Slate-950
          ],
          stops: [0.0, 0.4, 0.75, 1.0],
        ),
      );
    }

    // Default Sanctuary Slate / Midnight
    return const BoxDecoration(
      gradient: RadialGradient(
        center: Alignment(0.0, -0.3),
        radius: 1.25,
        colors: [
          Color(0xFF475569), // Slate-600
          Color(0xFF1E293B), // Slate-800
          Color(0xFF0F172A), // Slate-900
          Color(0xFF020617), // Slate-950
        ],
        stops: [0.0, 0.35, 0.7, 1.0],
      ),
    );
  }

  static BoxDecoration getBackgroundDecoration(DisplayState state, {bool isPreview = false}) {
    if (state.isBlack) {
      return const BoxDecoration(color: Colors.black);
    }

    final theme = state.theme;

    // 1. Custom Background (from Media Tab or custom gradient)
    if (theme.customBg.isNotEmpty) {
      return getDecorationFromCss(theme.customBg);
    }

    // 2. Theme Presets (Midnight, Navy, Emerald, Crimson)
    switch (theme.preset.toLowerCase()) {
      case 'navy':
        return const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0.0, -0.3),
            radius: 1.25,
            colors: [
              Color(0xFF1D4ED8), // Blue-700
              Color(0xFF1E293B), // Slate-800
              Color(0xFF0F172A), // Slate-900
              Color(0xFF020617), // Slate-950
            ],
            stops: [0.0, 0.4, 0.75, 1.0],
          ),
        );
      case 'emerald':
        return const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0.2, -0.3),
            radius: 1.25,
            colors: [
              Color(0xFF059669), // Emerald-600
              Color(0xFF065F46), // Emerald-800
              Color(0xFF022C22), // Emerald-950
              Color(0xFF01140E),
            ],
            stops: [0.0, 0.45, 0.8, 1.0],
          ),
        );
      case 'crimson':
        return const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0.0, -0.3),
            radius: 1.25,
            colors: [
              Color(0xFFBE123C), // Rose-700
              Color(0xFF881337), // Rose-900
              Color(0xFF4C0519), // Rose-950
              Color(0xFF020617),
            ],
            stops: [0.0, 0.45, 0.8, 1.0],
          ),
        );
      case 'transparent':
        return const BoxDecoration(color: Colors.transparent);
      case 'midnight':
      default:
        return const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0.0, -0.3),
            radius: 1.25,
            colors: [
              Color(0xFFD97706), // Amber-600 subtle top glow
              Color(0xFF1F2937), // Gray-800
              Color(0xFF111827), // Gray-900
              Color(0xFF030712), // Gray-950
              Colors.black,
            ],
            stops: [0.0, 0.3, 0.6, 0.85, 1.0],
          ),
        );
    }
  }

  static double getBaseFontSize(String sizeKey, {bool isPreview = false}) {
    final scale = isPreview ? 0.22 : 1.0;
    switch (sizeKey.toLowerCase()) {
      case 'large':
        return 42.0 * scale;
      case 'xlarge':
        return 54.0 * scale;
      case 'massive':
        return 88.0 * scale;
      case 'huge':
      default:
        return 68.0 * scale;
    }
  }

  static double getHeaderFontSize(String headerSizeKey, double baseSize, {bool isPreview = false}) {
    final scale = isPreview ? 0.22 : 1.0;
    switch (headerSizeKey.toLowerCase()) {
      case 'small':
        return 28.0 * scale;
      case 'medium':
        return 38.0 * scale;
      case 'large':
        return 52.0 * scale;
      case 'xlarge':
        return 66.0 * scale;
      case 'auto':
      default:
        return baseSize * 0.75;
    }
  }

  static TextStyle getTextStyle({
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
    required String fontFamily,
    double lineHeight = 1.35,
    bool isPreview = false,
  }) {
    final shadows = isPreview
        ? [
            Shadow(
              offset: const Offset(0, 1),
              blurRadius: 4.0,
              color: Colors.black.withAlpha(220),
            ),
          ]
        : [
            Shadow(
              offset: const Offset(0, 4),
              blurRadius: 16.0,
              color: Colors.black.withAlpha(230),
            ),
            Shadow(
              offset: const Offset(0, 2),
              blurRadius: 6.0,
              color: Colors.black.withAlpha(242),
            ),
          ];

    if (fontFamily.toLowerCase() == 'georgia' || fontFamily.toLowerCase() == 'serif') {
      return GoogleFonts.merriweather(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: lineHeight,
        shadows: shadows,
      );
    }

    return GoogleFonts.outfit(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: lineHeight,
      shadows: shadows,
    );
  }
}
