import 'package:flutter/material.dart';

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

  static List<TextSpan> _buildSpans(
    String source,
    String query,
    TextStyle? defaultStyle,
    TextStyle? highlightStyle,
  ) {
    final lowerSource = source.toLowerCase();
    final lowerQuery = query.toLowerCase();

    // Extract query terms (full query + individual words of length >= 2)
    final terms = <String>{};
    if (lowerQuery.isNotEmpty) {
      terms.add(lowerQuery);
    }
    final words = lowerQuery
        .replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.length >= 2);
    terms.addAll(words);

    // Find all match ranges
    final List<({int start, int end})> rawRanges = [];
    for (final term in terms) {
      int startIndex = 0;
      while (startIndex < lowerSource.length) {
        final index = lowerSource.indexOf(term, startIndex);
        if (index == -1) break;
        rawRanges.add((start: index, end: index + term.length));
        startIndex = index + 1;
      }
    }

    if (rawRanges.isEmpty) {
      return [TextSpan(text: source, style: defaultStyle)];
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
      if (range.start > cursor) {
        spans.add(TextSpan(
          text: source.substring(cursor, range.start),
          style: defaultStyle,
        ));
      }

      spans.add(TextSpan(
        text: source.substring(range.start, range.end),
        style: highlightStyle ??
            (defaultStyle?.copyWith(
                  fontWeight: FontWeight.bold,
                  decoration: TextDecoration.underline,
                ) ??
                const TextStyle(fontWeight: FontWeight.bold)),
      ));

      cursor = range.end;
    }

    if (cursor < source.length) {
      spans.add(TextSpan(
        text: source.substring(cursor),
        style: defaultStyle,
      ));
    }

    return spans;
  }
}
