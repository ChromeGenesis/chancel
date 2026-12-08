import 'dart:collection';
import 'package:flutter/material.dart';
import '../../services/song_search_ranker.dart';

/// Renders text with search query terms highlighted cleanly.
///
/// Supports both full-phrase and multi-token matching with overlapping range merging.
class HighlightedText extends StatelessWidget {
  final String text;
  final String? query;
  final TextStyle? style;
  final TextStyle? highlightStyle;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign textAlign;

  const HighlightedText({
    super.key,
    required this.text,
    this.query,
    this.style,
    this.highlightStyle,
    this.maxLines,
    this.overflow,
    this.textAlign = TextAlign.start,
  });

  @override
  Widget build(BuildContext context) {
    final cleanQuery = query?.trim();
    if (cleanQuery == null || cleanQuery.isEmpty || text.isEmpty) {
      return Text(
        text,
        style: style,
        maxLines: maxLines,
        overflow: overflow,
        textAlign: textAlign,
      );
    }

    final spans = _buildSpans(text, cleanQuery, style, highlightStyle);

    return Text.rich(
      TextSpan(children: spans),
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
  }

  static final LinkedHashMap<String, List<TextSpan>> _spanCache =
      LinkedHashMap();

  // Hoisted out of _buildSpans: they were recompiled on every cache miss
  // (once per keystroke, per highlighted text widget).
  static final RegExp _nonWordChars = RegExp(r'[^a-zA-Z0-9\s]');
  static final RegExp _whitespaceRun = RegExp(r'\s+');

  /// Builds a monotonic character alignment map that maps every normalized character
  /// offset back to the exact code point offset in [source], safely preserving
  /// combining diacritics and contraction marks.
  static ({String normalized, List<int> normToSrc}) _buildNormMap(
    String source,
  ) {
    final normChars = StringBuffer();
    final normToSrc = <int>[];
    final len = source.length;

    for (int i = 0; i < len; i++) {
      final code = source.codeUnitAt(i);
      if (SongSearchRanker.isCombiningDiacritic(code)) {
        continue;
      }
      final char = source[i];
      if (char == '\u2019' || char == '\u2018' || char == '`') {
        normChars.write("'");
        normToSrc.add(i);
        continue;
      }
      final mapped = SongSearchRanker.mapDiacritic(char);
      if (mapped != null) {
        for (int m = 0; m < mapped.length; m++) {
          normChars.write(mapped[m].toLowerCase());
          normToSrc.add(i);
        }
      } else {
        normChars.write(char.toLowerCase());
        normToSrc.add(i);
      }
    }
    normToSrc.add(len);
    return (normalized: normChars.toString(), normToSrc: normToSrc);
  }

  static List<TextSpan> _buildSpans(
    String source,
    String query,
    TextStyle? defaultStyle,
    TextStyle? highlightStyle,
  ) {
    if (source.isEmpty) return const [];
    // (#96) Key on style *identity* (callers reuse cached OutfitStyle
    // instances) instead of style.hashCode — avoids hash collisions between
    // different styles collapsing onto the same cached spans.
    final cacheKey =
        '$source|$query|${identityHashCode(defaultStyle)}|'
        '${identityHashCode(highlightStyle)}';
    if (_spanCache.containsKey(cacheKey)) {
      final spans = _spanCache.remove(cacheKey)!;
      _spanCache[cacheKey] = spans;
      return spans;
    }

    final normMap = _buildNormMap(source);
    final lowerSource = normMap.normalized;
    final normToSrc = normMap.normToSrc;
    final lowerQuery = SongSearchRanker.normalizeDiacritics(
      query,
    ).toLowerCase().replaceAll("'", '');

    // Extract query terms (full query + individual words of length >= 2)
    final terms = <String>{};
    if (lowerQuery.isNotEmpty) {
      terms.add(lowerQuery);
    }
    final words = lowerQuery
        .replaceAll(_nonWordChars, ' ')
        .split(_whitespaceRun)
        .where((w) => w.length >= 2);
    terms.addAll(words);
    for (final w in words) {
      final syns = SongSearchRanker.getSynonyms(w);
      if (syns != null) {
        terms.addAll(syns);
      }
    }

    // Find all match ranges
    final List<({int start, int end})> rawRanges = [];
    final srcLen = source.length;

    for (final term in terms) {
      if (term.isEmpty) continue;

      // 1. Exact term match in normalized text
      int startIndex = 0;
      while (startIndex < lowerSource.length) {
        final index = lowerSource.indexOf(term, startIndex);
        if (index == -1) break;
        final rawEnd = index + term.length;

        final startClamped = normToSrc[index].clamp(0, srcLen);
        int endClamped = normToSrc[rawEnd].clamp(0, srcLen);
        while (endClamped < srcLen &&
            SongSearchRanker.isCombiningDiacritic(
              source.codeUnitAt(endClamped),
            )) {
          endClamped++;
        }

        if (endClamped > startClamped) {
          rawRanges.add((start: startClamped, end: endClamped));
        }
        startIndex = index + 1;
      }

      // 2. Contraction match (e.g. query "to" matching source "t'o")
      if (!lowerSource.contains(term) &&
          !term.contains("'") &&
          term.length >= 2) {
        final pattern = RegExp(r'\b' + term.split('').join(r"'?") + r'\b');
        for (final m in pattern.allMatches(lowerSource)) {
          final startClamped = normToSrc[m.start].clamp(0, srcLen);
          int endClamped = normToSrc[m.end].clamp(0, srcLen);
          while (endClamped < srcLen &&
              SongSearchRanker.isCombiningDiacritic(
                source.codeUnitAt(endClamped),
              )) {
            endClamped++;
          }
          if (endClamped > startClamped) {
            rawRanges.add((start: startClamped, end: endClamped));
          }
        }
      }
    }

    if (rawRanges.isEmpty) {
      final res = [TextSpan(text: source, style: defaultStyle)];
      _cacheSpans(cacheKey, res);
      return res;
    }

    // Sort by start position
    rawRanges.sort((a, b) {
      final cmp = a.start.compareTo(b.start);
      return cmp != 0 ? cmp : b.end.compareTo(a.end);
    });

    // Merge overlapping or adjacent ranges
    final List<({int start, int end})> mergedRanges = [];
    var current = rawRanges.first;
    for (int i = 1; i < rawRanges.length; i++) {
      final next = rawRanges[i];
      if (next.start <= current.end) {
        final newEnd = next.end > current.end ? next.end : current.end;
        current = (start: current.start, end: newEnd);
      } else {
        mergedRanges.add(current);
        current = next;
      }
    }
    mergedRanges.add(current);

    // Build spans from merged ranges
    final List<TextSpan> spans = [];
    int cursor = 0;

    for (final range in mergedRanges) {
      final start = range.start.clamp(0, srcLen);
      final end = range.end.clamp(0, srcLen);
      if (start > cursor) {
        spans.add(
          TextSpan(text: source.substring(cursor, start), style: defaultStyle),
        );
      }

      if (end > start) {
        spans.add(
          TextSpan(
            text: source.substring(start, end),
            style:
                highlightStyle ??
                (defaultStyle?.copyWith(
                      fontWeight: FontWeight.bold,
                      decoration: TextDecoration.underline,
                    ) ??
                    const TextStyle(fontWeight: FontWeight.bold)),
          ),
        );
        cursor = end;
      }
    }

    if (cursor < srcLen) {
      spans.add(TextSpan(text: source.substring(cursor), style: defaultStyle));
    }

    _cacheSpans(cacheKey, spans);
    return spans;
  }

  static void _cacheSpans(String key, List<TextSpan> spans) {
    // (#96) Capped at 256 entries (was 2000) — enough for one search pass,
    // several MB smaller in the worst case.
    if (_spanCache.length >= 256) {
      final evictCount = _spanCache.length ~/ 2;
      final keys = _spanCache.keys.take(evictCount).toList();
      for (final k in keys) {
        _spanCache.remove(k);
      }
    }
    _spanCache[key] = spans;
  }
}
