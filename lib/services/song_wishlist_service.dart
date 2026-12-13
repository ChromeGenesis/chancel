import 'package:flutter/foundation.dart';

import '../models/models.dart';
import 'database/app_database.dart';
import 'logger.dart';

/// Songs the operator searched for and could not find.
///
/// The bookkeeping is deliberately tiny: one row per distinct search and the
/// artist/language filter that was active (so a later check knows it was "that
/// song by Frank Edwards", not just "that song"). Rows live in the app
/// database, so they survive restarts and ride along in backups.
class SongWishlistService extends ChangeNotifier {
  static final SongWishlistService instance = SongWishlistService._();

  SongWishlistService._() {
    _loading = _load();
  }

  Future<void>? _loading;
  List<SongWishlistEntry> _entries = const [];

  // Cached defensive view, same pattern as SplashTemplateStore: the getter runs
  // inside builds, so it must not allocate a fresh wrapper per read.
  List<SongWishlistEntry>? _view;

  List<SongWishlistEntry> get entries => _view ??= List.unmodifiable(_entries);

  int get count => _entries.length;

  /// True when [query] is already on the list (folded comparison).
  bool contains(String query) {
    final key = SongWishlistEntry.normalizeQuery(query);
    if (key.isEmpty) return false;
    for (final entry in _entries) {
      if (entry.normalized == key) return true;
    }
    return false;
  }

  Future<void> ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    try {
      await AppDatabase.instance.init();
      _entries = _readAll();
    } catch (e) {
      Logger.error('SongWishlistService: load failed: $e');
    }
    _view = null;
    notifyListeners();
  }

  /// Saves [rawQuery]. Saving the same search again moves the existing row to
  /// the top instead of adding another.
  ///
  /// [context] is the active artist/language filter, stored so the entry can
  /// be searched for as "the song by this artist" later.
  Future<SongWishlistEntry?> save(
    String rawQuery, {
    String context = '',
  }) async {
    await ensureLoaded();
    if (!AppDatabase.instance.isInitialized) return null;

    final query = rawQuery.trim().replaceAll(RegExp(r'\s+'), ' ');
    final normalized = SongWishlistEntry.normalizeQuery(query);
    if (normalized.isEmpty) return null;

    final now = DateTime.now().millisecondsSinceEpoch;
    try {
      AppDatabase.instance.db.execute(
        'INSERT INTO song_wishlist '
        '(query, normalized, context, created_at, last_seen_at) '
        'VALUES (?, ?, ?, ?, ?) '
        'ON CONFLICT(normalized) DO UPDATE SET '
        'last_seen_at = excluded.last_seen_at, '
        "context = CASE WHEN excluded.context <> '' "
        'THEN excluded.context ELSE context END;',
        [query, normalized, context.trim(), now, now],
      );
    } catch (e) {
      Logger.error('SongWishlistService: save failed: $e');
      return null;
    }

    _afterMutation();
    for (final entry in _entries) {
      if (entry.normalized == normalized) return entry;
    }
    return null;
  }

  Future<void> remove(int id) async {
    await ensureLoaded();
    if (!AppDatabase.instance.isInitialized) return;
    try {
      AppDatabase.instance.db.execute(
        'DELETE FROM song_wishlist WHERE id = ?;',
        [id],
      );
    } catch (e) {
      Logger.error('SongWishlistService: delete failed: $e');
      return;
    }
    _afterMutation();
  }

  Future<void> clear() async {
    await ensureLoaded();
    if (!AppDatabase.instance.isInitialized) return;
    try {
      AppDatabase.instance.db.execute('DELETE FROM song_wishlist;');
    } catch (e) {
      Logger.error('SongWishlistService: clear failed: $e');
      return;
    }
    _afterMutation();
  }

  /// Clipboard payload for the whole list: numbered, one song per line, which
  /// is what a lyrics site or an AI assistant needs to answer the list.
  String get copyAllText => SongWishlistEntry.copyAllText(_entries);

  void _afterMutation() {
    _entries = _readAll();
    _view = null;
    notifyListeners();
  }

  List<SongWishlistEntry> _readAll() {
    if (!AppDatabase.instance.isInitialized) return const [];
    try {
      final rows = AppDatabase.instance.db.select(
        'SELECT id, query, normalized, context, created_at, '
        'last_seen_at FROM song_wishlist '
        'ORDER BY last_seen_at DESC, id DESC;',
      );
      return [
        for (final row in rows)
          SongWishlistEntry(
            id: (row['id'] as num).toInt(),
            query: row['query'] as String,
            normalized: row['normalized'] as String,
            context: (row['context'] as String?) ?? '',
            createdAtEpochMs: (row['created_at'] as num?)?.toInt() ?? 0,
            lastSeenAtEpochMs: (row['last_seen_at'] as num?)?.toInt() ?? 0,
          ),
      ];
    } catch (e) {
      Logger.error('SongWishlistService: read failed: $e');
      return const [];
    }
  }
}
