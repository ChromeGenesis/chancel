import '../models/models.dart';

/// How strongly two rows look like the same song. Ordered weakest → strongest
/// so a group can report the best evidence it has.
enum DuplicateStrength {
  /// Only the title agrees — could be two different arrangements.
  sameTitle,

  /// Title and artist agree but the lyrics differ (an edit, a shortened set).
  sameTitleArtist,

  /// The lyrics agree while the titles differ ("Way Maker" vs "Waymaker").
  sameLyrics,

  /// Title, artist and lyrics all agree: the same song added twice.
  identicalCopy,
}

/// A set of library rows the finder believes are one song.
class SongDuplicateGroup {
  /// Normalized title this group was built around (may be empty for groups
  /// found by lyrics alone).
  final String titleKey;

  final List<SongItem> songs;
  final DuplicateStrength strength;

  const SongDuplicateGroup({
    required this.titleKey,
    required this.songs,
    required this.strength,
  });

  /// The suggested keeper when the operator just wants the merge done: the
  /// richest lyric text, then the earliest id (stable, and usually the one
  /// that has been used longest).
  SongItem get suggestedKeeper {
    var best = songs.first;
    for (final song in songs.skip(1)) {
      final bestLines = _lyricLineCount(best);
      final lines = _lyricLineCount(song);
      if (lines > bestLines ||
          (lines == bestLines && song.id.compareTo(best.id) < 0)) {
        best = song;
      }
    }
    return best;
  }
}

int _lyricLineCount(SongItem song) =>
    song.sections.fold(0, (sum, s) => sum + s.lines.length);

/// Finds groups of songs that are probably one song.
///
/// Deliberately conservative: it only *proposes* groups for a human to accept.
/// Auto-deleting songs would be the worst possible failure mode in a worship
/// library — a wrong merge destroys lyrics that were typed by hand.
class SongDuplicateFinder {
  /// Titles that differ only by these decorations are the same song.
  ///
  /// A reprise is deliberately NOT here, nor is an instrumental or a karaoke
  /// track: those are separate arrangements the team schedules as their own
  /// item, and folding them together proposed merging songs that are not the
  /// same song.
  static final RegExp _decorations = RegExp(
    r'[\(\[]\s*(live|acoustic|remix|radio edit|studio|version|arrangement|'
    r'extended)[^\)\]]*[\)\]]',
    caseSensitive: false,
  );

  static final RegExp _nonAlphanumeric = RegExp(r'[^a-z0-9 ]');
  static final RegExp _whitespaceRun = RegExp(r'\s+');
  static final RegExp _featureCredit = RegExp(r'\b(ft|feat|featuring)\.?\b.*$');

  /// Leading words that carry no identity: "The Way" == "Way".
  static const List<String> _leadingNoise = ['the ', 'a ', 'an '];

  /// Shortest lyric text worth treating as an identity.
  ///
  /// Under this, a "fingerprint" is one or two words, which unrelated songs
  /// genuinely share — a repeated tag, "amen", a single-chorus snippet — and
  /// grouping on it would propose merges between songs that are not related.
  static const int _minLyricFingerprintLength = 40;

  /// Folds a title to its comparison key.
  ///
  /// Punctuation, leading articles, decorations ("(Live)") and *spacing* all
  /// go, so "Way Maker" / "WayMaker" / "The Way Maker (Live)" agree. Spacing
  /// is included on purpose: mixed-case run-together titles are how these
  /// duplicates usually differ, and the operator confirms every merge anyway.
  static String normalizeTitle(String title) {
    var s = title.toLowerCase();
    s = s.replaceAll(_decorations, ' ');
    s = s.replaceAll('&', ' and ');
    s = s.replaceAll(_nonAlphanumeric, ' ');
    s = s.replaceAll(_whitespaceRun, ' ').trim();

    var changed = true;
    while (changed) {
      changed = false;
      for (final noise in _leadingNoise) {
        if (s.startsWith(noise) && s.length > noise.length) {
          s = s.substring(noise.length).trim();
          changed = true;
        }
      }
    }
    return s.replaceAll(' ', '');
  }

  /// Folds an artist credit: "Joe Mettle ft. Sandra" == "joe mettle".
  static String normalizeArtist(String artist) {
    var s = artist.toLowerCase();
    // Feature credits name a guest, not the work's owner.
    s = s.replaceAll(_featureCredit, '');
    s = s.replaceAll('&', ' and ');
    s = s.replaceAll(_nonAlphanumeric, ' ');
    return s.replaceAll(_whitespaceRun, ' ').trim();
  }

