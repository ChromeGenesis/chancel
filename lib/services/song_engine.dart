import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';
import '../constants/app_assets.dart';
import '../models/models.dart';
import 'database/app_database.dart';
import 'database/database_seeder.dart';
import 'logger.dart';
import 'song_engine_isolate.dart';
import 'song_search_ranker.dart';

class SongEngine {
  static final SongEngine instance = SongEngine._();

  Database? _db;
  List<SongItem> _songs = [];
  List<SongItem> _customSongs = [];
  final Map<String, SongItem> _songMap = {};
  bool _isLoaded = false;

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
          final song = SongItem(
            id: row['id'] as String,
            title: row['title'] as String,
            artist: row['artist'] as String? ?? 'Unknown Artist',
            key: row['key'] as String? ?? 'C',
            ccli: row['ccli'] as String? ?? '',
            category: row['category'] as String? ?? 'Worship',
            sections: (json.decode(row['sections_json'] as String) as List<dynamic>)
                .map((e) => SongSection.fromJson(e as Map<String, dynamic>))
                .toList(),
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
        .replaceFirst(RegExp(r'^(Praise|Worship|Hymn|Special Song|Choruses|Praise Set)\s*:\s*', caseSensitive: false), '')
        .trim();

    final qLowerClean = cleanTitle.toLowerCase();
    final qLowerRaw = title.toLowerCase();

    // 1. Exact match on raw or cleaned title
    for (final s in _songs) {
      final sTitleLower = s.title.toLowerCase();
      if (sTitleLower == qLowerClean || sTitleLower == qLowerRaw) return s;
    }

    // 2. Contains match
    for (final s in _songs) {
      final sTitleLower = s.title.toLowerCase();
      if (sTitleLower.contains(qLowerClean) || qLowerClean.contains(sTitleLower)) {
        return s;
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
      final customLoaded = await _loadCustomSongs();
      _customSongs = customLoaded;

      await _initDatabase();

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
        final bundled = _queryInitialBundledSongs();
        // 3. Add bundled songs from SQLite SSOT
        for (final s in bundled) {
          _songMap[s.id] = s;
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

      final assetByteData = await rootBundle.load(AppAssets.worshipSongsDb);
      final bytes = assetByteData.buffer.asUint8List(
        assetByteData.offsetInBytes,
        assetByteData.lengthInBytes,
      );

      bool needsCopy = !dbFile.existsSync() || dbFile.lengthSync() != bytes.lengthInBytes;
      if (!needsCopy) {
        try {
          final existingBytes = await dbFile.readAsBytes();
          if (existingBytes.length != bytes.length ||
              existingBytes[24] != bytes[24] ||
              existingBytes[28] != bytes[28] ||
              existingBytes[32] != bytes[32]) {
            needsCopy = true;
          }
        } catch (_) {
          needsCopy = true;
        }
      }

      if (needsCopy) {
        await dbFile.writeAsBytes(bytes, flush: true);
      }

      try {
        _db = sqlite3.open(dbFile.path);
        _db!.execute("INSERT INTO songs_fts(songs_fts) VALUES('integrity-check');");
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
        await dbFile.writeAsBytes(bytes, flush: true);
        _db = sqlite3.open(dbFile.path);
      }

      // Initialize persistent background search worker isolate
      unawaited(SongSearchWorker.init(dbFile.path, _customSongs));
    } catch (e) {
      Logger.error('Failed to open worship_songs.db: $e');
    }
  }

  List<SongItem> _queryInitialBundledSongs({int limit = 500}) {
    if (_db == null) return [];
    try {
      final ResultSet result = _db!.select(
        'SELECT id, title, artist, key, ccli, category, sections_json FROM songs LIMIT ?',
        [limit],
      );

      return result.map((row) {
        final sectionsRaw = json.decode(row['sections_json'] as String) as List<dynamic>;
        final sections = sectionsRaw
            .map((e) => SongSection.fromJson(e as Map<String, dynamic>))
            .toList();

        return SongItem(
          id: row['id'] as String,
          title: row['title'] as String,
          artist: row['artist'] as String,
          key: (row['key'] as String?) ?? 'C',
          ccli: (row['ccli'] as String?) ?? '',
          category: (row['category'] as String?) ?? 'Worship',
          sections: sections,
        );
      }).toList();
    } catch (e) {
      Logger.error('Error querying bundled songs: $e');
      return [];
    }
  }

  /// Asynchronous song search executed in persistent background isolate (0ms UI thread overhead).
  Future<List<SongItem>> searchSongsAsync(String query, {String filter = 'all'}) async {
    final clean = query.trim();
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
      return SongSearchRanker.rankSongs(_customSongs, clean);
    }

    if (clean.isEmpty) {
      return List.from(_songs);
    }

    final qPrep = SongSearchRanker.prepareQuery(clean);
    final List<SongItem> candidates = [];
    final Set<String> matchedIds = {};

    // 1. Check custom songs
    for (final s in _customSongs) {
      final score = SongSearchRanker.scoreSong(
        title: s.title,
        artist: s.artist,
        sections: s.sections,
        queryLower: qPrep.queryLower,
        evalTokens: qPrep.evalTokens,
      );
      if (score > 0) {
        candidates.add(s);
        matchedIds.add(s.id);
      }
    }

    // 2. Query SQLite FTS5 for bundled library with BM25 ranking
    if (_db != null && qPrep.ftsTokens.isNotEmpty) {
      try {
        final ResultSet ftsRows = _db!.select('''
          SELECT s.id, s.title, s.artist, s.key, s.ccli, s.category, s.sections_json,
                 bm25(songs_fts, 20.0, 10.0, 1.0) as bm25_rank
          FROM songs_fts f
          JOIN songs s ON f.id = s.id
          WHERE songs_fts MATCH ?
          ORDER BY bm25_rank ASC
          LIMIT 100
        ''', [qPrep.ftsTokens]);

        for (final row in ftsRows) {
          final id = row['id'] as String;
          if (matchedIds.contains(id)) continue;
          matchedIds.add(id);

          final sectionsRaw = json.decode(row['sections_json'] as String) as List<dynamic>;
          final sections = sectionsRaw
              .map((e) => SongSection.fromJson(e as Map<String, dynamic>))
              .toList();

          candidates.add(SongItem(
            id: id,
            title: row['title'] as String,
            artist: row['artist'] as String,
            key: (row['key'] as String?) ?? 'C',
            ccli: (row['ccli'] as String?) ?? '',
            category: (row['category'] as String?) ?? 'Worship',
            sections: sections,
          ));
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
          evalTokens: qPrep.evalTokens,
        );
        if (score > 0) {
          candidates.add(s);
          matchedIds.add(s.id);
        }
      }
    }

    // 4. Rank all candidate matches with Title > Artist > Lyrics precedence
    return SongSearchRanker.rankSongs(candidates, clean);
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
          final sectionsRaw = json.decode(row['sections_json'] as String) as List<dynamic>;
          final sections = sectionsRaw
              .map((e) => SongSection.fromJson(e as Map<String, dynamic>))
              .toList();
          songs.add(SongItem(
            id: row['id'] as String,
            title: row['title'] as String,
            artist: row['artist'] as String? ?? 'Custom Artist',
            key: row['musical_key'] as String? ?? 'C',
            ccli: row['ccli'] as String? ?? '',
            category: row['category'] as String? ?? 'Custom',
            sections: sections,
          ));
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
    return _customSongs.any((s) => s.id == songId) || songId.startsWith('song-custom-');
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

    AppDatabase.instance.saveCustomSong(newSong);
    SongSearchWorker.syncCustomSongs(_customSongs);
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

    AppDatabase.instance.saveCustomSong(updated);
    SongSearchWorker.syncCustomSongs(_customSongs);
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

    AppDatabase.instance.deleteCustomSong(songId);
    SongSearchWorker.syncCustomSongs(_customSongs);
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
        final rawName =
            headerMatch.group(1) ?? headerMatch.group(2) ?? trimmed;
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
    return cleaned.split(' ').map((word) {
      if (word.isEmpty) return '';
      return word[0].toUpperCase() + word.substring(1);
    }).join(' ');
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
