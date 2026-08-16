import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/models.dart';

class DisplayThemeRenderer {
  static BoxDecoration getBackgroundDecoration(DisplayState state, {bool isPreview = false}) {
    if (state.isBlack) {
      return const BoxDecoration(color: Colors.black);
    }

    final theme = state.theme;

    // 1. Custom Background (e.g. from Media Tab or custom gradient)
    if (theme.customBg.isNotEmpty) {
      final bg = theme.customBg.trim();
      if (bg.contains('#022c22') || bg.contains('16, 185, 129') || bg.contains('emerald')) {
        return const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0.4, -0.4),
            radius: 1.1,
            colors: [Color(0xFF065F46), Color(0xFF064E3B), Color(0xFF022C22), Color(0xFF01140E)],
          ),
        );
      } else if (bg.contains('#4c0519') || bg.contains('225, 29, 72') || bg.contains('rose')) {
        return const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0.0, -0.5),
            radius: 1.1,
            colors: [Color(0xFF881337), Color(0xFF4C0519), Color(0xFF1F040D), Color(0xFF020617)],
          ),
        );
      } else if (bg.contains('56, 189, 248') || bg.contains('#082f49') || bg.contains('blue')) {
        return const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0.0, -0.7),
            radius: 1.2,
            colors: [Color(0xFF0369A1), Color(0xFF082F49), Color(0xFF030712), Color(0xFF020617)],
          ),
        );
      } else if (bg.contains('217, 119, 6') || bg.contains('245, 158, 11') || bg.contains('amber')) {
        return const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0.0, -0.4),
            radius: 1.1,
            colors: [Color(0xFFB45309), Color(0xFF78350F), Color(0xFF0F172A), Color(0xFF020617)],
          ),
        );
      } else {
        return const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0F172A), Color(0xFF1E1B4B), Color(0xFF020617)],
          ),
        );
      }
    }

    // 2. Theme Presets (Midnight, Navy, Emerald, Crimson)
    switch (theme.preset.toLowerCase()) {
      case 'navy':
        return const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.1,
            colors: [Color(0xFF1E293B), Color(0xFF0F172A), Color(0xFF020617)],
          ),
        );
      case 'emerald':
        return const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0.2, -0.3),
            radius: 1.1,
            colors: [Color(0xFF065F46), Color(0xFF064E3B), Color(0xFF022C22), Color(0xFF01140E)],
          ),
        );
      case 'crimson':
        return const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0.0, -0.3),
            radius: 1.1,
            colors: [Color(0xFF881337), Color(0xFF4C0519), Color(0xFF1F040D), Color(0xFF020617)],
          ),
        );
      case 'transparent':
        return const BoxDecoration(color: Colors.transparent);
      case 'midnight':
      default:
        return const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.1,
            colors: [Color(0xFF1E293B), Color(0xFF0F172A), Color(0xFF020617), Colors.black],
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
