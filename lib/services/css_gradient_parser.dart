import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'logger.dart';

/// Strongly-typed color stop record from CSS gradients.
class _ColorStopsResult {
  final List<Color> colors;
  final List<double> stops;

  const _ColorStopsResult({required this.colors, required this.stops});
}

/// Robust, deterministic CSS Gradient & Color Parser for Flutter Sanctuary displays.
class CssGradientParser {
  static final Map<String, BoxDecoration> _cache = {};

  /// Parses any CSS background, radial-gradient, linear-gradient, or hex/rgb color with result caching.
  static BoxDecoration parse(String css, {BoxDecoration? fallback}) {
    final trimmed = css.trim();
    if (trimmed.isEmpty) {
      return fallback ?? const BoxDecoration(color: Colors.black);
    }
    if (trimmed.toLowerCase() == 'transparent') {
      return const BoxDecoration(color: Colors.transparent);
    }

    final cached = _cache[trimmed];
    if (cached != null) return cached;

    final parsed = _parseInternal(trimmed, fallback: fallback);
    if (_cache.length < 500) {
      _cache[trimmed] = parsed;
    }
    return parsed;
  }

  static BoxDecoration _parseInternal(String trimmed, {BoxDecoration? fallback}) {
    // 1. Direct solid color (hex, rgb, rgba)
    final solidColor = tryParseColor(trimmed);
    if (solidColor != null) {
      return BoxDecoration(color: solidColor);
    }

    // 2. Parse gradient expressions (handles radial and linear)
    final gradient = _parseGradient(trimmed);
    if (gradient != null) {
      return BoxDecoration(gradient: gradient);
    }

    return fallback ??
        const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0A0A0A), Color(0xFF000000)],
          ),
        );
  }

  /// Clears the parsed gradient cache.
  static void clearCache() => _cache.clear();

  static Gradient? _parseGradient(String css) {
    try {
      // Find radial-gradient or linear-gradient
      final radialMatch = RegExp(
        r'radial-gradient\((.+)\)',
        caseSensitive: false,
      ).firstMatch(css);
      final linearMatch = RegExp(
        r'linear-gradient\((.+)\)',
        caseSensitive: false,
      ).firstMatch(css);

      if (radialMatch != null) {
        return _parseRadial(radialMatch.group(1)!);
      } else if (linearMatch != null) {
        return _parseLinear(linearMatch.group(1)!);
      }
    } catch (e) {
      Logger.error('CssGradientParser parse error: $e');
    }
    return null;
  }

  static RadialGradient? _parseRadial(String innerContent) {
    final parts = _splitArguments(innerContent);
    if (parts.isEmpty) return null;

    Alignment center = Alignment.center;
    int colorStartIndex = 0;

    // Check if the first argument defines position/geometry
    final first = parts.first.trim().toLowerCase();
    if (first.contains('at ') ||
        first.contains('circle') ||
        first.contains('ellipse')) {
      center = _parseRadialCenter(first);
      colorStartIndex = 1;
    }

    final colorStops = _parseColorStops(parts.sublist(colorStartIndex));
    if (colorStops.colors.length < 2) {
      if (colorStops.colors.length == 1) {
        return RadialGradient(
          center: center,
          radius: 1.25,
          colors: [colorStops.colors.first, const Color(0xFF000000)],
        );
      }
      return null;
    }

    return RadialGradient(
      center: center,
      radius: 1.25,
      colors: colorStops.colors,
      stops: colorStops.stops.length == colorStops.colors.length
          ? colorStops.stops
          : null,
    );
  }

  static LinearGradient? _parseLinear(String innerContent) {
    final parts = _splitArguments(innerContent);
    if (parts.isEmpty) return null;

    Alignment begin = Alignment.topCenter;
    Alignment end = Alignment.bottomCenter;
    int colorStartIndex = 0;

    final first = parts.first.trim().toLowerCase();
    if (first.contains('deg') || first.startsWith('to ')) {
      final direction = _parseLinearDirection(first);
      begin = direction.$1;
      end = direction.$2;
      colorStartIndex = 1;
    }

    final colorStops = _parseColorStops(parts.sublist(colorStartIndex));
    if (colorStops.colors.length < 2) {
      if (colorStops.colors.length == 1) {
        return LinearGradient(
          begin: begin,
          end: end,
          colors: [colorStops.colors.first, const Color(0xFF000000)],
        );
      }
      return null;
    }

    return LinearGradient(
      begin: begin,
      end: end,
      colors: colorStops.colors,
      stops: colorStops.stops.length == colorStops.colors.length
          ? colorStops.stops
          : null,
    );
  }

  static Alignment _parseRadialCenter(String pos) {
    if (pos.contains('top right')) return const Alignment(0.8, -0.8);
    if (pos.contains('top left')) return const Alignment(-0.8, -0.8);
    if (pos.contains('bottom right')) return const Alignment(0.8, 0.8);
    if (pos.contains('bottom left')) return const Alignment(-0.8, 0.8);
    if (pos.contains('top')) return const Alignment(0.0, -0.7);
    if (pos.contains('bottom')) return const Alignment(0.0, 0.7);
    if (pos.contains('left')) return const Alignment(-0.7, 0.0);
    if (pos.contains('right')) return const Alignment(0.7, 0.0);

    // Parse percentage coordinate e.g. "at 50% 30%"
    final match = RegExp(r'at\s+(\d+)%\s+(\d+)%').firstMatch(pos);
    if (match != null) {
      final xPct = double.tryParse(match.group(1)!) ?? 50.0;
      final yPct = double.tryParse(match.group(2)!) ?? 50.0;
      final alignX = (xPct / 50.0) - 1.0;
      final alignY = (yPct / 50.0) - 1.0;
      return Alignment(alignX, alignY);
    }

    return Alignment.center;
  }

  static (Alignment, Alignment) _parseLinearDirection(String dir) {
    if (dir.contains('to right')) {
      return (Alignment.centerLeft, Alignment.centerRight);
    }
    if (dir.contains('to left')) {
      return (Alignment.centerRight, Alignment.centerLeft);
    }
    if (dir.contains('to bottom right')) {
      return (Alignment.topLeft, Alignment.bottomRight);
    }
    if (dir.contains('to bottom left')) {
      return (Alignment.topRight, Alignment.bottomLeft);
    }
    if (dir.contains('to top right')) {
      return (Alignment.bottomLeft, Alignment.topRight);
    }
    if (dir.contains('to top left')) {
      return (Alignment.bottomRight, Alignment.topLeft);
    }
    if (dir.contains('to top')) {
      return (Alignment.bottomCenter, Alignment.topCenter);
    }
    if (dir.contains('to bottom')) {
      return (Alignment.topCenter, Alignment.bottomCenter);
    }

    // Degree matching
    final degMatch = RegExp(r'(\d+)deg').firstMatch(dir);
    if (degMatch != null) {
      final deg = double.tryParse(degMatch.group(1)!) ?? 180.0;
      final rad = (deg - 90) * (math.pi / 180.0);
      final x = math.cos(rad);
      final y = math.sin(rad);
      return (Alignment(-x, -y), Alignment(x, y));
    }

    return (Alignment.topLeft, Alignment.bottomRight);
  }

  static _ColorStopsResult _parseColorStops(List<String> rawStops) {
    final colors = <Color>[];
    final stops = <double>[];

    for (final raw in rawStops) {
      final item = raw.trim();
      if (item.isEmpty) continue;

      // Extract trailing percentage stop if present e.g. "#0f172a 60%" or "rgba(0,0,0,0.5) 100%"
      final pctMatch = RegExp(r'\s+(\d+(?:\.\d+)?)%$').firstMatch(item);
      double? stopValue;
      String colorStr = item;

      if (pctMatch != null) {
        final pctNum = double.tryParse(pctMatch.group(1)!);
        if (pctNum != null) {
          stopValue = (pctNum / 100.0).clamp(0.0, 1.0);
        }
        colorStr = item.substring(0, pctMatch.start).trim();
      }

      final color = tryParseColor(colorStr);
      if (color != null) {
        colors.add(color);
        if (stopValue != null) {
          stops.add(stopValue);
        }
      }
    }

    return _ColorStopsResult(colors: colors, stops: stops);
  }

  static List<String> _splitArguments(String content) {
    final result = <String>[];
    var depth = 0;
    var current = StringBuffer();

    for (var i = 0; i < content.length; i++) {
      final char = content[i];
      if (char == '(') {
        depth++;
        current.write(char);
      } else if (char == ')') {
        depth--;
        current.write(char);
      } else if (char == ',' && depth == 0) {
        result.add(current.toString().trim());
        current = StringBuffer();
      } else {
        current.write(char);
      }
    }

    if (current.isNotEmpty) {
      result.add(current.toString().trim());
    }

    return result;
  }

  /// Parses hex (`#FFF`, `#FFFFFF`, `#AARRGGBB`, `#RRGGBBAA`), rgb/rgba, or named colors.
  static Color? tryParseColor(String str) {
    final s = str.trim().toLowerCase();

    // 1. Named colors
    if (s == 'black') return Colors.black;
    if (s == 'white') return Colors.white;
    if (s == 'transparent') return Colors.transparent;

    // 2. Hex color
    if (s.startsWith('#')) {
      final hex = s.substring(1);
      if (hex.length == 3) {
        final r = int.parse('${hex[0]}${hex[0]}', radix: 16);
        final g = int.parse('${hex[1]}${hex[1]}', radix: 16);
        final b = int.parse('${hex[2]}${hex[2]}', radix: 16);
        return Color.fromARGB(255, r, g, b);
      } else if (hex.length == 6) {
        final val = int.tryParse('FF$hex', radix: 16);
        if (val != null) return Color(val);
      } else if (hex.length == 8) {
        final val = int.tryParse(hex, radix: 16);
        if (val != null) return Color(val);
      }
    }

    // 3. rgba(r, g, b, a)
    final rgbaMatch = RegExp(
      r'rgba\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*([\d.]+)\s*\)',
    ).firstMatch(s);
    if (rgbaMatch != null) {
      final r = int.tryParse(rgbaMatch.group(1)!) ?? 0;
      final g = int.tryParse(rgbaMatch.group(2)!) ?? 0;
      final b = int.tryParse(rgbaMatch.group(3)!) ?? 0;
      final a = double.tryParse(rgbaMatch.group(4)!) ?? 1.0;
      final alphaInt = (a * 255).round().clamp(0, 255);
      return Color.fromARGB(alphaInt, r, g, b);
    }

    // 4. rgb(r, g, b)
    final rgbMatch = RegExp(
      r'rgb\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)',
    ).firstMatch(s);
    if (rgbMatch != null) {
      final r = int.tryParse(rgbMatch.group(1)!) ?? 0;
      final g = int.tryParse(rgbMatch.group(2)!) ?? 0;
      final b = int.tryParse(rgbMatch.group(3)!) ?? 0;
      return Color.fromARGB(255, r, g, b);
    }

    return null;
  }
}
