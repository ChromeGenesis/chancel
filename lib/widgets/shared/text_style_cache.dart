import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Centralized cache for frequently-used [TextStyle] objects.
///
/// Pre-warms base font families per [FontWeight] so that color, size, and
/// decoration updates are pure synchronous `.copyWith()` operations.
/// This completely eliminates GoogleFonts FOUT (Flash of Unstyled/Invisible Text)
/// where text/icons could disappear momentarily during button clicks or hover.
class OutfitStyle {
  OutfitStyle._();

  static final Map<FontWeight, TextStyle> _baseStyles = {
    FontWeight.w300: GoogleFonts.outfit(fontWeight: FontWeight.w300),
    FontWeight.w400: GoogleFonts.outfit(fontWeight: FontWeight.w400),
    FontWeight.w500: GoogleFonts.outfit(fontWeight: FontWeight.w500),
    FontWeight.w600: GoogleFonts.outfit(fontWeight: FontWeight.w600),
    FontWeight.w700: GoogleFonts.outfit(fontWeight: FontWeight.w700),
    FontWeight.w800: GoogleFonts.outfit(fontWeight: FontWeight.w800),
    FontWeight.w900: GoogleFonts.outfit(fontWeight: FontWeight.w900),
  };

  static final Map<String, TextStyle> _cache = {};

  /// Returns a cached Outfit TextStyle for the given parameters.
  static TextStyle get({
    required double fontSize,
    FontWeight fontWeight = FontWeight.w400,
    FontStyle? fontStyle,
    Color? color,
    Color? backgroundColor,
    double? height,
    double? letterSpacing,
    TextDecoration? decoration,
    List<Shadow>? shadows,
  }) {
    final key = _key(fontSize, fontWeight, fontStyle, color, backgroundColor, height, letterSpacing, decoration, shadows);
    final cached = _cache[key];
    if (cached != null) return cached;

    final base = _baseStyles[fontWeight] ?? GoogleFonts.outfit(fontWeight: fontWeight);
    final style = base.copyWith(
      fontSize: fontSize,
      fontStyle: fontStyle,
      color: color,
      backgroundColor: backgroundColor,
      height: height,
      letterSpacing: letterSpacing,
      decoration: decoration,
      shadows: shadows,
    );
    _cache[key] = style;
    return style;
  }

  /// Creates a cache key from the style parameters.
  static String _key(
    double fontSize,
    FontWeight fontWeight,
    FontStyle? fontStyle,
    Color? color,
    Color? backgroundColor,
    double? height,
    double? letterSpacing,
    TextDecoration? decoration,
    List<Shadow>? shadows,
  ) => _buildCacheKey(
    fontSize: fontSize,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
    color: color,
    backgroundColor: backgroundColor,
    height: height,
    letterSpacing: letterSpacing,
    decoration: decoration,
    shadows: shadows,
  );

  /// Clears the cache. Call when the theme/font changes (rare).
  static void clear() => _cache.clear();
}

/// Centralized cache for frequently-used Merriweather TextStyle objects.
class MerriweatherStyle {
  MerriweatherStyle._();

  static final Map<FontWeight, TextStyle> _baseStyles = {
    FontWeight.w300: GoogleFonts.merriweather(fontWeight: FontWeight.w300),
    FontWeight.w400: GoogleFonts.merriweather(fontWeight: FontWeight.w400),
    FontWeight.w700: GoogleFonts.merriweather(fontWeight: FontWeight.w700),
    FontWeight.w900: GoogleFonts.merriweather(fontWeight: FontWeight.w900),
  };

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
    final cached = _cache[key];
    if (cached != null) return cached;

    final base = _baseStyles[fontWeight] ?? GoogleFonts.merriweather(fontWeight: fontWeight);
    final style = base.copyWith(
      fontSize: fontSize,
      fontStyle: fontStyle,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      decoration: decoration,
      shadows: shadows,
    );
    _cache[key] = style;
    return style;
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
  ) => _buildCacheKey(
    fontSize: fontSize,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
    decoration: decoration,
    shadows: shadows,
  );

  static void clear() => _cache.clear();
}

/// Centralized cache for frequently-used Fira Code (monospaced) TextStyle objects.
class FiraCodeStyle {
  FiraCodeStyle._();

  static final Map<FontWeight, TextStyle> _baseStyles = {
    FontWeight.w400: GoogleFonts.firaCode(fontWeight: FontWeight.w400),
    FontWeight.w500: GoogleFonts.firaCode(fontWeight: FontWeight.w500),
    FontWeight.w600: GoogleFonts.firaCode(fontWeight: FontWeight.w600),
    FontWeight.w700: GoogleFonts.firaCode(fontWeight: FontWeight.w700),
  };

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
    final cached = _cache[key];
    if (cached != null) return cached;

    final base = _baseStyles[fontWeight] ?? GoogleFonts.firaCode(fontWeight: fontWeight);
    final style = base.copyWith(
      fontSize: fontSize,
      fontStyle: fontStyle,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      decoration: decoration,
      shadows: shadows,
    );
    _cache[key] = style;
    return style;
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
  ) => _buildCacheKey(
    fontSize: fontSize,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
    decoration: decoration,
    shadows: shadows,
  );

  static void clear() => _cache.clear();
}

