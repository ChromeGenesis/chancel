/// Song-related data models (SongItem, SongSection, ParsedLyricLine, LiveSongSlidePayload).
library;

import 'dart:convert';

class SongSection {
  final String name;
  final List<String> lines;

  const SongSection({required this.name, required this.lines});

  /// A line ending in " xN" (N >= 2) is a repetition multiplier: the singer
  /// repeats that line N times. Stored compressed in the DB, expanded at
  /// render time so slides/projector show the real repeated lines.
  static final RegExp _multiplier = RegExp(r'^(.*?)\s+x(\d+)\s*$');

  /// Expands "line x4" -> four copies of "line". Lines without a multiplier
  /// pass through unchanged. SSOT for how the xN notation renders.
  static List<String> expandLines(List<String> lines) {
    final out = <String>[];
    for (final line in lines) {
      final m = _multiplier.firstMatch(line.trim());
      if (m != null) {
        final n = int.tryParse(m.group(2)!);
        if (n != null && n >= 2 && m.group(1)!.trim().isNotEmpty) {
          out.addAll(List.filled(n, m.group(1)!.trim()));
          continue;
        }
      }
      out.add(line);
    }
    return out;
  }

  /// Lines as displayed/projected — with multipliers expanded.
  List<String> get renderedLines => expandLines(lines);

  /// Collapses consecutive duplicate lines into (line, count) runs for
  /// compact display (detail cards, previews, projector badges). Storage
  /// and projection sing-order keep the expanded lines; only the view
  /// folds repeats, so a 6x vamp renders as one row with a ×6 badge.
  static List<({String line, int count})> collapseRuns(
    List<String> lines,
  ) {
    final runs = <({String line, int count})>[];
    for (final line in lines) {
      if (runs.isNotEmpty && runs.last.line == line) {
        runs[runs.length - 1] = (line: line, count: runs.last.count + 1);
      } else {
        runs.add((line: line, count: 1));
      }
    }
    return runs;
  }

  Map<String, dynamic> toJson() => {'name': name, 'lines': lines};

  factory SongSection.fromJson(Map<String, dynamic> json) => SongSection(
    name: (json['name'] ?? json['label'] ?? '').toString(),
    lines:
        (json['lines'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
        [],
  );
}

/// Structured representation of a single song lyric line with optional translation.
class ParsedLyricLine {
  final String original;
  final String primary;
  final String? translation;

  const ParsedLyricLine({
    required this.original,
    required this.primary,
    this.translation,
  });

  bool get hasTranslation => translation != null && translation!.isNotEmpty;

  // Compiled once — parse() runs per lyric line in search tiles, preview
  // grids, and the editor (hundreds of times per frame).
  static final RegExp _trailingParen =
      RegExp(r'^(.*?)\s*\(([^)]+)\)\s*$');
  static final RegExp _trailingBracket =
      RegExp(r'^(.*?)\s*\[([^\]]+)\]\s*$');

  static ParsedLyricLine parse(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      return const ParsedLyricLine(original: '', primary: '');
    }

    // Pattern 1: Slashes "Original // Translation"
    if (trimmed.contains('//')) {
      final parts = trimmed.split('//');
      final p = parts[0].trim();
      final t = parts.sublist(1).join('//').trim();
      if (p.isNotEmpty && t.isNotEmpty) {
        return ParsedLyricLine(original: trimmed, primary: p, translation: t);
      }
    }

    // Pattern 2: Trailing parentheses: "Obata obie okwu m (When God arrives...)"
    final parenMatch = _trailingParen.firstMatch(trimmed);
    if (parenMatch != null) {
      final p = (parenMatch.group(1) ?? '').trim();
      final t = (parenMatch.group(2) ?? '').trim();
      if (p.isNotEmpty && t.isNotEmpty) {
        return ParsedLyricLine(original: trimmed, primary: p, translation: t);
      }
    }

    // Pattern 3: Trailing square brackets (not a header): "Obata obie okwu m [When God arrives...]"
    final bracketMatch = _trailingBracket.firstMatch(trimmed);
    if (bracketMatch != null) {
      final p = (bracketMatch.group(1) ?? '').trim();
      final t = (bracketMatch.group(2) ?? '').trim();
      if (p.isNotEmpty && t.isNotEmpty) {
        return ParsedLyricLine(original: trimmed, primary: p, translation: t);
      }
    }

    return ParsedLyricLine(original: trimmed, primary: trimmed);
  }
}

class SongItem {
  final String id;
  final String title;
  final String artist;
  final String key;
  final String ccli;
  final String category;
  final List<SongSection> sections;

