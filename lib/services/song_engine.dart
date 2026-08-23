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

      // 2. Add defaults
      for (final s in defaultSongs) {
        _songMap[s.id] = s;
      }

      if (_db != null) {
        final bundled = _queryInitialBundledSongs();
        // 3. Add bundled songs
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

      if (!dbFile.existsSync() || dbFile.lengthSync() != bytes.lengthInBytes) {
        await dbFile.writeAsBytes(bytes, flush: true);
      }

      try {
        _db = sqlite3.open(dbFile.path);
        _db!.select('SELECT rowid FROM songs_fts LIMIT 1;');
      } catch (openErr) {
        Logger.error(
          'Corrupted songs database detected, restoring from asset: $openErr',
        );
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
      final qLower = clean.toLowerCase();
      return _customSongs.where((s) =>
        s.title.toLowerCase().contains(qLower) ||
        s.artist.toLowerCase().contains(qLower) ||
        s.sections.any((sec) => sec.lines.any((l) => l.toLowerCase().contains(qLower)))
      ).toList();
    }

    if (clean.isEmpty) {
      return List.from(_songs);
    }

    final List<SongItem> results = [];
    final Set<String> matchedIds = {};

    // 1. Search in custom songs first
    final qLower = clean.toLowerCase();
    for (final s in _customSongs) {
      if (s.title.toLowerCase().contains(qLower) ||
          s.artist.toLowerCase().contains(qLower) ||
          s.sections.any((sec) => sec.lines.any((l) => l.toLowerCase().contains(qLower)))) {
        results.add(s);
        matchedIds.add(s.id);
      }
    }

    // 2. Query SQLite FTS5 for bundled library
    if (_db != null) {
      try {
        // Prepare FTS5 query tokenized with wildcard
        final ftsTokens = clean
            .replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), ' ')
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .map((w) => '"$w"*')
            .join(' ');

        if (ftsTokens.isNotEmpty) {
          final ResultSet ftsRows = _db!.select('''
            SELECT s.id, s.title, s.artist, s.key, s.ccli, s.category, s.sections_json
            FROM songs_fts f
            JOIN songs s ON f.id = s.id
            WHERE songs_fts MATCH ?
            LIMIT 100
          ''', [ftsTokens]);

          for (final row in ftsRows) {
            final id = row['id'] as String;
            if (matchedIds.contains(id)) continue;
            matchedIds.add(id);

            final sectionsRaw = json.decode(row['sections_json'] as String) as List<dynamic>;
            final sections = sectionsRaw
                .map((e) => SongSection.fromJson(e as Map<String, dynamic>))
                .toList();

            results.add(SongItem(
              id: id,
              title: row['title'] as String,
              artist: row['artist'] as String,
              key: (row['key'] as String?) ?? 'C',
              ccli: (row['ccli'] as String?) ?? '',
              category: (row['category'] as String?) ?? 'Worship',
              sections: sections,
            ));
          }
        }
      } catch (e) {
        Logger.error('FTS search error: $e');
      }
    }

    // 3. Fallback check on in-memory default songs if needed
    for (final s in defaultSongs) {
      if (!matchedIds.contains(s.id) &&
          (s.title.toLowerCase().contains(qLower) ||
           s.artist.toLowerCase().contains(qLower))) {
        results.add(s);
        matchedIds.add(s.id);
      }
    }

    return results;
  }

  Future<List<SongItem>> _loadCustomSongs() async {
    try {
      final db = AppDatabase.instance;
      await db.init();

      final songs = db.getAllCustomSongs();
      if (songs.isNotEmpty) return songs;

      // Fallback for fresh installs: seed any initial template items
      for (final s in DatabaseSeeder.defaultCustomSongs) {
        db.saveCustomSong(s);
      }
      return db.getAllCustomSongs();
    } catch (e) {
      Logger.error('Error loading custom songs from SQLite: $e');
      return DatabaseSeeder.defaultCustomSongs;
    }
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
    final newSong = SongItem(
      id: 'song-custom-${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      artist: artist,
      key: key,
      category: category,
      sections: sections,
    );
    _customSongs.insert(0, newSong);
    _songs.insert(0, newSong);
    _songMap[newSong.id] = newSong;
    AppDatabase.instance.saveCustomSong(newSong);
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
    AppDatabase.instance.saveCustomSong(updated);
    SongSearchWorker.syncCustomSongs(_customSongs);
    return updated;
  }

  void deleteCustomSong(String songId) {
    _customSongs.removeWhere((s) => s.id == songId);
    _songs.removeWhere((s) => s.id == songId);
    _songMap.remove(songId);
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
        SongSection(
          name: 'Verse 2',
          lines: [
            'And when I think that God, His Son not sparing',
            'Sent Him to die, I scarce can take it in',
            'That on the Cross, my burden gladly bearing',
            'He bled and died to take away my sin',
          ],
        ),
        SongSection(
          name: 'Verse 3',
          lines: [
            'When Christ shall come, with shout of acclamation',
            'And take me home, what joy shall fill my heart',
            'Then I shall bow, in humble adoration',
            'And then proclaim: "My God, how great Thou art!"',
          ],
        ),
      ],
    ),
    SongItem(
      id: 'goodness-of-god',
      title: 'Goodness of God',
      artist: 'Bethel Music / Jenn Johnson',
      key: 'Ab',
      ccli: '7117726',
      category: 'Worship',
      sections: [
        SongSection(
          name: 'Verse 1',
          lines: [
            'I love You, Lord, for Your mercy never fails me',
            'All my days, I’ve been held in Your hands',
            'From the moment that I wake up until I lay my head',
            'Oh, I will sing of the goodness of God',
          ],
        ),
        SongSection(
          name: 'Chorus',
          lines: [
            'All my life You have been faithful',
            'All my life You have been so, so good',
            'With every breath that I am able',
            'Oh, I will sing of the goodness of God',
          ],
        ),
        SongSection(
          name: 'Verse 2',
          lines: [
            'I love Your voice, You have led me through the fire',
            'In darkest night, You are close like no other',
            'I’ve known You as a Father, I’ve known You as a Friend',
            'And I have lived in the goodness of God',
          ],
        ),
        SongSection(
          name: 'Bridge',
          lines: [
            'Your goodness is running after, it’s running after me',
            'Your goodness is running after, it’s running after me',
            'With my life laid down, I’m surrendered now, I give You everything',
            'Your goodness is running after, it’s running after me',
          ],
        ),
      ],
    ),
    SongItem(
      id: 'way-maker',
      title: 'Way Maker',
      artist: 'Sinach',
      key: 'E',
      ccli: '7115744',
      category: 'Worship',
      sections: [
        SongSection(
          name: 'Verse 1',
          lines: [
            'You are here, moving in our midst',
            'I worship You, I worship You',
            'You are here, working in this place',
            'I worship You, I worship You',
          ],
        ),
        SongSection(
          name: 'Chorus',
          lines: [
            'You are Way Maker, Miracle Worker',
            'Promise Keeper, Light in the darkness',
            'My God, that is who You are',
          ],
        ),
        SongSection(
          name: 'Verse 2',
          lines: [
            'You are here, touching every heart',
            'I worship You, I worship You',
            'You are here, healing every heart',
            'I worship You, I worship You',
          ],
        ),
        SongSection(
          name: 'Bridge',
          lines: [
            'Even when I don’t see it, You’re working',
            'Even when I don’t feel it, You’re working',
            'You never stop, You never stop working',
            'You never stop, You never stop working',
          ],
        ),
      ],
    ),
    SongItem(
      id: '10000-reasons',
      title: '10,000 Reasons (Bless The Lord)',
      artist: 'Matt Redman',
      key: 'G',
      ccli: '6016351',
      category: 'Worship',
      sections: [
        SongSection(
          name: 'Chorus',
          lines: [
            'Bless the Lord, O my soul, O my soul',
            'Worship His holy name',
            'Sing like never before, O my soul',
            'I’ll worship Your holy name',
          ],
        ),
        SongSection(
          name: 'Verse 1',
          lines: [
            'The sun comes up, it’s a new day dawning',
            'It’s time to sing Your song again',
            'Whatever may pass, and whatever lies before me',
            'Let me be singing when the evening comes',
          ],
        ),
        SongSection(
          name: 'Verse 2',
          lines: [
            'You’re rich in love, and You’re slow to anger',
            'Your name is great, and Your heart is kind',
            'For all Your goodness I will keep on singing',
            'Ten thousand reasons for my heart to find',
          ],
        ),
        SongSection(
          name: 'Verse 3',
          lines: [
            'And on that day when my strength is failing',
            'The end draws near and my time has come',
            'Still my soul will sing Your praise unending',
            'Ten thousand years and then forevermore',
          ],
        ),
      ],
    ),
    SongItem(
      id: 'in-christ-alone',
      title: 'In Christ Alone',
      artist: 'Keith Getty & Stuart Townend',
      key: 'D',
      ccli: '3350395',
      category: 'Hymn',
      sections: [
        SongSection(
          name: 'Verse 1',
          lines: [
            'In Christ alone my hope is found,',
            'He is my light, my strength, my song;',
            'This Cornerstone, this solid Ground,',
            'Firm through the fiercest drought and storm.',
          ],
        ),
        SongSection(
          name: 'Verse 2',
          lines: [
            'In Christ alone! Who took on flesh,',
            'Fullness of God in helpless babe!',
            'This gift of love and righteousness,',
            'Scorned by the ones He came to save.',
          ],
        ),
        SongSection(
          name: 'Verse 3',
          lines: [
            'There in the ground His body lay,',
            'Light of the world by darkness slain:',
            'Then bursting forth in glorious Day',
            'Up from the grave He rose again!',
          ],
        ),
        SongSection(
          name: 'Verse 4',
          lines: [
            'No guilt in life, no fear in death,',
            'This is the power of Christ in me;',
            'From life’s first cry to final breath,',
            'Jesus commands my destiny.',
          ],
        ),
      ],
    ),
    SongItem(
      id: 'great-is-thy-faithfulness',
      title: 'Great Is Thy Faithfulness',
      artist: 'Thomas Chisholm',
      key: 'D',
      ccli: '18706',
      category: 'Hymn',
      sections: [
        SongSection(
          name: 'Verse 1',
          lines: [
            'Great is Thy faithfulness, O God my Father,',
            'There is no shadow of turning with Thee;',
            'Thou changest not, Thy compassions, they fail not',
            'As Thou hast been Thou forever wilt be.',
          ],
        ),
        SongSection(
          name: 'Chorus',
          lines: [
            'Great is Thy faithfulness! Great is Thy faithfulness!',
            'Morning by morning new mercies I see;',
            'All I have needed Thy hand hath provided—',
            'Great is Thy faithfulness, Lord, unto me!',
          ],
        ),
        SongSection(
          name: 'Verse 2',
          lines: [
            'Summer and winter, and springtime and harvest,',
            'Sun, moon and stars in their courses above,',
            'Join with all nature in manifold witness',
            'To Thy great faithfulness, mercy and love.',
          ],
        ),
        SongSection(
          name: 'Verse 3',
          lines: [
            'Pardon for sin and a peace that endureth,',
            'Thine own dear presence to cheer and to guide;',
            'Strength for today and bright hope for tomorrow,',
            'Blessings all mine, with ten thousand beside!',
          ],
        ),
      ],
    ),
    SongItem(
      id: 'it-is-well',
      title: 'It Is Well With My Soul',
      artist: 'Horatio Spafford',
      key: 'C',
      ccli: '25376',
      category: 'Hymn',
      sections: [
        SongSection(
          name: 'Verse 1',
          lines: [
            'When peace like a river, attendeth my way,',
            'When sorrows like sea billows roll;',
            'Whatever my lot, Thou hast taught me to say,',
            'It is well, it is well, with my soul.',
          ],
        ),
        SongSection(
          name: 'Chorus',
          lines: [
            'It is well (It is well),',
            'With my soul (With my soul),',
            'It is well, it is well with my soul.',
          ],
        ),
        SongSection(
          name: 'Verse 2',
          lines: [
            'Though Satan should buffet, though trials should come,',
            'Let this blest assurance control,',
            'That Christ has regarded my helpless estate,',
            'And hath shed His own blood for my soul.',
          ],
        ),
        SongSection(
          name: 'Verse 3',
          lines: [
            'And Lord, haste the day when my faith shall be sight,',
            'The clouds be rolled back as a scroll;',
            'The trump shall resound, and the Lord shall descend,',
            'Even so, it is well with my soul.',
          ],
        ),
      ],
    ),
    SongItem(
      id: 'jesus-we-are-here-patrick-matsikenyiri',
      title: 'Jesus, We Are Here',
      artist: 'Patrick Matsikenyiri',
      key: 'F',
      ccli: '',
      category: 'Hymn',
      sections: [
        SongSection(
          name: 'Verse 1',
          lines: [
            'Jesus, we are here',
            'Jesus, we are here',
            'Jesus, we are here',
            'We are here for You',
          ],
        ),
        SongSection(
          name: 'Verse 2',
          lines: [
            'Saviour, we are here',
            'Saviour, we are here',
            'Saviour, we are here',
            'We are here for You',
          ],
        ),
        SongSection(
          name: 'Verse 3',
          lines: [
            'Master, we are here',
            'Master, we are here',
            'Master, we are here',
            'We are here for You',
          ],
        ),
        SongSection(
          name: 'Verse 4',
          lines: [
            'Spirit, we are here',
            'Spirit, we are here',
            'Spirit, we are here',
            'We are here for You',
          ],
        ),
        SongSection(
          name: 'Verse 5',
          lines: [
            'Healer, we are here',
            'Healer, we are here',
            'Healer, we are here',
            'We are here for You',
          ],
        ),
      ],
    ),
    SongItem(
      id: 'i-worship-you-great-i-am-sinach',
      title: 'I Worship You Great I Am',
      artist: 'Sinach',
      key: 'Eb',
      ccli: '7115745',
      category: 'Worship',
      sections: [
        SongSection(
          name: 'Verse',
          lines: [
            'I worship You, Great I Am',
            'You are mighty in this place',
            'I worship You, Prince of Peace',
            'You are the strong and breasted One',
          ],
        ),
        SongSection(
          name: 'Chorus',
          lines: [
            'I lift my hands in worship',
            'As I sing praises to Your name',
            'I lift my hands in worship',
            'As I sing praises to Your name',
          ],
        ),
        SongSection(
          name: 'Bridge',
          lines: [
            'I love You, Lord',
            'I love You, Lord',
            'I give You praise',
            'I give You praise',
          ],
        ),
        SongSection(
          name: 'Outro',
          lines: [
            'I worship You',
            'I worship You',
            'I worship You, Great I Am',
          ],
        ),
      ],
    ),
    SongItem(
      id: 'zoe-the-life-of-christ-odunayo-adebayo',
      title: 'Zoe (The Life of Christ)',
      artist: 'Odunayo Adebayo ft. Pastor Emmanuel Iren',
      key: 'G',
      ccli: '',
      category: 'Worship',
      sections: [
        SongSection(
          name: 'Intro',
          lines: [
            'This life that I have is the life of God in me',
            'This life that I have is the life of Christ',
            'This joy that I have is the joy of the Holy Ghost',
          ],
        ),
        SongSection(
          name: 'Verse',
          lines: [
            'I’m the image of the loving God',
            'He gave me a priceless gift, the Holy Ghost',
            'Through me, God is revealed',
            'I am saved eternally in Christ',
          ],
        ),
        SongSection(
          name: 'Chorus',
          lines: [
            'I have Zoe, I have Zoe',
            'The Spirit of God lives inside of me',
            'I have Zoe, I have Zoe',
            'The life of Christ is what I have',
          ],
        ),
        SongSection(
          name: 'Chorus 2',
          lines: [
            'I have Zoe (It’s the God kind of life)',
            'I have Zoe (It’s the God kind of life)',
            'The Spirit of God lives inside of me',
            'Zoe, Zoe, Zoe, Zoe',
          ],
        ),
        SongSection(
          name: 'Bridge',
          lines: [
            'This life that I have is the life of Christ in me',
            'This life that I have is the life of God',
            'This life that I have is the life of Christ in me',
            'This life that I have is the life of God',
          ],
        ),
        SongSection(
          name: 'Vamp',
          lines: [
            'Power of the Holy Ghost is living in me',
            'Power in Zoe, Healing in Zoe',
            'Favour in Zoe, Direction in Zoe',
            'Zoe, Zoe, Zoe, Zoe',
          ],
        ),
      ],
    ),
    SongItem(
      id: 'alleluia-benny-hinn',
      title: 'Alleluia',
      artist: 'Benny Hinn',
      key: 'Eb',
      ccli: '16811',
      category: 'Worship',
      sections: [
        SongSection(
          name: 'Verse 1',
          lines: [
            'Alleluia',
            'Alleluia',
            'Alleluia',
            'Alleluia',
          ],
        ),
        SongSection(
          name: 'Verse 2',
          lines: [
            'You are Holy',
            'You are Holy',
            'You are Holy',
            'You are Holy',
          ],
        ),
        SongSection(
          name: 'Verse 3',
          lines: [
            'He is Lord',
            'He is Lord',
            'He is Lord',
            'He is Lord',
          ],
        ),
        SongSection(
          name: 'Verse 4',
          lines: [
            'He is risen',
            'He is risen',
            'He is risen',
            'He is risen',
          ],
        ),
        SongSection(
          name: 'Outro',
          lines: [
            'Alleluia',
            'Alleluia',
            'Alleluia',
            'Alleluia',
          ],
        ),
      ],
    ),
    SongItem(
      id: 'you-are-yahweh-steve-crown',
      title: 'You Are Yahweh',
      artist: 'Steve Crown',
      key: 'G',
      ccli: '7132962',
      category: 'Worship',
      sections: [
        SongSection(
          name: 'Verse',
          lines: [
            'You are the God who was, who is and is to come',
            'Jesus, Jesus',
            'And in You I trust, my life is in Your hands',
            'Jesus, Jesus, You are the miracle-working God',
          ],
        ),
        SongSection(
          name: 'Chorus',
          lines: [
            'You are Yahweh, eh-eh-eh',
            'You are Yahweh',
            'You are Yahweh, eh-eh-eh',
            'You are Yahweh',
          ],
        ),
        SongSection(
          name: 'Chorus 2',
          lines: [
            'You are Yahweh, Alpha and Omega',
            'You are Yahweh, Alpha and Omega',
            'You are Yahweh, Alpha and Omega',
            'You are Yahweh, Alpha and Omega',
          ],
        ),
        SongSection(
          name: 'Bridge',
          lines: [
            'We reverence You, Lord',
            'You are Yahweh, Alpha and Omega',
            'You are Yahweh, Alpha and Omega',
            'Alpha, Alpha, Alpha and Omega',
          ],
        ),
        SongSection(
          name: 'Outro',
          lines: [
            'You are Yahweh, eh-eh-eh',
            'You are Yahweh',
            'You are Yahweh, Alpha and Omega',
            'You are Yahweh, Alpha and Omega',
          ],
        ),
      ],
    ),
    SongItem(
      id: 'you-are-the-mighty-god-the-great-i-am',
      title: 'You Are the Mighty God (The Great I Am)',
      artist: 'Nigerian Praise / Worship Chorus',
      key: 'F',
      ccli: '',
      category: 'Praise',
      sections: [
        SongSection(
          name: 'Chorus',
          lines: [
            'You are the Mighty God',
            'The Great I Am',
            'Hallelujah, Hallelujah',
            'You are the Mighty God',
            'The Great I Am',
            'Hallelujah, Hallelujah',
          ],
        ),
        SongSection(
          name: 'Refrain',
          lines: [
            'Hallelujah, Hallelujah',
            'Hallelujah, Hallelujah',
            'Hallelujah, Hallelujah',
            'Hallelujah, Hallelujah',
          ],
        ),
        SongSection(
          name: 'Choruses',
          lines: [
            'You are the Mighty God',
            'The Great I Am',
            'Hallelujah, Hallelujah',
            'Hallelujah, Hallelujah',
          ],
        ),
      ],
    ),
    SongItem(
      id: 'osuba-re-olorun-to-lagbara',
      title: 'Ọlọ́run Tó Lágbára (Ọ̀ṣùbà Rẹ̀ Mà Ré)',
      artist: 'Yoruba Worship / Praise Chorus',
      key: 'F',
      ccli: '',
      category: 'Worship',
      sections: [
        SongSection(
          name: 'Chorus',
          lines: [
            'Ọlọ́run tó lágbára o (The God that is all-powerful)',
            'Ọ̀ṣùbà rẹ̀ mà ré o e (Your worship and homage is fitting)',
            'Eh eh eh, ọ̀ṣùbà rẹ̀ mà ré o e (Your worship is fitting)',
            'Ọ̀ṣùbà rẹ̀ mà ré o e (We bow in reverence to You)',
          ],
        ),
        SongSection(
          name: 'Verse 1',
          lines: [
            'Ọba adakẹ́dájọ́ (The King who judges with silent wisdom)',
            'Ọba olùdáàbòbò mi (The King, my protector and shield)',
            'Mo gbé ìbà fún Ọ o (I bring my deepest reverence to You)',
            'Ọ̀ṣùbà rẹ̀ mà ré o e (Your praise is well deserved)',
          ],
        ),
        SongSection(
          name: 'Verse 2',
          lines: [
            'Mo forí balẹ̀ fún Ọba ayérayé (I bow before the Eternal King)',
            'Kábíyèsí, Olódùmarè (Unquestionable Majesty, Almighty God)',
            'Mo gbé ìbà fún Ọ o (I bring my reverence to You)',
            'Ọ̀ṣùbà rẹ̀ mà ré o e (We bow in adoration)',
          ],
        ),
        SongSection(
          name: 'Refrain',
          lines: [
            'Ọ̀ṣùbà rẹ̀ mà ré o e (Your worship is fitting)',
            'Ọ̀ṣùbà rẹ̀ mà ré o e (Your worship is fitting)',
            'Eh eh eh, ọ̀ṣùbà rẹ̀ mà ré o e',
            'Ọ̀ṣùbà rẹ̀ mà ré o e',
          ],
        ),
      ],
    ),
    SongItem(
      id: 'na-you-be-god-tim-godfrey',
      title: 'Na You Be God',
      artist: 'Tim Godfrey & Xtreme feat. Eben, Ccioma',
      key: 'Ab',
      ccli: '',
      category: 'Praise',
      sections: [
        SongSection(
          name: 'Intro',
          lines: [
            'Ị bụ Chukwu, Ị bụghị mmadụ (You are God, You are not a man)',
            'Ị bụ Chukwu, Ị bụghị mmadụ (You are God, You are not a man)',
            'Ị bụ Chukwu, Ị bụghị mmadụ (You are God, You are not a man)',
            'Ị bụ Chukwu, Ị bụghị mmadụ (You are God, You are not a man)',
          ],
        ),
        SongSection(
          name: 'Chorus',
          lines: [
            'Na You be God, Almighty God',
            'You no be man oh, You no be man oh',
            'Nara ekele (Receive praise), nara otuto (Receive glory)',
            'Ome mma (The Doer of good)',
          ],
        ),
        SongSection(
          name: 'Chorus 2',
          lines: [
            'Nanị Gị ka m ga-efe (You alone will I serve)',
            'A ga m aja Gị mma (I will praise Your name)',
            'Site na ebighebi (From everlasting)',
            'Ebighebi ruo na ebighebi (Everlasting to everlasting)',
          ],
        ),
        SongSection(
          name: 'Verse 1',
          lines: [
            'Ancient of days, You never ever change oh',
            'Ị dịghị agbanwe agbanwe (You never change)',
            'Ị dịghị agbanwe agbanwe (You never change)',
            'You are the same yesterday, today and forever',
          ],
        ),
        SongSection(
          name: 'Verse 2',
          lines: [
            'From age to age Lord, You remain the same',
            'Ị dịghị agbanwe agbanwe (You never change)',
            'Ị dịghị agbanwe agbanwe (You never change)',
            'Na You be God, Almighty God',
          ],
        ),
      ],
    ),
    SongItem(
      id: 'odighi-onye-gi-na-ya-na-achi-eze',
      title: 'Ọ Dịghị Onye Gị Na Ya Na-achị Eze',
      artist: 'Chinyere Udoma / Chioma Jesus',
      key: 'F',
      ccli: '',
      category: 'Worship',
      sections: [
        SongSection(
          name: 'Chorus',
          lines: [
            'Eze, Eze ndị eze n’ezo n’okpuru Ya (King, under whose authority all kings bow)',
            'Ọ dịghị onye Gị na ya na-achị eze (No one reigns on the throne with You)',
            'N’elu igwe, n’elu ụwa, naanị Gị bụ ọkaaka (In heaven and on earth, only You are Almighty)',
            'Ọ dịghị onye Gị na ya na-achị eze (No one compares with You in kingship)',
          ],
        ),
        SongSection(
          name: 'Verse 1',
          lines: [
            'Ọ dịghị onye Gị na ya na-achị eze (No one rules with You on the throne)',
            'Ọ dịghị onye Gị na ya na-achị eze (You share Your majesty with no man)',
            'N’elu igwe, n’elu ụwa, naanị Gị bụ Chineke (In heaven and on earth, You alone are God)',
            'Ọ dịghị onye Gị na ya na-achị eze (No one reigns as King with You)',
          ],
        ),
        SongSection(
          name: 'Verse 2',
          lines: [
            'Onye nwe anyị, Onye nzọpụta (Our Sovereign Lord, our Deliverer)',
            'Ebube dike na agha (The Glorious Warrior in battle)',
            'Ihe I kwuru ka I na-eme (What You say is what You do)',
            'Ọ dịghị onye Gị na ya na-achị eze (No one reigns as King with You)',
          ],
        ),
        SongSection(
          name: 'Refrain',
          lines: [
            'Ọ dịghị onye Gị na ya na-achị eze (No one reigns with You)',
            'Ọ dịghị onye Gị na ya na-achị eze (No one rules with You)',
            'Ọ dịghị onye, ọ dịghị onye (There is no one, no one else)',
            'Ọ dịghị onye Gị na ya na-achị eze (No one reigns as King with You)',
          ],
        ),
      ],
    ),
  ];
}
