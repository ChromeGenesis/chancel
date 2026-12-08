import 'dart:convert';

import '../models/models.dart';
import 'database/app_database.dart';
import 'logger.dart';

/// Persisted play orders for songs.
///
/// An arrangement only references canonical sections by index. Lyrics are
/// never rewritten, so the song library remains the single source of truth
/// for the words while each church can keep its own service order.
class SongArrangementService {
  static final SongArrangementService instance = SongArrangementService._();
  SongArrangementService._();

  final Map<String, SongArrangement?> _cache = {};

  SongArrangement? get(String songId) {
    if (_cache.containsKey(songId)) return _cache[songId];
    if (!AppDatabase.instance.isInitialized) return null;
    try {
      final rows = AppDatabase.instance.db.select(
        'SELECT name, entries_json, updated_at FROM song_arrangements '
        'WHERE song_id = ? LIMIT 1;',
        [songId],
      );
      if (rows.isEmpty) {
        _cache[songId] = null;
        return null;
      }
      final row = rows.first;
      final arrangement = SongArrangement.fromJson(
        songId,
        json.decode(row['entries_json'] as String) as Map<String, dynamic>,
        updatedAtEpochMs: (row['updated_at'] as num?)?.toInt() ?? 0,
      );
      _cache[songId] = arrangement;
      return arrangement;
    } catch (e) {
      Logger.error('Could not load arrangement for $songId: $e');
      return null;
    }
  }

  Future<void> save(SongArrangement arrangement) async {
    if (!AppDatabase.instance.isInitialized) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final stored = SongArrangement(
      songId: arrangement.songId,
      name: arrangement.name,
      entries: arrangement.entries,
      updatedAtEpochMs: now,
    );
    try {
      AppDatabase.instance.db.execute(
        'INSERT OR REPLACE INTO song_arrangements '
        '(song_id, name, entries_json, updated_at) VALUES (?, ?, ?, ?);',
        [stored.songId, stored.name, json.encode(stored.toJson()), now],
      );
      _cache[stored.songId] = stored;
    } catch (e) {
      Logger.error('Could not save arrangement for ${stored.songId}: $e');
    }
  }

  Future<void> reset(String songId) async {
    if (!AppDatabase.instance.isInitialized) return;
    try {
      AppDatabase.instance.db.execute(
        'DELETE FROM song_arrangements WHERE song_id = ?;',
        [songId],
      );
    } catch (e) {
      Logger.error('Could not reset arrangement for $songId: $e');
    }
    _cache.remove(songId);
  }

  /// SSOT: every projection/preview path that fires a song should ask here
  /// so the saved arrangement and the lyrics can never drift apart.
  List<LiveSongSlidePayload> slides(
    SongItem song, {
    required int maxLinesPerSlide,
  }) {
    return LiveSongSlidePayload.slidesForSong(
      song,
      maxLinesPerSlide: maxLinesPerSlide,
      arrangement: get(song.id),
    );
  }
}
