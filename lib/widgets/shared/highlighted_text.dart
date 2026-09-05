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

    final lowerSource = SongSearchRanker.normalizeDiacritics(
      source,
    ).toLowerCase();
    final lowerQuery = SongSearchRanker.normalizeDiacritics(
      query,
    ).toLowerCase();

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

    // Find all match ranges
    final List<({int start, int end})> rawRanges = [];
    final srcLen = source.length;
    final normLen = lowerSource.length;

    final List<int>? normToSrc;
    if (srcLen != normLen) {
      normToSrc = [];
      for (int i = 0; i < srcLen; i++) {
        if (!SongSearchRanker.isCombiningDiacritic(source.codeUnitAt(i))) {
          normToSrc.add(i);
        }
      }
      normToSrc.add(srcLen);
    } else {
      normToSrc = null;
    }

    for (final term in terms) {
      if (term.isEmpty) continue;
      int startIndex = 0;
      while (startIndex < normLen) {
        final index = lowerSource.indexOf(term, startIndex);
        if (index == -1) break;
        final rawEnd = index + term.length;

        final int startClamped;
        final int endClamped;
        if (normToSrc != null) {
          final sIdx = index.clamp(0, normToSrc.length - 1);
          final eIdx = rawEnd.clamp(0, normToSrc.length - 1);
          startClamped = normToSrc[sIdx].clamp(0, srcLen);
          endClamped = normToSrc[eIdx].clamp(0, srcLen);
        } else {
          startClamped = index.clamp(0, srcLen);
          endClamped = rawEnd.clamp(0, srcLen);
        }

        if (endClamped > startClamped) {
          rawRanges.add((start: startClamped, end: endClamped));
        }
        startIndex = index + 1;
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
