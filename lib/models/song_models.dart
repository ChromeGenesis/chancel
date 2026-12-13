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
  static List<({String line, int count})> collapseRuns(List<String> lines) {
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

/// A lyric line that names a section, either as `[Verse 1]` or as a bare
/// `Chorus:`/`Verse 2` line. Shared by the song editor and the extension
/// cache, which turns lyric-only entries into selectable songs.
final RegExp lyricSectionHeaderPattern = RegExp(
  r'^(?:\[([^\]]+)\]|(verse\s*\d*|chorus\s*\d*|bridge\s*\d*|pre-?chorus\s*\d*|outro|tag|intro|ending|hook|interlude)\s*:?)$',
  caseSensitive: false,
);

/// Title-cases a raw section header (`chorus 1` → `Chorus 1`).
String formatSectionTitle(String raw) {
  final cleaned = raw.replaceAll(RegExp(r'[\[\]:]'), '').trim();
  if (cleaned.isEmpty) return 'Verse';
  return cleaned
      .split(' ')
      .map((word) {
        if (word.isEmpty) return '';
        return word[0].toUpperCase() + word.substring(1);
      })
      .join(' ');
}

/// Splits plain lyric text into sections. Used wherever lyrics arrive as text
/// rather than as structured JSON: pasted lyrics, the New Song screen, and
/// lyrics extensions. An unlabelled block becomes `Verse N`; text with no
/// headers at all becomes a single `Verse 1`.
List<SongSection> parseLyricsIntoSections(String lyrics) {
  final rawLines = lyrics.split('\n');
  final List<SongSection> sections = [];
  int autoVerseIndex = 1;
  String? explicitHeader;
  List<String> currentLines = [];

  void flushSection() {
    if (currentLines.isEmpty) return;
    final name = explicitHeader ?? 'Verse $autoVerseIndex';
    if (explicitHeader == null) {
      autoVerseIndex++;
    }
    sections.add(SongSection(name: name, lines: List.from(currentLines)));
    currentLines.clear();
    explicitHeader = null;
  }

  for (var line in rawLines) {
    final trimmed = line.trim();

    if (trimmed.isEmpty) {
      if (currentLines.isNotEmpty) {
        flushSection();
      }
      continue;
    }

    final headerMatch = lyricSectionHeaderPattern.firstMatch(trimmed);
    if (headerMatch != null) {
      flushSection();
      final rawName = headerMatch.group(1) ?? headerMatch.group(2) ?? trimmed;
      explicitHeader = formatSectionTitle(rawName);
      if (explicitHeader!.toLowerCase().startsWith('verse')) {
        final numMatch = RegExp(r'\d+').firstMatch(explicitHeader!);
        if (numMatch != null) {
          autoVerseIndex =
              (int.tryParse(numMatch.group(0)!) ?? autoVerseIndex) + 1;
        }
      }
    } else {
      currentLines.add(trimmed);
    }
  }

  flushSection();

  return sections.isEmpty
      ? [
          SongSection(
            name: 'Verse 1',
            lines: lyrics.trim().isEmpty ? [] : [lyrics.trim()],
          ),
        ]
      : sections;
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
  static final RegExp _trailingParen = RegExp(r'^(.*?)\s*\(([^)]+)\)\s*$');
  static final RegExp _trailingBracket = RegExp(r'^(.*?)\s*\[([^\]]+)\]\s*$');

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

  /// SSOT for the compact `sections_json` payload written to SQLite.
  /// Persistence paths use this instead of re-encoding sections by hand.
  String get sectionsJson =>
      json.encode(sections.map((section) => section.toJson()).toList());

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
                    ?.map(
                      (e) => SongSection.fromJson(e as Map<String, dynamic>),
                    )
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

  /// Index of the owning section within `song.sections`. A long section
  /// paginates into several slides, so `slideIndex` alone no longer
  /// identifies the section — highlight/compare logic uses this instead.
  final int sectionIndex;

  /// 0-based position of this slide within its section, and the section's
  /// total slide count. Single-slide sections report 0 and 1.
  final int partIndex;
  final int partCount;

  LiveSongSlidePayload({
    required this.songId,
    required this.songTitle,
    required this.songArtist,
    required this.sectionName,
    required this.lines,
    required this.slideIndex,
    required this.totalSlides,
    this.sectionIndex = 0,
    this.partIndex = 0,
    this.partCount = 1,
  });

  /// Header text for projection: the section name, marked as a continuation
  /// when the section paginated into sub-slides.
  ///
  /// The old `"$sectionName ${partIndex + 1}/$partCount"` collided with the
  /// slide counter rendered beside it: "Verse 1", its part number and the
  /// song's "1/2" all ran together into "VERSE 11/2" on the projector, which
  /// the congregation reads as a typo. The audience-facing header now says
  /// "(cont.)" in words; which part of which section is on screen is the
  /// operator's business and lives on the sub-slide chips.
  String get displaySectionName =>
      partCount > 1 && partIndex > 0 ? '$sectionName (cont.)' : sectionName;

  Map<String, dynamic> toJson() => {
    'songId': songId,
    'songTitle': songTitle,
    'songArtist': songArtist,
    'sectionName': sectionName,
    'lines': lines,
    'slideIndex': slideIndex,
    'totalSlides': totalSlides,
    'sectionIndex': sectionIndex,
    'partIndex': partIndex,
    'partCount': partCount,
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
        sectionIndex: json['sectionIndex'] ?? 0,
        partIndex: json['partIndex'] ?? 0,
        partCount: json['partCount'] ?? 1,
      );

  /// SSOT: paginates every section of [song] into projectable slides.
  /// Sections with at most [maxLinesPerSlide] lyric rows stay a single
  /// slide (zero behavior change); longer ones split into consecutive
  /// sub-slides so the projector never has to shrink a 9-line chorus to
  /// an unreadable size. Chunking runs on collapsed repeat runs — the
  /// same rows the projector renders — so a 6x vamp stays one row with
  /// its ×6 badge instead of being torn across two slides. Each slide's
  /// `lines` stay expanded (sing-order invariant); `slideIndex` /
  /// `totalSlides` are flat positions across the whole song.
  ///
  /// Orphan rule ([_chunkRuns]): a split never strands exactly ONE row on a
  /// trailing slide — that row is pulled back into the previous slide of the
  /// same section instead. A half-empty sheet that an operator will scroll
  /// past is worse than one row over the cap.
  static List<LiveSongSlidePayload> slidesForSong(
    SongItem song, {
    required int maxLinesPerSlide,
    SongArrangement? arrangement,
  }) {
    final cap = maxLinesPerSlide.clamp(1, 12);
    // A saved arrangement only reorders / repeats references to canonical
    // sections; the stored lyrics are never mutated.
    final order = <({int index, int repeats})>[];
    if (arrangement == null) {
      for (var i = 0; i < song.sections.length; i++) {
        order.add((index: i, repeats: 1));
      }
    } else {
      for (final entry in arrangement.entries) {
        if (entry.hidden) continue;
        if (entry.sectionIndex < 0 ||
            entry.sectionIndex >= song.sections.length) {
          continue;
        }
        for (var repeat = 0; repeat < entry.repeats; repeat++) {
          order.add((index: entry.sectionIndex, repeats: 1));
        }
      }
    }

    // First pass: chunk each section independently so part boundaries
    // never cross a section edge.
    final parts = <_SectionPart>[];
    for (final step in order) {
      final section = song.sections[step.index];
      final runs = SongSection.collapseRuns(section.renderedLines);
      if (runs.isEmpty) {
        parts.add(_SectionPart(section, step.index, const []));
        continue;
      }
      for (final chunk in _chunkRuns(runs, cap)) {
        final partLines = <String>[];
        for (final run in chunk) {
          partLines.addAll(List.filled(run.count, run.line));
        }
        parts.add(_SectionPart(section, step.index, partLines));
      }
    }
    // Part counts per section, for the "CHORUS 1/3" continuation labels.
    final counts = <int, int>{};
    for (final part in parts) {
      counts[part.sectionIndex] = (counts[part.sectionIndex] ?? 0) + 1;
    }
    final seen = <int, int>{};
    final total = parts.length;
    final slides = <LiveSongSlidePayload>[];
    for (var i = 0; i < parts.length; i++) {
      final part = parts[i];
      final partIndex = seen[part.sectionIndex] ?? 0;
      seen[part.sectionIndex] = partIndex + 1;
      slides.add(
        LiveSongSlidePayload(
          songId: song.id,
          songTitle: song.title,
          songArtist: song.artist,
          sectionName: part.section.name,
          lines: part.lines,
          slideIndex: i,
          totalSlides: total,
          sectionIndex: part.sectionIndex,
          partIndex: partIndex,
          partCount: counts[part.sectionIndex] ?? 1,
        ),
      );
    }
    return slides;
  }

  /// SSOT: the sub-slides of one section (first element = what
  /// [fromSection] projects). Empty when [sectionIndex] is out of range.
  static List<LiveSongSlidePayload> slidesForSection(
    SongItem song,
    int sectionIndex, {
    required int maxLinesPerSlide,
  }) => slidesForSong(
    song,
    maxLinesPerSlide: maxLinesPerSlide,
  ).where((s) => s.sectionIndex == sectionIndex).toList();

  /// Builds the payload for the FIRST slide of one section of [song].
  /// SSOT entry point for every site that projects a song section
  /// (library double-tap, keyboard advance/Enter, monitor decks, cue
  /// firing) so `slideIndex` keeps its single meaning — the FLAT slide
  /// position within `slidesForSong` — and `totalSlides` is the flat
  /// slide count. Two call sites once counted lyric LINES instead, so
  /// the projector's `3/52` pager jumped to `4/7` on the first
  /// arrow-key advance of a cued song; keep every site on this factory
  /// (or [slidesForSection]) so the pager cannot drift again.
  factory LiveSongSlidePayload.fromSection(
    SongItem song,
    SongSection section,
    int sectionIndex, {
    int maxLinesPerSlide = LiveSongSlidePayload.defaultMaxLinesPerSlide,
  }) {
    final slides = slidesForSection(
      song,
      sectionIndex,
      maxLinesPerSlide: maxLinesPerSlide,
    );
    if (slides.isNotEmpty) return slides.first;
    // Out-of-range section: fall back to a whole-section payload so a
    // stale index still projects something instead of crashing.
    return LiveSongSlidePayload(
      songId: song.id,
      songTitle: song.title,
      songArtist: song.artist,
      sectionName: section.name,
      lines: section.renderedLines,
      slideIndex: sectionIndex,
      totalSlides: song.sections.length,
      sectionIndex: sectionIndex,
    );
  }

  /// Default cap for [slidesForSong]/[slidesForSection]: at most this many
  /// lyric rows per slide before a section paginates. The operator-facing
  /// "Lines Per Slide" theme setting overrides it everywhere —
  /// [DisplayThemeConfig.slideLines] defaults to this constant, so the two
  /// can never drift.
  static const int defaultMaxLinesPerSlide = 5;

  /// Splits one section's collapsed rows into slide chunks of at most [cap]
  /// rows, applying the orphan rule: when the last chunk would hold a single
  /// row on its own, that row joins the previous chunk instead
  /// ("5 + 1" becomes one 6-row slide, not a 5-row slide plus a stray line).
  /// The overflow is at most one row, so a slide never grows past `cap + 1`
  /// and a long section still paginates rather than collapsing into one
  /// unreadable sheet.
  static List<List<({String line, int count})>> _chunkRuns(
    List<({String line, int count})> runs,
    int cap,
  ) {
    final chunks = <List<({String line, int count})>>[];
    for (var i = 0; i < runs.length; i += cap) {
      chunks.add(runs.sublist(i, (i + cap).clamp(0, runs.length)));
    }
    if (chunks.length > 1 && chunks.last.length == 1) {
      final orphan = chunks.removeLast();
      final previous = chunks.removeLast();
      chunks.add([...previous, ...orphan]);
    }
    return chunks;
  }
}

/// One paginated chunk of a section: the owning section, its index, and
/// the chunk's expanded lyric lines (sing-order invariant — repeats stay
/// expanded in `lines`; the projector collapses them for display).
class _SectionPart {
  final SongSection section;
  final int sectionIndex;
  final List<String> lines;

  const _SectionPart(this.section, this.sectionIndex, this.lines);
}

/// One step of a saved song arrangement.
///
/// References a canonical section by index; the lyrics themselves are never
/// edited. Hidden steps stay in the order but are skipped when projecting,
/// which is the "drag and hide" behaviour operators need for a verse they may
/// still want to restore next week.
class SongArrangementEntry {
  final int sectionIndex;
  final int repeats;
  final bool hidden;

  const SongArrangementEntry({
    required this.sectionIndex,
    this.repeats = 1,
    this.hidden = false,
  });

  Map<String, dynamic> toJson() => {
    'sectionIndex': sectionIndex,
    'repeats': repeats,
    'hidden': hidden,
  };

  factory SongArrangementEntry.fromJson(Map<String, dynamic> json) =>
      SongArrangementEntry(
        sectionIndex: (json['sectionIndex'] as num?)?.toInt() ?? 0,
        repeats: ((json['repeats'] as num?)?.toInt() ?? 1).clamp(1, 9),
        hidden: json['hidden'] as bool? ?? false,
      );

  SongArrangementEntry copyWith({int? repeats, bool? hidden}) =>
      SongArrangementEntry(
        sectionIndex: sectionIndex,
        repeats: repeats ?? this.repeats,
        hidden: hidden ?? this.hidden,
      );
}

/// A reusable, persisted play order for one song.
class SongArrangement {
  final String songId;
  final String name;
  final List<SongArrangementEntry> entries;
  final int updatedAtEpochMs;

  const SongArrangement({
    required this.songId,
    required this.entries,
    this.name = 'Service arrangement',
    this.updatedAtEpochMs = 0,
  });

  factory SongArrangement.defaultFor(SongItem song) => SongArrangement(
    songId: song.id,
    entries: [
      for (var i = 0; i < song.sections.length; i++)
        SongArrangementEntry(sectionIndex: i),
    ],
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'entries': entries.map((e) => e.toJson()).toList(),
  };

  factory SongArrangement.fromJson(
    String songId,
    Map<String, dynamic> json, {
    int updatedAtEpochMs = 0,
  }) => SongArrangement(
    songId: songId,
    name: json['name'] as String? ?? 'Service arrangement',
    entries:
        (json['entries'] as List<dynamic>?)
            ?.map(
              (e) => SongArrangementEntry.fromJson(e as Map<String, dynamic>),
            )
            .toList() ??
        const [],
    updatedAtEpochMs: updatedAtEpochMs,
  );
}

/// A song the operator searched for and did not find.
///
/// Saved from the empty search state so it can be tracked down later. [query]
/// is the text as typed (whitespace collapsed) and [context] carries the
/// artist or language filter that was active.
class SongWishlistEntry {
  final int id;
  final String query;

  /// Case-folded, trimmed, single-spaced [query]. Dedupe key: saving the same
  /// search twice updates the existing row instead of adding another.
  final String normalized;
  final String context;
  final int createdAtEpochMs;
  final int lastSeenAtEpochMs;

  const SongWishlistEntry({
    required this.id,
    required this.query,
    required this.normalized,
    this.context = '',
    this.createdAtEpochMs = 0,
    this.lastSeenAtEpochMs = 0,
  });

  /// The one matching rule for the wishlist. SQLite stores the result, so a
  /// change here needs the same rule in the wishlist service.
  static String normalizeQuery(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  /// One line for the clipboard or the "copy all" export.
  String get copyLine => context.isEmpty ? query : '$query — $context';

  /// The whole wishlist as a numbered list, one song per line. Numbers let an
  /// AI assistant answer each request by position, and keep a pasted list
  /// readable when the operator sends it to someone else.
  static String copyAllText(Iterable<SongWishlistEntry> entries) {
    final buffer = StringBuffer();
    var index = 0;
    for (final entry in entries) {
      index++;
      if (index > 1) buffer.write('\n');
      buffer.write('$index. ${entry.copyLine}');
    }
    return buffer.toString();
  }

  /// Web search for the published lyrics. The context (artist filter) stays in
  /// the query so the results are about the right song.
  Uri get searchUri => Uri.https('www.google.com', '/search', {
    'q': context.isEmpty ? '$query lyrics' : '$query $context lyrics',
  });
}
