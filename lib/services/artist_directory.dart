import '../models/models.dart';
import 'song_search_ranker.dart';

/// One entry in the artist directory: display name + how many songs credit
/// that artist.
class ArtistEntry {
  final String name;

  /// Diacritic-folded, lowercased form of [name]; used for filter matching
  /// so "Sîneach" and "sinach" resolve to the same key.
  final String matchKey;
  final int songCount;

  const ArtistEntry({
    required this.name,
    required this.matchKey,
    required this.songCount,
  });
}

/// SSOT for the artist filter feature: builds a distinct-artist directory
/// from the song library and answers "does this song credit any of these
/// artists?" for search post-filtering.
///
/// Artist strings on SongItem are free-form ("Kirk Franklin & Maverick City
/// Music", "Bobby Friga ft. Peterson Okopi", "Sis. Mercy Idara Abasi /
/// Traditional"), so the directory splits collaborators on common
/// separators and indexes each credited person separately. Purely generic
/// labels ("Traditional", "Praise", …) are excluded from the directory but
/// still participate in filtering via [songMatchesArtists] (a song filtered
/// to "Traditional" should still appear).
abstract final class ArtistDirectory {
  /// Word separators ("ft.", "feat.", "and", "with", "x") require
  /// whitespace before them so we never split names like "Max" or "Andy"
  /// mid-word. Punctuation separators (",", "&", "/", …) split regardless
  /// of surrounding spaces since "Bassey, Joe" is common styling.
  static final RegExp _wordSplitPattern = RegExp(
    r'\s+(?:ft\.?|feat\.?|featuring|with|and|x)\s*',
    caseSensitive: false,
  );
  static final RegExp _punctSplitPattern = RegExp(r'\s*[,;&/\\—–|•]\s*');

  /// Generic labels that are not real artist names; hidden from the
  /// directory picker but still matchable when filtering.
  static const Set<String> _genericLabels = {
    'traditional',
    'praise',
    'worship',
    'hymn',
    'unknown',
    'various',
    'various artists',
    'custom artist',
  };