/// Centralized cache for frequently-used Inter TextStyle objects (Ultra-clean, high-legibility sans).
class InterStyle {
  InterStyle._();

  static final Map<FontWeight, TextStyle> _baseStyles = {
    FontWeight.w300: GoogleFonts.inter(fontWeight: FontWeight.w300),
    FontWeight.w400: GoogleFonts.inter(fontWeight: FontWeight.w400),
    FontWeight.w500: GoogleFonts.inter(fontWeight: FontWeight.w500),
    FontWeight.w600: GoogleFonts.inter(fontWeight: FontWeight.w600),
    FontWeight.w700: GoogleFonts.inter(fontWeight: FontWeight.w700),
    FontWeight.w800: GoogleFonts.inter(fontWeight: FontWeight.w800),
    FontWeight.w900: GoogleFonts.inter(fontWeight: FontWeight.w900),
  };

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
    final cached = _cache[key];
    if (cached != null) return cached;

    final base = _baseStyles[fontWeight] ?? GoogleFonts.inter(fontWeight: fontWeight);
    final style = base.copyWith(
      fontSize: fontSize,
      fontStyle: fontStyle,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      decoration: decoration,
      shadows: shadows,
    );
    _cache[key] = style;
    return style;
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
  ) => _buildCacheKey(
    fontSize: fontSize,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
    decoration: decoration,
    shadows: shadows,
  );

  static void clear() => _cache.clear();
}

/// Centralized cache for frequently-used Roboto TextStyle objects (Industry benchmark high-readability sans).
class RobotoStyle {
  RobotoStyle._();

  static final Map<FontWeight, TextStyle> _baseStyles = {
    FontWeight.w300: GoogleFonts.roboto(fontWeight: FontWeight.w300),
    FontWeight.w400: GoogleFonts.roboto(fontWeight: FontWeight.w400),
    FontWeight.w500: GoogleFonts.roboto(fontWeight: FontWeight.w500),
    FontWeight.w700: GoogleFonts.roboto(fontWeight: FontWeight.w700),
    FontWeight.w900: GoogleFonts.roboto(fontWeight: FontWeight.w900),
  };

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
    final cached = _cache[key];
    if (cached != null) return cached;

    final base = _baseStyles[fontWeight] ?? GoogleFonts.roboto(fontWeight: fontWeight);
    final style = base.copyWith(
      fontSize: fontSize,
      fontStyle: fontStyle,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      decoration: decoration,
      shadows: shadows,
    );
    _cache[key] = style;
    return style;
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
  ) => _buildCacheKey(
    fontSize: fontSize,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
    decoration: decoration,
    shadows: shadows,
  );

  static void clear() => _cache.clear();
}

/// Centralized cache for frequently-used Montserrat TextStyle objects (Wide, open letterforms ideal for distance projection).
class MontserratStyle {
  MontserratStyle._();

  static final Map<FontWeight, TextStyle> _baseStyles = {
    FontWeight.w300: GoogleFonts.montserrat(fontWeight: FontWeight.w300),
    FontWeight.w400: GoogleFonts.montserrat(fontWeight: FontWeight.w400),
    FontWeight.w500: GoogleFonts.montserrat(fontWeight: FontWeight.w500),
    FontWeight.w600: GoogleFonts.montserrat(fontWeight: FontWeight.w600),
    FontWeight.w700: GoogleFonts.montserrat(fontWeight: FontWeight.w700),
    FontWeight.w800: GoogleFonts.montserrat(fontWeight: FontWeight.w800),
    FontWeight.w900: GoogleFonts.montserrat(fontWeight: FontWeight.w900),
  };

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
    final cached = _cache[key];
    if (cached != null) return cached;

    final base = _baseStyles[fontWeight] ?? GoogleFonts.montserrat(fontWeight: fontWeight);
    final style = base.copyWith(
      fontSize: fontSize,
      fontStyle: fontStyle,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      decoration: decoration,
      shadows: shadows,
    );
    _cache[key] = style;
    return style;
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
  ) => _buildCacheKey(
    fontSize: fontSize,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
    decoration: decoration,
    shadows: shadows,
  );

  static void clear() => _cache.clear();
}

/// Unified cache key generator for font style caches.
String _buildCacheKey({
  required double fontSize,
  required FontWeight fontWeight,
  FontStyle? fontStyle,
  Color? color,
  Color? backgroundColor,
  double? height,
  double? letterSpacing,
  TextDecoration? decoration,
  List<Shadow>? shadows,
}) {
  final buf = StringBuffer(fontSize.toStringAsFixed(1));
  buf.write(':');
  buf.write(fontWeight.value);
  if (fontStyle != null) {
    buf.write(':');
    buf.write(fontStyle.name);
  }
  if (color != null) {
    buf.write(':c');
    buf.write(color.toARGB32());
  }
  if (backgroundColor != null) {
    buf.write(':bg');
    buf.write(backgroundColor.toARGB32());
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
      buf.write(s.color.toARGB32());
      buf.write(s.blurRadius.toStringAsFixed(1));
    }
  }
  return buf.toString();
}