  const SongItem({
    required this.id,
    required this.title,
    required this.artist,
    this.key = 'C',
    this.ccli = '',
    this.category = 'Worship',
    required this.sections,
  });

  /// Builds a SongItem from a `songs` / `custom_songs` database row. SSOT for
  /// the row→model mapping used by SongEngine, its search worker, and
  /// AppDatabase — add new columns here, not at each query site.
  factory SongItem.fromDbRow(
    Map<dynamic, dynamic> row, {
    String keyColumn = 'key',
    String? artistFallback,
    String categoryFallback = 'Worship',
  }) {
    return SongItem(
      id: row['id'] as String,
      title: row['title'] as String,
      // Callers that historically required a non-null artist keep that
      // strict cast when no fallback is given.
      artist: artistFallback != null
          ? (row['artist'] as String? ?? artistFallback)
          : row['artist'] as String,
      key: row[keyColumn] as String? ?? 'C',
      ccli: row['ccli'] as String? ?? '',
      category: row['category'] as String? ?? categoryFallback,
      sections: (json.decode(row['sections_json'] as String) as List<dynamic>)
          .map((e) => SongSection.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'key': key,
    'ccli': ccli,
    'category': category,
    'sections': sections.map((s) => s.toJson()).toList(),
  };

  factory SongItem.fromJson(Map<String, dynamic> json) => SongItem(
    id: json['id'] ?? '',
    title: json['title'] ?? '',
    artist: json['artist'] ?? '',
    key: json['key'] ?? 'C',
    ccli: json['ccli'] ?? '',
    category: json['category'] ?? 'Worship',
    sections:
        (json['sections'] as List<dynamic>?)
            ?.map((e) => SongSection.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [],
  );

  /// Wire format used by the search worker isolate: the raw sections JSON
  /// string crosses the SendPort instead of parsed section lists (roughly
  /// half the copy volume per keystroke), decoded once on receipt.
  factory SongItem.fromSearchWire(Map<String, dynamic> json) {
    final rawSections = json['sections_json'] as String?;
    return SongItem(
      id: json['id'] ?? '',
      title: json['title'] ?? '',
      artist: json['artist'] ?? '',
      key: json['key'] ?? 'C',
      ccli: json['ccli'] ?? '',
      category: json['category'] ?? 'Worship',
      sections: rawSections != null
          ? (jsonDecode(rawSections) as List<dynamic>)
                .map((e) => SongSection.fromJson(e as Map<String, dynamic>))
                .toList()
          : ((json['sections'] as List<dynamic>?)
                    ?.map((e) => SongSection.fromJson(e as Map<String, dynamic>))
                    .toList() ??
                const []),
    );
  }
}

class LiveSongSlidePayload {
  final String songId;
  final String songTitle;
  final String songArtist;
  final String sectionName;
  final List<String> lines;
  final int slideIndex;
  final int totalSlides;

  LiveSongSlidePayload({
    required this.songId,
    required this.songTitle,
    required this.songArtist,
    required this.sectionName,
    required this.lines,
    required this.slideIndex,
    required this.totalSlides,
  });

  Map<String, dynamic> toJson() => {
    'songId': songId,
    'songTitle': songTitle,
    'songArtist': songArtist,
    'sectionName': sectionName,
    'lines': lines,
    'slideIndex': slideIndex,
    'totalSlides': totalSlides,
  };

  factory LiveSongSlidePayload.fromJson(Map<String, dynamic> json) =>
      LiveSongSlidePayload(
        songId: json['songId'] ?? '',
        songTitle: json['songTitle'] ?? '',
        songArtist: json['songArtist'] ?? '',
        sectionName: json['sectionName'] ?? '',
        lines:
            (json['lines'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            [],
        slideIndex: json['slideIndex'] ?? 0,
        totalSlides: json['totalSlides'] ?? 1,
      );

  /// Builds the payload for one slide (a section) of [song]. SSOT for every
  /// site that projects a song slide (library double-tap, keyboard
  /// advance/Enter, monitor decks, cue firing) so `slideIndex` keeps its
  /// single meaning — the SECTION index within `song.sections` — and
  /// `totalSlides` is always `sections.length`. Two call sites used to count
  /// lyric LINES instead, so the projector's `3/52` pager jumped to `4/7` on
  /// the first arrow-key advance of a cued song.
  factory LiveSongSlidePayload.fromSection(
    SongItem song,
    SongSection section,
    int sectionIndex,
  ) {
    return LiveSongSlidePayload(
      songId: song.id,
      songTitle: song.title,
      songArtist: song.artist,
      sectionName: section.name,
      lines: section.renderedLines,
      slideIndex: sectionIndex,
      totalSlides: song.sections.length,
    );
  }
}