  /// Builds the distinct-artist directory from [songs]. Pure function —
  /// callers cache the result keyed on the song-list identity (same pattern
  /// as SongEngine's title index) so it rebuilds only when the library
  /// changes.
  static List<ArtistEntry> buildDirectory(List<SongItem> songs) {
    final names = <String, String>{}; // matchKey -> display name (first wins)
    final counts = <String, int>{};

    for (final song in songs) {
      for (final key in artistMatchKeys(song.artist)) {
        counts[key] = (counts[key] ?? 0) + 1;
        names.putIfAbsent(key, () => _displayNameFor(song.artist, key));
      }
    }

    final entries =
        [
          for (final entry in counts.entries)
            ArtistEntry(
              name: names[entry.key] ?? entry.key,
              matchKey: entry.key,
              songCount: entry.value,
            ),
        ]..sort((a, b) {
          // Real names first (generic labels excluded from the picker list),
          // then alphabetical.
          final aGeneric = _genericLabels.contains(a.matchKey) ? 1 : 0;
          final bGeneric = _genericLabels.contains(b.matchKey) ? 1 : 0;
          if (aGeneric != bGeneric) return aGeneric - bGeneric;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
    return entries;
  }

  /// Picks the credited token from a raw artist string that matches
  /// [matchKey] best, preferring the display casing from the library's most
  /// common raw form. Simple approach: return the raw artist split's token
  /// whose folded form equals [matchKey]; fall back to the raw string.
  static String _displayNameFor(String rawArtist, String matchKey) {
    for (final token in splitArtists(rawArtist)) {
      if (foldArtist(token) == matchKey) return token.trim();
    }
    return rawArtist.trim();
  }

  /// Splits a raw artist string into individual credited names.
  /// "Kirk Franklin & Maverick City Music" → both names; collapses
  /// whitespace and drops empty tokens.
  static List<String> splitArtists(String artist) {
    if (artist.trim().isEmpty) return const [];
    final byWord = artist.split(_wordSplitPattern);
    return [
      for (final chunk in byWord) ...chunk.split(_punctSplitPattern),
    ].map((t) => t.trim()).where((t) => t.isNotEmpty).toList(growable: false);
  }

  /// Diacritic-folded, lowercased artist key. Reuses the search ranker's
  /// diacritics table so "Sîneach" matches "Sinach" etc.
  static String foldArtist(String artist) =>
      SongSearchRanker.normalizeDiacritics(artist).trim().toLowerCase();

  /// All match keys a song's artist string credits (every collaborator).
  static Set<String> artistMatchKeys(String artist) => {
    for (final token in splitArtists(artist)) foldArtist(token),
  };

  /// Folded artist keys per immutable [SongItem]. Splitting + folding ran for
  /// every song on every filter pass and per candidate in the search worker.
  static final Expando<Set<String>> _artistKeysBySong = Expando(
    'ArtistDirectory.artistMatchKeys',
  );

  static Set<String> _artistKeysForSong(SongItem song) {
    final cached = _artistKeysBySong[song];
    if (cached != null) return cached;
    final keys = Set<String>.unmodifiable(artistMatchKeys(song.artist));
    _artistKeysBySong[song] = keys;
    return keys;
  }

  /// True when [song] credits at least one artist in [artistKeys] (keys are
  /// already folded+lowercased). An empty [artistKeys] means "no filter".
  static bool songMatchesArtists(SongItem song, Set<String> artistKeys) {
    if (artistKeys.isEmpty) return true;
    return _artistKeysForSong(song).any(artistKeys.contains);
  }

  /// True when [artistName] is a generic label hidden from the picker.
  static bool isGenericLabel(String artistName) =>
      _genericLabels.contains(foldArtist(artistName));

  // ── Language filter ──────────────────────────────────────────────────
  // Two-tier language derivation. Tier 1 (cheap): artist/category text
  // markers. Tier 2: in-lyrics word signals — the bundled DB's artist
  // strings often don't state the language (e.g. "Nathaniel Bassey ft.
  // Dunsin Oyekan | Olorun Agbaye" is Yoruba but unmarked), so the
  // signals below fire against the folded lyrics text. English is the
  // explicit default bucket (the library is overwhelmingly English),
  // so the filter partitions cleanly — there is no vague "Other".
  static const Map<String, List<String>> _languageMarkers = {
    'English': ['english'],
    'Efik/Ibibio': ['efik', 'ibibio', 'akwa ibom', 'calabar'],
    'Yoruba': ['yoruba'],
    'Igbo': ['igbo', 'ibo'],
    'Hausa': ['hausa'],
    'Pidgin': ['pidgin', 'broken'],
    'French': ['french', 'français'],
    'Spanish': ['spanish', 'español'],
    'Latin': ['latin', 'gregorian'],
  };

  /// Tier-2 in-lyrics signals: distinctive multi-letter phrases only.
  /// Ambiguous short tokens ('san', 'orun', 'kwa', single letters) are
  /// deliberately excluded — they false-positive on English/Latin text.
  /// Matching is diacritic-folded, so 'dúpẹ' also hits 'dupẹ'.
  static const Map<String, List<String>> _lyricSignals = {
    'Yoruba': [
      'dúpẹ',
      'ọpẹ',
      'olúwa',
      'ọlọ́run',
      'olorun',
      'olórun',
      'jésù',
      'gbogbo',
      'ìwọ',
      'àwọn',
      'ẹ̀yin',
      'ẹlẹ́dàá',
      'oore',
      'agbára',
      'ìjọba',
      'olori oko',
      'kabi o osi',
      'aribitirabata',
      'iwo l',
      'ta l',
      'mo wa',
      'oore ofe',
      'olorun agbaye',
      'ijoba orun',
    ],
    'Igbo': [
      'chukwu',
      'onye',
      'na-achị',
      'ekwueme',
      'nara ekele',
      'ebezina',
      'eze ebube',
      'eze ndi eze',
      'okemmuo',
      'ibuchukwu',
      'tobechukwu',
      'amaram',
      'bulie',
      'oke mmiri',
      'chukwu okike',
      'idi ebube',
      'akpoaza',
      'chim di nma',
      'onye nwe',
      'chukwu idinma',
    ],
    'Spanish': ['corazón', 'dios', 'cristo jesús', 'te amo'],
    'French': ['je suis prêt', 'mon dieu', 'seigneur'],
    'Latin': ['sanctus dominus', 'agnus dei', 'kyrie eleison'],
  };

  /// Per-song memo of [languagesForSong]. `SongItem` is immutable (all
  /// fields final), so the derived language set can be cached against the
  /// instance for its whole lifetime and is dropped with it by the GC.
  /// Every repeated consumer — directory builds, each filter pass over the
  /// library, search-worker probes — becomes a set lookup instead of an
  /// O(lyrics) join + diacritic fold.
  static final Expando<Set<String>> _languagesBySong = Expando(
    'ArtistDirectory.languagesForSong',
  );

  /// All languages a song is attributable to: tier-1 text markers on
  /// artist/category, then tier-2 in-lyrics signals. Falls back to
  /// English when nothing matches (the library's default language).
  static Set<String> languagesForSong(SongItem song) {
    final cached = _languagesBySong[song];
    if (cached != null) return cached;

    final hay = foldArtist('${song.artist} ${song.category}');
    final langs = <String>{
      for (final entry in _languageMarkers.entries)
        if (entry.value.any(hay.contains)) entry.key,
    };
    if (langs.isEmpty) {
      final lyrics = foldArtist(
        song.sections.expand((s) => s.lines).join(' ').toLowerCase(),
      );
      for (final entry in _lyricSignals.entries) {
        if (entry.value.any(lyrics.contains)) langs.add(entry.key);
      }
    }
    final result = langs.isEmpty ? const {'English'} : Set.unmodifiable(langs);
    _languagesBySong[song] = result;
    return result;
  }

  /// Builds the language directory (name + song count), sorted by count
  /// descending — the choir thinks in "what do we have most of". English
  /// is the fallback bucket, so the directory partitions the library with
  /// no "Other" catch-all.
  static List<ArtistEntry> buildLanguageDirectory(List<SongItem> songs) {
    final counts = <String, int>{};
    for (final song in songs) {
      for (final l in languagesForSong(song)) {
        counts[l] = (counts[l] ?? 0) + 1;
      }
    }
    return [
      for (final e in counts.entries)
        ArtistEntry(
          name: e.key,
          matchKey: e.key.toLowerCase(),
          songCount: e.value,
        ),
    ]..sort((a, b) => b.songCount.compareTo(a.songCount));
  }

  /// True when [song] belongs to at least one language in [languageKeys]
  /// (folded: lowercase). Empty set = no filter.
  static bool songMatchesLanguages(SongItem song, Set<String> languageKeys) {
    if (languageKeys.isEmpty) return true;
    return languagesForSong(
      song,
    ).any((l) => languageKeys.contains(l.toLowerCase()));
  }

  /// Chooses a dominant artist from a ranked result head for the suggestion
  /// chip: the first credited artist of the top song, provided they appear
  /// in at least [minCount] of the first [head] results. Returns null when
  /// no artist dominates.
  static ({String name, String matchKey, int count})? dominantArtist(
    List<SongItem> head, {
    int minCount = 3,
  }) {
    if (head.length < minCount) return null;
    final topKeys = artistMatchKeys(
      head.first.artist,
    ).where((k) => !_genericLabels.contains(k)).toList();
    if (topKeys.isEmpty) return null;
    final key = topKeys.first;
    var count = 0;
    for (final song in head) {
      if (artistMatchKeys(song.artist).contains(key)) count++;
    }
    if (count < minCount) return null;
    final name = splitArtists(head.first.artist).first;
    return (name: name, matchKey: key, count: count);
  }
}
