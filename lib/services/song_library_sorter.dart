import '../models/models.dart';

/// Pure ordering rules for the song library browse shelves.
///
/// The view supplies the usage stamps, so this stays free of engine state and
/// is unit-testable. Usage orders never interleave unused songs: the used set
/// keeps the head (the operator's repertoire), and the never-used tail stays
/// alphabetical so the rest of the library is still scanable.
class SongLibrarySorter {
  SongLibrarySorter._();

  static List<SongItem> sort({
    required List<SongItem> songs,
    required SongSortOrder order,
    required int Function(String songId) usageCount,
    required int Function(String songId) lastUsedAt,
  }) {
    final sorted = List<SongItem>.of(songs);
    if (sorted.length < 2) return sorted;

    // Fold each key once per sort instead of once per comparison — the
    // catalogue is ~4.5k rows and toLowerCase() in a comparator allocates
    // tens of thousands of strings per filter change.
    final titleKeys = <String, String>{
      for (final song in sorted) song.id: _fold(song.title),
    };
    final artistKeys = <String, String>{
      for (final song in sorted) song.id: _fold(song.artist),
    };

    int byTitle(SongItem a, SongItem b) {
      final cmp = titleKeys[a.id]!.compareTo(titleKeys[b.id]!);
      if (cmp != 0) return cmp;
      final byArtist = artistKeys[a.id]!.compareTo(artistKeys[b.id]!);
      if (byArtist != 0) return byArtist;
      return a.id.compareTo(b.id);
    }

    int byArtist(SongItem a, SongItem b) {
      final aName = artistKeys[a.id]!;
      final bName = artistKeys[b.id]!;
      // Unknown artists are a tail bucket, not a head full of blank rows.
      final aEmpty = aName.isEmpty;
      final bEmpty = bName.isEmpty;
      if (aEmpty != bEmpty) return aEmpty ? 1 : -1;
      final cmp = aName.compareTo(bName);
      if (cmp != 0) return cmp;
      return byTitle(a, b);
    }

    int byUsage(SongItem a, SongItem b) {
      final aCount = usageCount(a.id);
      final bCount = usageCount(b.id);
      final aUsed = aCount > 0;
      final bUsed = bCount > 0;
      if (aUsed != bUsed) return aUsed ? -1 : 1;
      if (aUsed) {
        final cmp = bCount.compareTo(aCount);
        if (cmp != 0) return cmp;
      }
      return byTitle(a, b);
    }

    int byLastSung(SongItem a, SongItem b) {
      final aStamp = lastUsedAt(a.id);
      final bStamp = lastUsedAt(b.id);
      final aUsed = aStamp > 0;
      final bUsed = bStamp > 0;
      if (aUsed != bUsed) return aUsed ? -1 : 1;
      if (aUsed) {
        final cmp = bStamp.compareTo(aStamp);
        if (cmp != 0) return cmp;
      }
      return byTitle(a, b);
    }

    switch (order) {
      case SongSortOrder.title:
        sorted.sort(byTitle);
      case SongSortOrder.artist:
        sorted.sort(byArtist);
      case SongSortOrder.mostUsed:
        sorted.sort(byUsage);
      case SongSortOrder.lastSung:
        sorted.sort(byLastSung);
    }
    return sorted;
  }

  static String _fold(String value) => value.trim().toLowerCase();

  /// Ids of songs whose folded title is shared with at least one other song
  /// in [songs]. Callers use this to show the artist more strongly on those
  /// rows, so "Praise" by two different artists does not read as one song.
  static Set<String> sharedTitleSongIds(Iterable<SongItem> songs) {
    final counts = <String, int>{};
    for (final song in songs) {
      final key = _fold(song.title);
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return {
      for (final song in songs)
        if ((counts[_fold(song.title)] ?? 0) > 1) song.id,
    };
  }
}