  /// Every lyric line, folded: lowercase, punctuation-less, empty lines gone.
  /// Multiplier notation ("line x4") is expanded first, so a compressed and an
  /// expanded copy of the same lyrics compare equal.
  static List<String> lyricLines(SongItem song) => [
    for (final section in song.sections)
      for (final line in section.renderedLines)
        if (line.trim().isNotEmpty)
          line.toLowerCase().replaceAll(_nonAlphanumeric, ' ').trim(),
  ];

  /// A stable identity for a song's full lyric text.
  static String lyricFingerprint(SongItem song) => lyricLines(song).join('|');

  /// Groups [songs] by probable duplication. [limit] caps the result size;
  /// groups with the strongest evidence come first.
  ///
  /// [customIds] gates the weakest match class. The shipped library legitimately
  /// shares common titles across artists (Glory, Holy, Yahweh — hundreds of
  /// them), so title-only groups are reported only when at least two of the
  /// rows are the operator's own; otherwise real finds drown in that noise.
  static List<SongDuplicateGroup> find(
    Iterable<SongItem> songs, {
    int limit = 50,
    Set<String> customIds = const {},
  }) {
    // A row can be reachable from two tables (the library's own copy and the
    // operator's custom row share one id). One database row is one song, no
    // matter how many times it was loaded — without this, every mirrored row
    // pairs with itself and reports as an identical copy.
    final list = <SongItem>[];
    final seenIds = <String>{};
    for (final song in songs) {
      if (song.id.isEmpty || !seenIds.add(song.id)) continue;
      list.add(song);
    }
    if (list.length < 2) return const [];

    final byTitle = <String, List<SongItem>>{};
    final byLyrics = <String, List<SongItem>>{};
    for (final song in list) {
      final titleKey = normalizeTitle(song.title);
      if (titleKey.isNotEmpty) {
        byTitle.putIfAbsent(titleKey, () => []).add(song);
      }
      final fingerprint = lyricFingerprint(song);
      if (fingerprint.length >= _minLyricFingerprintLength) {
        byLyrics.putIfAbsent(fingerprint, () => []).add(song);
      }
    }

    final groups = <SongDuplicateGroup>[];
    final claimed = <String>{};

    // Pass 1: same lyrics under different titles. Strongest signal we have,
    // and it also catches the case title grouping misses entirely.
    byLyrics.forEach((fingerprint, songs) {
      if (songs.length < 2) return;
      final ids = songs.map((s) => s.id).toList();
      final identical =
          songs
              .map(
                (s) =>
                    '${normalizeTitle(s.title)}|${normalizeArtist(s.artist)}',
              )
              .toSet()
              .length ==
          1;
      groups.add(
        SongDuplicateGroup(
          titleKey: normalizeTitle(songs.first.title),
          songs: songs,
          strength: identical
              ? DuplicateStrength.identicalCopy
              : DuplicateStrength.sameLyrics,
        ),
      );
      claimed.addAll(ids);
    });

    // Pass 2: same title (with or without the same artist) for anything the
    // lyric pass did not already account for.
    byTitle.forEach((titleKey, songs) {
      if (songs.length < 2) return;
      if (songs.every((s) => claimed.contains(s.id))) return;
      final artists = songs.map((s) => normalizeArtist(s.artist)).toSet();
      final sameLyrics = songs.map(lyricFingerprint).toSet().length == 1;
      final DuplicateStrength strength;
      if (sameLyrics && artists.length == 1) {
        strength = DuplicateStrength.identicalCopy;
      } else if (artists.length == 1) {
        strength = DuplicateStrength.sameTitleArtist;
      } else if (sameLyrics) {
        strength = DuplicateStrength.sameLyrics;
      } else {
        strength = DuplicateStrength.sameTitle;
      }
      // Title-only matches are only worth showing when the operator's own rows
      // are involved (see [customIds]).
      if (strength == DuplicateStrength.sameTitle &&
          songs.where((s) => customIds.contains(s.id)).length < 2) {
        return;
      }

      groups.add(
        SongDuplicateGroup(
          titleKey: titleKey,
          songs: songs,
          strength: strength,
        ),
      );
      claimed.addAll(songs.map((s) => s.id));
    });

    groups.sort((a, b) {
      final byStrength = b.strength.index.compareTo(a.strength.index);
      return byStrength != 0
          ? byStrength
          : b.songs.length.compareTo(a.songs.length);
    });

    return groups.length > limit ? groups.sublist(0, limit) : groups;
  }
}
