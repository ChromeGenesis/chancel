import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Centralized cache for frequently-used [TextStyle] objects.
///
///  creates a new TextStyle on every call, even when
/// the parameters are identical. This cache eliminates that overhead by storing
/// previously-created styles keyed by their parameters.
///
/// Usage:
///   style: OutfitStyle.get(fontSize: 12, fontWeight: FontWeight.w500, color: colors.textPrimary)
///
/// Follows the DEVELOPER_GUIDE SSOT principle — all Outfit font styles in the
/// operator UI should route through here instead of calling GoogleFonts directly.
class OutfitStyle {
  OutfitStyle._();

  static final Map<String, TextStyle> _cache = {};

  /// Returns a cached Outfit TextStyle for the given parameters.
  static TextStyle get({
    required double fontSize,
    FontWeight fontWeight = FontWeight.w400,
    FontStyle? fontStyle,
    Color? color,
    double? height,
    double? letterSpacing,
    TextDecoration? decoration,
    List<Shadow>? shadows,
  }) {
    final key = _key(fontSize, fontWeight, fontStyle, color, height, letterSpacing, decoration, shadows);
    return _cache.putIfAbsent(key, () => GoogleFonts.outfit(
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontStyle: fontStyle,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      decoration: decoration,
      shadows: shadows,
    ));
  }

  /// Creates a cache key from the style parameters.
  static String _key(
    double fontSize,
    FontWeight fontWeight,
    FontStyle? fontStyle,
    Color? color,
    double? height,
    double? letterSpacing,
    TextDecoration? decoration,
    List<Shadow>? shadows,
  ) {
    final buf = StringBuffer(fontSize.toStringAsFixed(1));
    buf.write(':');
    buf.write(fontWeight.value);
    if (fontStyle != null) {
      buf.write(':');
      buf.write(fontStyle.name);
    }
    if (color != null) {
      buf.write(':');
      buf.write(color.toARGB32().toRadixString(16));
    }
    if (height != null) {
      buf.write(':h');
      buf.write(height.toStringAsFixed(2));
    }
    if (letterSpacing != null) {
      buf.write(':ls');
      buf.write(letterSpacing.toStringAsFixed(2));
    }
    if (decoration != null) {
      buf.write(':dec');
      buf.write(decoration.hashCode);
    }
    if (shadows != null && shadows.isNotEmpty) {
      buf.write(':sh');
      for (final s in shadows) {
        buf.write(s.color.toARGB32().toRadixString(16));
        buf.write(s.blurRadius.toStringAsFixed(1));
      }
    }
    return buf.toString();
  }

  /// Clears the cache. Call when the theme/font changes (rare).
  static void clear() => _cache.clear();
}

/// Centralized cache for frequently-used Merriweather TextStyle objects.
class MerriweatherStyle {
  MerriweatherStyle._();

  static final Map<String, TextStyle> _cache = {};

  static TextStyle get({
    required double fontSize,
    FontWeight fontWeight = FontWeight.w400,
    FontStyle? fontStyle,
    Color? color,
    double? height,
    double? letterSpacing,
    TextDecoration? decoration,
    List<Shadow>? shadows,
  }) {
    final key = _key(fontSize, fontWeight, fontStyle, color, height, letterSpacing, decoration, shadows);
    return _cache.putIfAbsent(key, () => GoogleFonts.merriweather(
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontStyle: fontStyle,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      decoration: decoration,
      shadows: shadows,
    ));
  }

  static String _key(
    double fontSize,
    FontWeight fontWeight,
    FontStyle? fontStyle,
    Color? color,
    double? height,
    double? letterSpacing,
    TextDecoration? decoration,
    List<Shadow>? shadows,
  ) {
    final buf = StringBuffer(fontSize.toStringAsFixed(1));
    buf.write(':');
    buf.write(fontWeight.value);
    if (fontStyle != null) {
      buf.write(':');
      buf.write(fontStyle.name);
    }
    if (color != null) {
      buf.write(':');
      buf.write(color.toARGB32().toRadixString(16));
    }
    if (height != null) {
      buf.write(':h');
      buf.write(height.toStringAsFixed(2));
    }
    if (letterSpacing != null) {
      buf.write(':ls');
      buf.write(letterSpacing.toStringAsFixed(2));
    }
    if (decoration != null) {
      buf.write(':dec');
      buf.write(decoration.hashCode);
    }
    if (shadows != null && shadows.isNotEmpty) {
      buf.write(':sh');
      for (final s in shadows) {
        buf.write(s.color.toARGB32().toRadixString(16));
        buf.write(s.blurRadius.toStringAsFixed(1));
      }
    }
    return buf.toString();
  }

  static void clear() => _cache.clear();
}
