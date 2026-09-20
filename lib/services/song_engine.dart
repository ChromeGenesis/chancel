import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';
import 'app_assets.dart';
import '../models/models.dart';
import 'database/app_database.dart';
import 'database/database_seeder.dart';
import 'logger.dart';
import 'song_engine_isolate.dart';
import 'song_search_ranker.dart';

class SongEngine {
  static final SongEngine instance = SongEngine._();

  /// Bump whenever assets/data/worship_songs.db is regenerated so existing
  /// installs re-copy the bundled database. Without a bump, launches keep the
  /// existing local copy — which is what keeps startup fast (no 21 MB asset
  /// decompression) and preserves locally-written song_usage / trigram data.
  static const int _kWorshipSongsDbVersion = 5;

  Database? _db;
  String? _dbPath;
  List<SongItem> _songs = [];
  List<SongItem> _customSongs = [];
  final Map<String, SongItem> _songMap = {};

  /// lowercased title → songs with that title, rebuilt lazily whenever
  /// [_songs] changes. resolveSong used to lowercase every title in the
  /// library (twice) per call.
  final Map<String, List<SongItem>> _titleIndex = {};
  List<SongItem>? _titleIndexSource;

  /// Cached unmodifiable view of [_songs] for the empty-query path, rebuilt
  /// only when the library instance changes (identity-based, like the title
  /// index above) so clearing the search box no longer copies ~35 KB of
  /// song references per keystroke.
  List<SongItem>? _songsViewSource;
  List<SongItem>? _songsView;

  List<SongItem> _unmodifiableSongsView() {
    if (!identical(_songsViewSource, _songs)) {
      _songsView = List.unmodifiable(_songs);
      _songsViewSource = _songs;
    }
    return _songsView!;
  }

  void _ensureTitleIndex() {
    if (identical(_titleIndexSource, _songs)) return;
    _titleIndex.clear();
    for (final s in _songs) {
      _titleIndex.putIfAbsent(s.title.toLowerCase(), () => []).add(s);
    }
    _titleIndexSource = _songs;
  }

  bool _isLoaded = false;
  bool? _hasTrigram;
  final Map<String, ({int count, int lastUsed})> _usageCounts = {};

  /// Cheap cached check that the worker isolate has built the trigram twin
  /// used by the fuzzy fallback search.
  bool _hasTrigramIndex() {
    if (_hasTrigram != null) return _hasTrigram!;
    try {
      _hasTrigram = _db!
          .select(
            "SELECT 1 FROM sqlite_master WHERE type='table' AND name='songs_fts_tri' LIMIT 1;",
          )
          .isNotEmpty;
    } catch (_) {
      _hasTrigram = false;
    }
    return _hasTrigram!;
  }

  List<SongItem> get songs => _songs;
  List<SongItem> get customSongs => _customSongs;
  bool get isLoaded => _isLoaded;

  SongItem? getSongById(String id) {
    final cached = _songMap[id];
    if (cached != null) return cached;

    if (_db != null) {
      try {
        final stmt = _db!.prepare(
          'SELECT id, title, artist, key, ccli, category, sections_json FROM songs WHERE id = ? LIMIT 1',
        );
        final result = stmt.select([id]);
        stmt.close();
        if (result.isNotEmpty) {
          final row = result.first;
          final song = SongItem.fromDbRow(
            row,
            artistFallback: 'Unknown Artist',
          );
          _songMap[id] = song;
          return song;
        }
      } catch (e) {
        Logger.error('Error querying song by ID from DB: $e');
      }
    }
    return null;
  }

  /// Resolves a song by ID or title with graceful fallback.
  SongItem resolveSong({
    String? id,
    required String title,
    String fallbackArtist = '',
  }) {
    if (id != null && id.isNotEmpty) {
      final song = getSongById(id);
      if (song != null) return song;
    }

    // Clean prefix like "Praise: ", "Worship: ", "Hymn: ", "Praise Set: "
    final cleanTitle = title
        .replaceFirst(
          RegExp(
            r'^(Praise|Worship|Hymn|Special Song|Choruses|Praise Set)\s*:\s*',
            caseSensitive: false,
          ),
          '',
        )
        .trim();

    final qLowerClean = cleanTitle.toLowerCase();
    final qLowerRaw = title.toLowerCase();
    _ensureTitleIndex();

    // 1. Exact match on raw or cleaned title (O(1) via the index; the old
    //    path lowercased all ~4,346 titles on every call).
    final cleanHits = _titleIndex[qLowerClean];
    if (cleanHits != null) return cleanHits.first;
    final rawHits = _titleIndex[qLowerRaw];
    if (rawHits != null) return rawHits.first;

    // 2. Contains match (over the pre-lowercased keys)
    for (final entry in _titleIndex.entries) {
      final t = entry.key;
      if (t.contains(qLowerClean) || qLowerClean.contains(t)) {
        return entry.value.first;
      }
    }

    // 3. Fallback to synthetic item representing this song
    return SongItem(
      id: 'song_synthetic_${cleanTitle.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_').toLowerCase()}',
      title: cleanTitle.isNotEmpty ? cleanTitle : title,
      artist: fallbackArtist.isNotEmpty ? fallbackArtist : 'Worship Team',
      sections: [
        SongSection(
          name: 'Verse 1',
          lines: [cleanTitle.isNotEmpty ? cleanTitle : title, fallbackArtist],
        ),
      ],
    );
  }

  SongEngine._() {
    for (final s in defaultSongs) {
      _songMap[s.id] = s;
    }
    _songs = List.from(defaultSongs);
  }

  Future<void> init() => loadSongsAsync();

  Future<void> loadSongsAsync() async {
    if (_isLoaded) return;
    try {
      await _initDatabase();

      final customLoaded = await _loadCustomSongs();
      _customSongs = customLoaded;

      final dbPath = _dbPath;
      if (dbPath != null) {
        unawaited(SongSearchWorker.init(dbPath, _customSongs));
      }

      _songMap.clear();

      // 1. Add custom saved songs first so they appear at the top
      for (final s in _customSongs) {
        _songMap[s.id] = s;
      }

      // 2. Add defaults fallback
      for (final s in defaultSongs) {
        _songMap[s.id] = s;
      }

      if (_db != null) {
        // 3. Add bundled songs from SQLite SSOT. Row + lyric-JSON decoding
        // runs in a one-shot background isolate — parsing 500 full lyric
        // sets on the UI isolate stalled startup. SongItem is primitives +
        // lists, so results deep-copy back (a few MB, once).
        final dbPath = _dbPath;
        if (dbPath == null) return;
        try {
          final bundled = await Isolate.run(
            () => _queryBundledSongsInIsolate(dbPath),
          );
          for (final s in bundled) {
            _songMap[s.id] = s;
          }
        } catch (e) {
          // Isolate path failed (shouldn't happen) — correctness over perf:
          // still load the library, just back on the UI thread.
          Logger.error('Background bundled-song decode failed: $e');
          for (final s in _queryBundledSongsOnConnection()) {
            _songMap[s.id] = s;
          }
        }
      }

      _songs = _songMap.values.toList();
      _isLoaded = true;
    } catch (e) {
      Logger.error('Error loading songs SQLite database: $e');
      _songMap.clear();
      for (final s in _customSongs) {
        _songMap[s.id] = s;
      }
      for (final s in defaultSongs) {
        _songMap[s.id] = s;
      }
      _songs = _songMap.values.toList();
      _isLoaded = true;
    }
  }

  Future<void> _initDatabase() async {
    if (_db != null) return;
    try {
      final docDir = await getApplicationSupportDirectory();
      final dbFile = File('${docDir.path}/worship_songs.db');
      _dbPath = dbFile.path;
      final stampFile = File('${dbFile.path}.stamp');

      // Fast path: a stamp written by a previous launch proves the local copy
      // came from the current asset version, so the bundled asset is never
      // loaded or compared. Byte-comparing against the asset (the old
      // approach) re-copied the whole DB every launch once the app had
      // written to its own copy (usage counts, trigram index) — and wiped
      // that data with the pristine asset each time.
      bool needsCopy = !dbFile.existsSync();
      if (!needsCopy) {
        try {
          needsCopy =
              int.parse(stampFile.readAsStringSync().trim()) !=
              _kWorshipSongsDbVersion;
        } catch (_) {
          needsCopy = true;
        }
      }

      Uint8List? assetBytes;
      if (needsCopy) {
        final assetByteData = await rootBundle.load(AppAssets.worshipSongsDb);
        assetBytes = assetByteData.buffer.asUint8List(
          assetByteData.offsetInBytes,
          assetByteData.lengthInBytes,
        );
        await dbFile.writeAsBytes(assetBytes, flush: true);
      }

      void writeStamp() {
        try {
          stampFile.writeAsStringSync('$_kWorshipSongsDbVersion', flush: true);
        } catch (_) {}
      }

      try {
        _db = sqlite3.open(dbFile.path);
        _db!.execute('PRAGMA mmap_size = 268435456;');
        _db!.execute('PRAGMA cache_size = -16384;');
        _db!.execute('PRAGMA temp_store = MEMORY;');
        // Verify a fresh copy end-to-end; on warm launches just touch the
        // FTS root pages (a full integrity-check over 4,346 songs with
        // complete lyrics is far too expensive to run on the UI isolate
        // every startup).
        if (needsCopy) {
          _db!.execute(
            "INSERT INTO songs_fts(songs_fts) VALUES('integrity-check');",
          );
          writeStamp();
        } else {
          _db!.select('SELECT rowid FROM songs_fts LIMIT 1;');
        }
        _db!.execute(kEnsureSongUsageSql);
        ensureSearchColumns(_db!);
        for (final r in _db!.select(
          'SELECT song_id, use_count, last_used_at FROM song_usage;',
        )) {
          _usageCounts[r['song_id'] as String] = (
            count: r['use_count'] as int,
            lastUsed: r['last_used_at'] as int,
          );
        }
      } catch (openErr) {
        Logger.error(
          'Corrupted songs database detected, restoring from asset: $openErr',
        );
        try {
          _db?.close();
        } catch (_) {}
        _db = null;
        try {
          if (dbFile.existsSync()) {
            dbFile.deleteSync();
          }
        } catch (_) {}
        if (assetBytes == null) {
          final assetByteData = await rootBundle.load(AppAssets.worshipSongsDb);
          assetBytes = assetByteData.buffer.asUint8List(
            assetByteData.offsetInBytes,
            assetByteData.lengthInBytes,
          );
        }
        await dbFile.writeAsBytes(assetBytes, flush: true);
        _db = sqlite3.open(dbFile.path);
        writeStamp();
      }
    } catch (e) {
      Logger.error('Failed to open worship_songs.db: $e');
    }
  }

  /// Decodes bundled song rows (full lyric JSON) off the UI isolate. Opens
  /// its own read-only connection, mirroring the bible engine's index build.
  static List<SongItem> _queryBundledSongsInIsolate(String dbPath) {
    final db = sqlite3.open(dbPath, mode: OpenMode.readOnly);
    try {
      final ResultSet result = db.select(
        'SELECT id, title, artist, key, ccli, category, sections_json FROM songs LIMIT 500',
      );
      return result.map((row) => SongItem.fromDbRow(row)).toList();
    } finally {
      db.close();
    }
  }

  /// UI-thread fallback for the isolate decode (rare failure path only).
  List<SongItem> _queryBundledSongsOnConnection() {
    if (_db == null) return [];
    try {
      final ResultSet result = _db!.select(
        'SELECT id, title, artist, key, ccli, category, sections_json FROM songs LIMIT 500',
        [],
      );
      return result.map((row) => SongItem.fromDbRow(row)).toList();
    } catch (e) {
      Logger.error('Error querying bundled songs: $e');
      return [];
    }
  }

  /// Asynchronous song search executed in persistent background isolate (0ms UI thread overhead).
  Future<List<SongItem>> searchSongsAsync(
    String query, {
    String filter = 'all',
  }) async {
    final clean = query.trim();
    if (!SongSearchWorker.isReady) {
      // The worker isolate is still booting (first ~second after launch).
      // Wait for it instead of running FTS + trigram + 100-row decode on the
      // UI isolate; keystrokes during this window return a bounded wait
      // rather than a main-thread search stall.
      await SongSearchWorker.ready.timeout(
        const Duration(seconds: 3),
        onTimeout: () {},
      );
    }
    if (SongSearchWorker.isReady) {
      final workerResults = await SongSearchWorker.searchSongs(
        query: clean,
        filter: filter,
      );
      if (workerResults != null) return workerResults;
    }
    return searchSongs(clean, filter: filter);
  }

  /// Lightning-fast full-text search across Title, Artist, and full Lyrics
  List<SongItem> searchSongs(String query, {String filter = 'all'}) {
    final clean = query.trim();

    if (filter == 'custom') {
      if (clean.isEmpty) return List.from(_customSongs);
      return SongSearchRanker.rankSongs(
        _customSongs,
        clean,
        usage: _usageCounts,
      );
    }

    if (clean.isEmpty) {
      return _unmodifiableSongsView();
    }

    final qPrep = SongSearchRanker.prepareQuery(clean);
    final List<SongItem> candidates = [];
    final Set<String> matchedIds = {};

    // 1. Custom songs — pre-scored so only the top matches (by the same
    // relevance hierarchy as SQL) join the candidate list. Capped like the
    // worker isolate path (kMaxReRankedRows) so weak token hits can't flood
    // the candidate list; this fallback runs only when the worker isn't
    // ready.
    final customMatches = SongSearchRanker.pickTopCustomMatches(
      _customSongs,
      clean,
      qPrep: qPrep,
      cap: kMaxReRankedRows,
    );
    candidates.addAll(customMatches);
    matchedIds.addAll(customMatches.map((s) => s.id));

    // 2. Query SQLite FTS5 — ranking happens in SQL; parse only the head of
    // the ordered window.
    if (_db != null && qPrep.ftsTokens.isNotEmpty) {
      try {
        ResultSet ftsRows = _db!.select(kSongFtsSql, [
          qPrep.queryLower,
          '${qPrep.queryLower}%',
          '%${qPrep.queryLower}%',
          qPrep.ftsTokens,
        ]);

        // Fuzzy fallback via the trigram twin the search worker builds. Only
        // read from it here — never built on the UI isolate.
        if (ftsRows.isEmpty) {
          final triMatch = trigramMatchFor(qPrep.rawTokens);
          if (triMatch != null && _hasTrigramIndex()) {
            ftsRows = _db!.select(kSongTrigramSql, [triMatch]);
          }
        }

        for (final row in ftsRows.take(kMaxParsedRows)) {
          final id = row['id'] as String;
          if (matchedIds.contains(id)) continue;
          matchedIds.add(id);
          candidates.add(SongItem.fromDbRow(row));
        }
      } catch (e) {
        Logger.error('FTS search error: $e');
      }
    }

    // 3. Fallback check on in-memory default songs if needed
    for (final s in defaultSongs) {
      if (!matchedIds.contains(s.id)) {
        final score = SongSearchRanker.scoreSong(
          title: s.title,
          artist: s.artist,
          sections: s.sections,
          queryLower: qPrep.queryLower,
          rawTokens: qPrep.rawTokens,
          evalTokens: qPrep.evalTokens,
        );
        if (score > 0) {
          candidates.add(s);
          matchedIds.add(s.id);
        }
      }
    }

    // 4. Rank all candidate matches with Title > Artist > Lyrics precedence
    return SongSearchRanker.rankSongs(candidates, clean, usage: _usageCounts);
  }

  Future<List<SongItem>> _loadCustomSongs() async {
    final List<SongItem> songs = [];
    if (_db != null) {
      try {
        final result = _db!.select('''
          SELECT id, title, artist, musical_key, ccli, category, sections_json
          FROM custom_songs
          ORDER BY created_at DESC;
        ''');
        for (final row in result) {
          songs.add(
            SongItem.fromDbRow(
              row,
              keyColumn: 'musical_key',
              artistFallback: 'Custom Artist',
              categoryFallback: 'Custom',
            ),
          );
        }
      } catch (e) {
        Logger.error('Error querying custom_songs from worship_songs.db: $e');
      }
    }

    if (songs.isNotEmpty) return songs;

    try {
      final appDb = AppDatabase.instance;
      await appDb.init();
      final fromAppDb = appDb.getAllCustomSongs();
      if (fromAppDb.isNotEmpty) return fromAppDb;
    } catch (_) {}

    return DatabaseSeeder.defaultCustomSongs;
  }

  bool isCustomSong(String songId) {
    return _customSongs.any((s) => s.id == songId) ||
        songId.startsWith('song-custom-');
  }

  /// Records one live usage of [songId]. The worker isolate owns persistence
  /// (single writer to song_usage); this only mirrors the count into the
  /// main-isolate map used by the fallback search path.
  void recordSongUsage(String songId) {
    if (songId.isEmpty || songId.startsWith('song_synthetic_')) return;
    _usageCounts[songId] = (
      count: (_usageCounts[songId]?.count ?? 0) + 1,
      lastUsed: DateTime.now().millisecondsSinceEpoch,
    );
    SongSearchWorker.recordUsage(songId);
  }

  SongItem addSong({
    required String title,
    required String artist,
    required String lyrics,
    String key = 'C',
    String category = 'Custom',
  }) {
    final sections = _parseLyricsToSections(lyrics);
    final now = DateTime.now().millisecondsSinceEpoch;
    final newSong = SongItem(
      id: 'song-custom-$now',
      title: title,
      artist: artist,
      key: key,
      category: category,
      sections: sections,
    );
    _customSongs.insert(0, newSong);
    _songs.insert(0, newSong);
    _songMap[newSong.id] = newSong;

    if (_db != null) {
      try {
        final stmt = _db!.prepare('''
          INSERT OR REPLACE INTO custom_songs (id, title, artist, musical_key, ccli, category, sections_json, created_at, updated_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
        ''');
        stmt.execute([
          newSong.id,
          newSong.title,
          newSong.artist,
          newSong.key,
          newSong.ccli,
          newSong.category,
          json.encode(newSong.sections.map((s) => s.toJson()).toList()),
          now,
          now,
        ]);
        stmt.close();
      } catch (e) {
        Logger.error('Error saving custom song to worship_songs.db: $e');
      }
    }

    // Single SSOT write (worship_songs.db above); the worker gets a one-song
    // delta instead of a full custom-library reserialize.
    SongSearchWorker.upsertCustomSong(newSong);
    return newSong;
  }

  SongItem updateCustomSong({
    required String id,
    required String title,
    required String artist,
    required String lyrics,
    String key = 'C',
    String category = 'Custom',
  }) {
    final sections = _parseLyricsToSections(lyrics);
    final now = DateTime.now().millisecondsSinceEpoch;
    final updated = SongItem(
      id: id,
      title: title,
      artist: artist,
      key: key,
      category: category,
      sections: sections,
    );

    final customIdx = _customSongs.indexWhere((s) => s.id == id);
    if (customIdx != -1) {
      _customSongs[customIdx] = updated;
    } else {
      _customSongs.insert(0, updated);
    }

    final songsIdx = _songs.indexWhere((s) => s.id == id);
    if (songsIdx != -1) {
      _songs[songsIdx] = updated;
    } else {
      _songs.insert(0, updated);
    }

    _songMap[id] = updated;

    if (_db != null) {
      try {
        final stmt = _db!.prepare('''
          INSERT OR REPLACE INTO custom_songs (id, title, artist, musical_key, ccli, category, sections_json, created_at, updated_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
        ''');
        stmt.execute([
          updated.id,
          updated.title,
          updated.artist,
          updated.key,
          updated.ccli,
          updated.category,
          json.encode(updated.sections.map((s) => s.toJson()).toList()),
          now,
          now,
        ]);
        stmt.close();
      } catch (e) {
        Logger.error('Error updating custom song in worship_songs.db: $e');
      }
    }

    // Single SSOT write (worship_songs.db above); one-song delta to worker.
    SongSearchWorker.upsertCustomSong(updated);
    return updated;
  }

  void deleteCustomSong(String songId) {
    _customSongs.removeWhere((s) => s.id == songId);
    _songs.removeWhere((s) => s.id == songId);
    _songMap.remove(songId);

    if (_db != null) {
      try {
        final stmt = _db!.prepare('DELETE FROM custom_songs WHERE id = ?;');
        stmt.execute([songId]);
        stmt.close();
      } catch (e) {
        Logger.error('Error deleting custom song from worship_songs.db: $e');
      }
    }

    // Single SSOT delete (worship_songs.db above); one-song delta to worker.
    SongSearchWorker.deleteCustomSongById(songId);
  }

  static final RegExp _headerPattern = RegExp(
    r'^(?:\[([^\]]+)\]|(verse\s*\d*|chorus\s*\d*|bridge\s*\d*|pre-?chorus\s*\d*|outro|tag|intro|ending|hook|interlude)\s*:?)$',
    caseSensitive: false,
  );

  static List<SongSection> parseLyricsToSections(String lyrics) {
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

      final headerMatch = _headerPattern.firstMatch(trimmed);
      if (headerMatch != null) {
        flushSection();
        final rawName = headerMatch.group(1) ?? headerMatch.group(2) ?? trimmed;
        explicitHeader = _formatSectionTitle(rawName);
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

  static String _formatSectionTitle(String raw) {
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

  List<SongSection> _parseLyricsToSections(String lyrics) =>
      parseLyricsToSections(lyrics);

  static final List<SongItem> defaultSongs = [
    SongItem(
      id: 'amazing-grace',
      title: 'Amazing Grace',
      artist: 'John Newton',
      key: 'G',
      ccli: '22025',
      category: 'Hymn',
      sections: [
        SongSection(
          name: 'Verse 1',
          lines: [
            'Amazing grace! How sweet the sound',
            'That saved a wretch like me!',
            'I once was lost, but now am found;',
            'Was blind, but now I see.',
          ],
        ),
        SongSection(
          name: 'Verse 2',
          lines: [
            "'Twas grace that taught my heart to fear,",
            'And grace my fears relieved;',
            'How precious did that grace appear',
            'The hour I first believed.',
          ],
        ),
        SongSection(
          name: 'Verse 3',
          lines: [
            'Through many dangers, toils and snares,',
            'I have already come;',
            "'Tis grace hath brought me safe thus far,",
            'And grace will lead me home.',
          ],
        ),
        SongSection(
          name: 'Verse 4',
          lines: [
            'When we’ve been there ten thousand years,',
            'Bright shining as the sun,',
            'We’ve no less days to sing God’s praise',
            'Than when we’d first begun.',
          ],
        ),
      ],
    ),
    SongItem(
      id: 'how-great-thou-art',
      title: 'How Great Thou Art',
      artist: 'Stuart K. Hine',
      key: 'A',
      ccli: '14181',
      category: 'Hymn',
      sections: [
        SongSection(
          name: 'Verse 1',
          lines: [
            'O Lord my God, when I in awesome wonder',
            'Consider all the worlds Thy hands have made',
            'I see the stars, I hear the rolling thunder',
            'Thy power throughout the universe displayed',
          ],
        ),
        SongSection(
          name: 'Chorus',
          lines: [
            'Then sings my soul, my Saviour God, to Thee,',
            'How great Thou art! How great Thou art!',
            'Then sings my soul, my Saviour God, to Thee,',
            'How great Thou art! How great Thou art!',
          ],
        ),
      ],
    ),
  ];
}
