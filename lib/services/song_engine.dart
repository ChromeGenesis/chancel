import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart';
import 'app_assets.dart';
import 'asset_db_bootstrap.dart';
import '../models/models.dart';
import 'artist_directory.dart';
import 'database/app_database.dart';
import 'extension_cache.dart';
import 'extension_service.dart';
import 'logger.dart';
import 'song_engine_isolate.dart';
import 'song_search_fuzzy.dart';
import 'song_search_ranker.dart';

final RegExp _titlePrefixPattern = RegExp(
  r'^(Praise|Worship|Hymn|Special Song|Choruses|Praise Set)\s*:\s*',
  caseSensitive: false,
);
final RegExp _syntheticIdChars = RegExp(r'[^a-zA-Z0-9]');

/// Result of [SongEngine.searchSongsAsync].
///
/// [fuzzy] is true when the typo-tolerant metadata pass supplied the songs
/// because the exact search found nothing. The library surface uses it to
/// explain the list and to avoid arming a guessed first result.
class SongSearchResult {
  final List<SongItem> songs;
  final bool fuzzy;

  const SongSearchResult(this.songs, {this.fuzzy = false});
}

class SongEngine {
  static final SongEngine instance = SongEngine._();

  /// Bump whenever assets/data/worship_songs.db is regenerated so existing
  /// installs re-copy the bundled database. Without a bump, launches keep the
  /// existing local copy — which is what keeps startup fast (no 21 MB asset
  /// decompression) and preserves locally-written song_usage / trigram data.
  /// v39 (UNSHIPPED since v35): rebuilt Intentional, I'll Be Here, Save Me
  /// Now, Like A Shepherd, Let The Redeemed, Here Is My Heart; deleted 5
  /// Deluge metal rows; restored My Name Iz; + 39 hymns in songs table
  /// only (8: How Great, Be Thou My Vision, Thousand Tongues, Nearer, To
  /// God Be the Glory, Rock of Ages, Abide, Crown Him; 15: Count Your
  /// Blessings, Solid Rock, Take My Life, Leaning, Higher Ground, Trust
  /// and Obey, I Have Decided, Jesus Paid It All, I Need Thee, Sweet
  /// Hour, Have Thine Own Way, Draw Me Nearer, He Leadeth Me, O Happy
  /// Day, When We All Get to Heaven; 16: And Can It Be, Love Divine,
  /// Rejoice the Lord Is King, Onward, Stand Up, Church’s One Foundation,
  /// Faith of Our Fathers, O Jesus I Have Promised, Guide Me, O Worship
  /// the King, Praise My Soul, Joyful Joyful, All Creatures, Come
  /// Christians, Jesus Shall Reign, Glorious Things).
  /// v40 (UNSHIPPED): verified Always God vs Genius + CeeNaija (intro
  /// gains missing "Nothing changes You", + Bridge + Outro) and El Elyon
  /// vs gospelsongs (chorus verbatim, + "His El Elohe Israel" Vamp).
  /// v41 (UNSHIPPED): Amanam glosses verified across owwire + text-pesenok
  /// + peakd + HOR Uyo + phrasebooks (Amanam = "You've done well", Eyen
  /// Abasi = "Child of God", sosongo = "thank You"); Verse 2/3 Efik
  /// stanzas left unglossed, no published meaning exists.
  /// v42 (UNSHIPPED): dropped junk credit lines (God With Us, I Testify
  /// Today), the stray "Refrão:" label, and fixed Ím/Your's/You'rs typos;
  /// re-synced 24 stale custom twins from the songs SSOT (incl. xN-marker
  /// variants, which violate the no-markers rule).
  /// v43 (UNSHIPPED): Yoruba wave-1 glosses (Ope, Iwo Nikan, Olorun t'o da,
  /// Oluwa E Tobi, Eshe Oluwa, Eledumare, Olorun-GUC); ported 228 v32
  /// custom-twin glosses into songs rows; added Anyi N'aja Gi Mma (Kachi
  /// Mozie) with its published line-aligned Igbo translation.
  /// v44 (UNSHIPPED): added 4 more Kachi Mozie Igbo songs with published
  /// translations (I Kwesiri Ekwesi, I Bu Chi M, Tuwara Ya Mma Mma/Ebube,
  /// Ihe Nile Banyere M + Too Ya); Odighi Onye Yiri Ya skipped, its page
  /// carries no lyrics.
  /// v45 (UNSHIPPED): translated 250+ lines — Hebrew liturgy wave
  /// (verse-sourced: Hodu, Baruch haba, Shema, Mikamocha, Bar'chu, Kadosh,
  /// names lexicon), Yoruba wave-2 (Kabiyesi, Ogo, Dansaki, Eshe, Olodumare,
  /// Osuba ma re, Agidigba), Efik wave-1 (title/v32-compositional glosses,
  /// Amanam mixed lines, 10 custom one-liners); harmonized 138 twin lines
  /// (punct convention + xN markers + duplication cleanup).
  /// v46 (UNSHIPPED): Igbo wave — Eze/Onye/Otuto/Nara/Odogwu/Chukwu-Okike/
  /// Bulie/Mma/Ekwueme/Ebezina/Ibuka/Agunechemba/Edisana/Idi-ebube vocab
  /// verified across Ekwueme, Onememma, Idinma, Chidinma, EKPERE, Baylor.
  /// v47 (UNSHIPPED): Efik wave-2 (Bor Ekom full chorus, Afo/ Ami/ Bo lines,
  /// K'edi Obong hymnbook typo fixes, Akanam verified complete) + Yoruba
  /// wave-3 (Dansaki, Ijoba, Arugbo, I-Get-Backing, Iba, Bukole) + Spanish/
  /// French wave (in-song English twins, feurza/our-my/... typo fixes).
  /// v48 (UNSHIPPED): final micro-glosses (Onye oma, Nara x3, Awon-Angeli
  /// outro twin-sync).
  /// v49 (UNSHIPPED): added Jesus Is Lord (PITA), lyrics verbatim across
  /// lyrics.com (LyricFind) + lyricsondemand.
  /// v50 (UNSHIPPED): added Ascend (Victoria Orenze ft. Nathaniel Bassey),
  /// full lyrics CeeNaija + 6 corroborating lyric sites.
  /// v51 (UNSHIPPED): added Create in Me a Clean Heart (Donnie McClurkin),
  /// verbatim across Genius + sifalyrics (Keith Green row is a different
  /// song, kept separate).
  /// v52 (UNSHIPPED): added Mercy Said No (CeCe Winans, Genius + sifalyrics)
  /// and Rahama (Kaestrings, africangospellyrics inline Hausa glosses +
  /// Genius Live corroboration).
  /// v53 (UNSHIPPED): added We Wait on You (Steve Crown, sectioned sifalyrics
  /// + 8 corroborating lyric sites).
  /// v54 (UNSHIPPED): expanded Songs of Sons (Asher Ruona) with the published
  /// walk-with-me cycle + echo-finale Response (sunadomusic).
  /// v57 (UNSHIPPED): shipped catalog is metadata-only — title, artist, key,
  /// CCLI and category, with empty lyric sections. Lyrics come from installed
  /// lyrics extensions; additional songs come from song extensions.
  /// v58 (UNSHIPPED): removed 27 non-Nigerian-language and obscure Hausa rows;
  /// the extension catalog received the same removals.
  static const int _kWorshipSongsDbVersion = 58;

  Database? _db;
  String? _dbPath;
  List<SongItem> _songs = [];
  List<SongItem> _customSongs = [];
  List<SongItem> _extensionLibrary = const [];
  List<SongItem> _bundledSongsForRebuild = const [];
  bool _extensionListenerAttached = false;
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

  /// Test hook: replaces the in-memory library without touching SQLite so
  /// unit tests can exercise search/filter paths (title index and songs view
  /// rebuild lazily on next access, exactly like after loadSongsAsync).
  void debugSetSongs(List<SongItem> songs) {
    _songs = List.of(songs);
    _songMap.clear();
    for (final s in _songs) {
      _songMap[s.id] = s;
    }
    _titleIndexSource = null;
    _songsViewSource = null;
  }

  /// Library rows were inserted/updated/removed in place. The title index and
  /// the empty-query view cache by list identity, and the list identity does
  /// not change on mutation — without this a new custom song was invisible to
  /// title resolution and to the unfiltered shelf until the next full load.
  void _invalidateLibraryViews() {
    _titleIndexSource = null;
    _songsViewSource = null;
    _libraryLyricKeysDirty = true;
    _libraryByLyricKeyCache = null;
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

  // Decode cache for the main-isolate FTS fallback path; see
  // [SongDecodeCache]. The worker keeps its own copy on its side, so both ends
  // of a search reuse decoded lyrics instead of re-parsing them per keystroke.
  final SongDecodeCache _decodeCache = SongDecodeCache();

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

  /// Live usage tally per song id (times fired + epoch ms of the last firing),
  /// as mirrored from the `song_usage` table. The library's Most Used and
  /// Recent shelves read this; nothing else should.
  Map<String, ({int count, int lastUsed})> get usageCounts =>
      Map.unmodifiable(_usageCounts);

  /// Times [songId] has been fired live (0 when never used).
  int usageCountFor(String songId) => _usageCounts[songId]?.count ?? 0;

  /// Epoch milliseconds of the last live firing (0 when never used).
  int lastUsedAtFor(String songId) => _usageCounts[songId]?.lastUsed ?? 0;

  /// User-visible library notice (null = none). Set when the song library
  /// self-heals from a corrupt copy or ends up degraded, so the silent
  /// fallbacks below can never strand the UI on a partial library again.
  /// Rendered and dismissed by the songs screen; services only ever set it.
  final ValueNotifier<String?> libraryNotice = ValueNotifier<String?>(null);

  /// New songs an extension supplies as lyric-only entries. They are offered
  /// here instead of entering the library silently; Settings shows the same
  /// offer on the extension card.
  final ValueNotifier<List<ExtensionLibraryOffer>> extensionOffers =
      ValueNotifier(const []);

  /// Whether the song shelf should adopt [incoming] as its selection.
  ///
  /// Selection is id based, but an extension row resolves its lyrics
  /// asynchronously under the same id. Dropping those updates left the
  /// sections pane blank (title plus a "0" badge) until the operator selected
  /// a different song and came back, because only the second update arrived
  /// while another id was current. A content-less update must still never
  /// replace a row that already has lyrics.
  static bool shouldAdoptSelection(SongItem? current, SongItem incoming) {
    if (current == null || current.id != incoming.id) return true;
    if (identical(current, incoming)) return false;
    return incoming.sections.isNotEmpty;
  }

  /// Extension library rows carry only metadata; load their full lyrics from
  /// the local cache when the operator actually opens one.
  Future<SongItem> resolveForDisplay(SongItem song) async {
    if (song.sections.isNotEmpty) return song;

    SongItem? resolved;
    final separator = song.id.indexOf(':');
    if (separator > 0) {
      final extensionId = song.id.substring(0, separator);
      resolved = await ExtensionService.instance.getSong(
        extensionId,
        song.id.substring(separator + 1),
      );
      if (resolved == null &&
          ExtensionService.instance.syncStatus(extensionId).state ==
              ExtensionSyncState.failed) {
        // A silent empty lyric view was the worst part of extension
        // onboarding: point at the pane that can actually retry the download.
        libraryNotice.value =
            'This song comes from an extension whose content failed to '
            'download. Open Settings → Extensions to retry.';
      }
    } else {
      // Bundled rows carry metadata only. Ask an installed lyrics extension
      // to fill the text, then keep the result for this session.
      final text = await ExtensionService.instance.lyricsFor(
        song.title,
        song.artist,
      );
      if (text != null && text.trim().isNotEmpty) {
        resolved = SongItem(
          id: song.id,
          title: song.title,
          artist: song.artist,
          key: song.key,
          ccli: song.ccli,
          category: song.category,
          sections: parseLyricsToSections(text),
        );
      }
    }

    if (resolved == null) return song;
    _songMap[resolved.id] = resolved;
    return resolved;
  }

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
    final cleanTitle = title.replaceFirst(_titlePrefixPattern, '').trim();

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
      id: 'song_synthetic_${cleanTitle.replaceAll(_syntheticIdChars, '_').toLowerCase()}',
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
    // Offline bootstrap before loadSongsAsync finishes: the two default
    // hymns below exist ONLY here — they are not in the bundled DB's
    // `songs` table (checked 2026-09-22; the DB ships 4 other Amazing
    // Grace renditions). They vanish from the library once the SQLite
    // load replaces [_songs], which is intended: the bundled library is
    // the real content. If you ever want these shipped permanently, add
    // them to the asset DB per AGENTS.md §2 instead of growing this list.
    for (final s in defaultSongs) {
      _songMap[s.id] = s;
    }
    _songs = List.from(defaultSongs);
  }

  Future<void> init() async {
    if (!_extensionListenerAttached) {
      ExtensionService.instance.addListener(_onExtensionsChanged);
      _extensionListenerAttached = true;
    }
    await loadSongsAsync();
  }

  /// Transaction-consistent snapshot of the local song database.
  ///
  /// The DB can be open while a manual or automatic backup runs, so copying
  /// the file directly would risk a half-written page. `VACUUM INTO` gives
  /// the backup service a clean, single-file copy.
  Future<void> backupTo(String path) async {
    final db = _db;
    if (db == null) throw StateError('SongEngine is not initialized');
    final target = File(path);
    if (target.existsSync()) await target.delete();
    db.execute("VACUUM INTO '${path.replaceAll("'", "''")}'");
  }

  /// Extensions can be installed or toggled while the app is open.
  void _onExtensionsChanged() {
    if (!_isLoaded) return;
    unawaited(_reloadExtensionLibrary());
  }

  Future<void> _reloadExtensionLibrary() async {
    await ExtensionService.instance.init();
    _extensionLibrary = await ExtensionService.instance.librarySongs(
      excludeLibrary: _currentLibraryLyricKeys,
    );
    _rebuildIndex([..._bundledSongsForRebuild, ..._extensionLibrary]);
    await _refreshExtensionOffers();
  }

  /// Recomputes which extensions have lyric-only songs the operator has not
  /// added. Cheap: the caches answer from local SQLite and nothing downloads.
  Future<void> _refreshExtensionOffers() async {
    try {
      extensionOffers.value = await ExtensionService.instance
          .pendingLyricSongOffers(
            excludeLibrary: _currentLibraryLyricKeys,
            includePrompted: true,
          );
    } catch (e) {
      Logger.warning('Could not build extension song offers: $e');
    }
  }

  /// Adds every new song the extension offers, then reloads the library.
  Future<int> includeExtensionOffer(ExtensionLibraryOffer offer) async {
    final added = await ExtensionService.instance.includeLyricSongs(
      offer.extensionId,
      excludeLibrary: _currentLibraryLyricKeys,
    );
    await _reloadExtensionLibrary();
    return added;
  }

  /// Declines this content revision; it will be offered again only after the
  /// extension ships new content.
  Future<void> dismissExtensionOffer(ExtensionLibraryOffer offer) async {
    await ExtensionService.instance.dismissLyricSongOffer(offer.extensionId);
    await _refreshExtensionOffers();
  }

  /// Songs the app already owns (bundled catalog + saved songs), keyed the
  /// same way a lyrics extension keys its entries. A lyrics entry that matches
  /// one of these is text for that song; anything else is a new song the
  /// extension supplies and is offered to the operator.
  ///
  /// Cached: search rebuilds its filters on every keystroke, and normalizing
  /// the whole catalog each time would cost more than the query.
  Set<String> _libraryLyricKeys = const {};
  bool _libraryLyricKeysDirty = true;

  /// Library lyric keys for extension exclusion, recomputed only when the
  /// library actually changed. Eager recomputation on every custom-song save
  /// normalized 4,453 songs' lyrics inside the save tap.
  Set<String> get _currentLibraryLyricKeys {
    if (_libraryLyricKeysDirty) {
      _libraryLyricKeys = _computeLibraryLyricKeys();
      _libraryLyricKeysDirty = false;
    }
    return _libraryLyricKeys;
  }

  Set<String> _computeLibraryLyricKeys() => {
    for (final song in [..._customSongs, ..._bundledSongsForRebuild])
      ExtensionCache.lyricKey(song.title, song.artist),
  };

  /// Library songs by the same key a lyrics extension uses, so a lyric-text
  /// hit can be resolved to the song the operator already owns. Built lazily
  /// and dropped whenever the library changes.
  Map<String, SongItem>? _libraryByLyricKeyCache;

  Map<String, SongItem> get _libraryByLyricKey {
    final cached = _libraryByLyricKeyCache;
    if (cached != null) return cached;
    final map = <String, SongItem>{};
    for (final song in _songs) {
      map.putIfAbsent(
        ExtensionCache.lyricKey(song.title, song.artist),
        () => song,
      );
    }
    return _libraryByLyricKeyCache = map;
  }

  Future<void>? _loadSongsFuture;

  /// Loads the library once. Three call sites (startup splash, the operator
  /// console and the Songs view) can race; they used to start overlapping
  /// database loads and extension inits.
  Future<void> loadSongsAsync() {
    if (_isLoaded) return Future.value();
    final inFlight = _loadSongsFuture;
    if (inFlight != null) return inFlight;
    final future = _loadSongs();
    _loadSongsFuture = future.whenComplete(() {
      if (!_isLoaded) _loadSongsFuture = null;
    });
    return _loadSongsFuture!;
  }

  Future<void> _loadSongs() async {
    try {
      await _initDatabase();

      final customLoaded = await _loadCustomSongs();
      _customSongs = customLoaded;

      await ExtensionService.instance.init();

      final dbPath = _dbPath;
      if (dbPath != null) {
        unawaited(SongSearchWorker.init(dbPath, _customSongs));
      }

      if (_db != null) {
        // Bundled songs from SQLite SSOT. Row + lyric-JSON decoding runs
        // in a one-shot background isolate — parsing 500 full lyric sets
        // on the UI isolate stalled startup. SongItem is primitives +
        // lists, so results deep-copy back (a few MB, once).
        final dbPath = _dbPath;
        List<SongItem> bundled = const [];
        if (dbPath != null) {
          try {
            bundled = await Isolate.run(
              () => _queryBundledSongsInIsolate(dbPath),
            );
          } catch (e) {
            // Isolate path failed (shouldn't happen) — correctness over
            // perf: still load the library, just back on the UI thread.
            Logger.error('Background bundled-song decode failed: $e');
            bundled = _queryBundledSongsOnConnection();
          }
          // An empty decode against a non-empty songs table means page-level
          // rot the warm probe didn't catch (seen 2026-09: malformed songs
          // table, probe green, library silently custom-only). Heal from the
          // bundled asset instead of running degraded — once, then re-query.
          if (bundled.isEmpty) {
            var songCount = 0;
            try {
              songCount =
                  _db!
                          .select('SELECT COUNT(*) AS c FROM songs;')
                          .first
                          .values
                          .first
                      as int;
            } catch (_) {}
            if (songCount > 0) {
              Logger.error(
                'Bundled song decode empty with $songCount songs rows — resetting from asset.',
              );
              libraryNotice.value =
                  'Song library looked incomplete — repaired from the bundled copy.';
              if (await _resetDatabaseFromAsset()) {
                try {
                  bundled = await Isolate.run(
                    () => _queryBundledSongsInIsolate(dbPath),
                  );
                } catch (e) {
                  Logger.error('Post-repair bundled decode failed: $e');
                  bundled = _queryBundledSongsOnConnection();
                }
              }
              if (bundled.isEmpty) {
                libraryNotice.value =
                    'Song library is incomplete (saved songs only). Restart the app — if this persists, reinstall.';
              } else {
                libraryNotice.value = null;
              }
            }
          }
        }
        _bundledSongsForRebuild = bundled;
        _extensionLibrary = await ExtensionService.instance.librarySongs(
          excludeLibrary: _currentLibraryLyricKeys,
        );
        _rebuildIndex([...bundled, ..._extensionLibrary]);
      } else {
        _bundledSongsForRebuild = const [];
        _extensionLibrary = await ExtensionService.instance.librarySongs(
          excludeLibrary: _currentLibraryLyricKeys,
        );
        _rebuildIndex(_extensionLibrary);
      }
      _isLoaded = true;
      await _refreshExtensionOffers();
    } catch (e) {
      Logger.error('Error loading songs SQLite database: $e');
      _extensionLibrary = await ExtensionService.instance.librarySongs(
        excludeLibrary: _currentLibraryLyricKeys,
      );
      _rebuildIndex(_extensionLibrary);
      _isLoaded = true;
      await _refreshExtensionOffers();
    }
  }

  /// Rebuilds the id map + library list: custom saved songs first so they
  /// appear at the top, then [extra] (bundled DB songs on the happy path).
  /// Note: [defaultSongs] is deliberately NOT merged post-load — the
  /// bundled DB is the library's content SSOT once it's loaded.
  void _rebuildIndex([List<SongItem> extra = const []]) {
    _songMap.clear();
    // Custom rows come first and win on id collisions: the v57 catalog has
    // metadata-only twins of older custom songs, and those must not shadow
    // the operator's real lyrics.
    final seen = <String>{};
    for (final s in [..._customSongs, ...extra]) {
      if (seen.add(s.id)) _songMap[s.id] = s;
    }
    _songs = _songMap.values.toList();
    _libraryByLyricKeyCache = null;
  }

  /// SQLite error strings for a corrupt database image. The sqlite3 Dart
  /// package surfaces these as SqliteException with these messages (extended
  /// codes 11/26); matching on text keeps us dependency-free and catches the
  /// "opened fine but pages are garbage" case that slips past open().
  static bool _isCorruption(Object e) {
    // 'database disk image is malformed' is covered by 'malformed'.
    final m = e.toString().toLowerCase();
    return m.contains('malformed') ||
        m.contains('file is not a database') ||
        m.contains('unsupported file format');
  }

  /// In-flight heal guard so concurrent corruption triggers (search +
  /// custom-song load firing together) share one reset instead of racing
  /// delete/write cycles on the same file.
  Future<bool>? _healInFlight;

  /// Opens the songs database with the standard pragma set. SSOT for
  /// connection setup across cold open, restore, and post-heal reopen.
  Database _openSongsDatabase(String path) {
    final db = sqlite3.open(path);
    // Wait (instead of failing instantly) when the search worker holds the
    // write lock: the default busy timeout is 0, so concurrent startup
    // writes used to die as silent SQLITE_BUSY errors mid-flow.
    db.execute('PRAGMA busy_timeout = 5000;');
    db.execute('PRAGMA mmap_size = 268435456;');
    db.execute('PRAGMA cache_size = -16384;');
    db.execute('PRAGMA temp_store = MEMORY;');
    return db;
  }

  /// Nukes the corrupt local DB copy and replaces it with the pristine
  /// bundled asset, then fully restores service: reopens the main
  /// connection, verifies FTS integrity, reloads custom songs + the library
  /// index, and brings the search worker back up on the repaired file.
  ///
  /// The worker's connection is closed BEFORE any file deletion — Windows
  /// refuses to delete or replace files with open handles. Single-flight
  /// via [_healInFlight]. Returns true when the reset succeeded.
  Future<bool> _resetDatabaseFromAsset() {
    return _healInFlight ??= _doResetDatabaseFromAsset().whenComplete(() {
      _healInFlight = null;
    });
  }

  static List<Map<dynamic, dynamic>> _readPreservedRows(
    Database db,
    String sql,
  ) {
    try {
      return db.select(sql).map((r) => Map<dynamic, dynamic>.from(r)).toList();
    } catch (e) {
      Logger.warning('Could not preserve rows before DB reset: $e');
      return const [];
    }
  }

  void _replayPreservedRows(
    String table,
    List<String> columns,
    List<Map<dynamic, dynamic>> rows,
  ) {
    if (rows.isEmpty) return;
    final placeholders = List.filled(columns.length, '?').join(', ');
    final stmt = _db!.prepare(
      'INSERT OR REPLACE INTO $table (${columns.join(', ')}) VALUES ($placeholders);',
    );
    try {
      _db!.execute('BEGIN TRANSACTION;');
      for (final row in rows) {
        stmt.execute([for (final column in columns) row[column]]);
      }
      _db!.execute('COMMIT;');
    } catch (e) {
      _db!.execute('ROLLBACK;');
      Logger.error('Could not restore preserved rows into $table: $e');
    } finally {
      stmt.close();
    }
  }

  Future<bool> _doResetDatabaseFromAsset() async {
    final dbPath = _dbPath;
    if (dbPath == null) return false;

    // Custom songs and usage history exist only in the local DB. Keep them
    // before the corrupted file is deleted, then replay them into the fresh
    // copy — otherwise a heal silently wipes the operator's library.
    List<Map<dynamic, dynamic>> customRows = const [];
    List<Map<dynamic, dynamic>> usageRows = const [];
    if (File(dbPath).existsSync()) {
      Database? oldDb;
      try {
        oldDb = sqlite3.open(dbPath, mode: OpenMode.readOnly);
        customRows = _readPreservedRows(
          oldDb,
          'SELECT id, title, artist, musical_key, ccli, category, '
          'sections_json, created_at, updated_at FROM custom_songs;',
        );
        usageRows = _readPreservedRows(
          oldDb,
          'SELECT song_id, use_count, last_used_at FROM song_usage;',
        );
      } catch (e) {
        Logger.warning('Could not open DB for preservation before heal: $e');
      } finally {
        oldDb?.close();
      }
    }

    SongSearchWorker.closeDatabase();
    // The rows are about to be replaced wholesale, so any decoded copies of
    // them must go too.
    _decodeCache.clear();
    SongSearchWorker.clearDecodeCache();
    try {
      _db?.close();
    } catch (_) {}
    _db = null;

    // Replace the file, retrying briefly in case the worker isolate hasn't
    // processed close_db yet (handle-release latency, mainly on Windows).
    Uint8List? assetBytes;
    var replaced = false;
    for (var attempt = 0; attempt < 3 && !replaced; attempt++) {
      if (attempt > 0) {
        SongSearchWorker.closeDatabase();
        await Future<void>.delayed(const Duration(milliseconds: 80));
      }
      try {
        for (final suffix in ['', '-wal', '-shm', '.stamp']) {
          final f = File('$dbPath$suffix');
          try {
            if (f.existsSync()) f.deleteSync();
          } catch (_) {}
        }
        final assetByteData = await rootBundle.load(AppAssets.worshipSongsDb);
        assetBytes ??= assetByteData.buffer.asUint8List(
          assetByteData.offsetInBytes,
          assetByteData.lengthInBytes,
        );
        await File(dbPath).writeAsBytes(assetBytes, flush: true);
        replaced = true;
      } catch (_) {}
    }
    if (!replaced) {
      Logger.error('Failed to replace corrupt songs database from asset.');
      return false;
    }

    try {
      _db = _openSongsDatabase(dbPath);
      _db!.execute(
        "INSERT INTO songs_fts(songs_fts) VALUES('integrity-check');",
      );
      _replayPreservedRows('custom_songs', const [
        'id',
        'title',
        'artist',
        'musical_key',
        'ccli',
        'category',
        'sections_json',
        'created_at',
        'updated_at',
      ], customRows);
      _replayPreservedRows('song_usage', const [
        'song_id',
        'use_count',
        'last_used_at',
      ], usageRows);
      // Restore in-memory state from the repaired DB. Bundled-row decode on
      // the UI isolate is fine here: this runs once per heal, a rare path.
      _customSongs = _queryCustomSongs(_db!);
      _bundledSongsForRebuild = _queryBundledSongsOnConnection();
      _rebuildIndex([..._bundledSongsForRebuild, ..._extensionLibrary]);
      // Mark the healed copy as the current asset version so the next
      // launch takes the warm path instead of re-copying the 56 MB asset.
      try {
        File(
          '$dbPath.stamp',
        ).writeAsStringSync('$_kWorshipSongsDbVersion', flush: true);
      } catch (_) {}
      // Bring the worker back up and re-sync its custom library.
      SongSearchWorker.reopenDatabase(dbPath);
      SongSearchWorker.syncCustomSongs(_customSongs);
      libraryNotice.value = 'Song library was repaired from the bundled copy.';
      Logger.error('Songs database reset from bundled asset after corruption.');
      return true;
    } catch (e) {
      Logger.error('Post-reset restore failed: $e');
      try {
        _db?.close();
      } catch (_) {}
      _db = null;
      return false;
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
          // Only EVER upgrade: if the on-disk copy claims a NEWER asset
          // version than this build (e.g. a stale second install sharing
          // this app-data dir), leave it alone. The old != comparison let
          // an outdated exe overwrite a fresh copy with its stale baked
          // asset on every launch (stamp ping-pong), which is how shared
          // copies got chewed up. Missing/unreadable stamp still re-copies.
          needsCopy =
              int.parse(stampFile.readAsStringSync().trim()) <
              _kWorshipSongsDbVersion;
        } catch (_) {
          needsCopy = true;
        }
      }

      // Custom songs and usage history live ONLY in this local DB, not in the
      // bundled asset. Keep them before the version bump overwrites the file.
      List<Map<dynamic, dynamic>>? preservedCustomSongs;
      List<Map<dynamic, dynamic>>? preservedUsage;
      if (needsCopy && dbFile.existsSync()) {
        Database? oldDb;
        try {
          oldDb = sqlite3.open(dbFile.path, mode: OpenMode.readOnly);
          preservedCustomSongs = oldDb
              .select(
                'SELECT id, title, artist, musical_key, ccli, category, '
                'sections_json, created_at, updated_at FROM custom_songs;',
              )
              .map((row) => Map<dynamic, dynamic>.from(row))
              .toList();
          preservedUsage = oldDb
              .select(
                'SELECT song_id, use_count, last_used_at FROM song_usage;',
              )
              .map((row) => Map<dynamic, dynamic>.from(row))
              .toList();
        } catch (e) {
          Logger.warning('Could not preserve custom songs before DB copy: $e');
        } finally {
          oldDb?.close();
        }
      }

      if (needsCopy) {
        await AssetDbBootstrap.copyAsset(AppAssets.worshipSongsDb, dbFile);
      }

      try {
        _db = _openSongsDatabase(dbFile.path);
        // Verify a fresh copy end-to-end; on warm launches just touch the
        // FTS root pages (a full integrity-check over 4,346 songs with
        // complete lyrics is far too expensive to run on the UI isolate
        // every startup).
        if (needsCopy) {
          _db!.execute(
            "INSERT INTO songs_fts(songs_fts) VALUES('integrity-check');",
          );
          AssetDbBootstrap.writeStamp(stampFile, _kWorshipSongsDbVersion);
        } else {
          // Cheap corruption probe on warm launches: touch the FTS root
          // pages AND a real custom_songs read so garbage pages surface
          // here, where we can heal, instead of at query time where the
          // UI silently degrades to seed data. Root pages can stay readable
          // while table leaf pages rot (seen 2026-09).
          _db!.select('SELECT rowid FROM songs_fts LIMIT 1;');
          _db!.select('SELECT id FROM custom_songs LIMIT 1;');

          // The full btree walk (PRAGMA quick_check) measured 1.2 s warm and
          // 2.5 s cold on the 34 MB database. It does not need to run on
          // every launch: run it once a day, still healing through the same
          // path if it finds anything. The per-query corruption handler
          // remains the backstop in between.
          if (await _shouldDeepCheck()) {
            final qc = _db!.select('PRAGMA quick_check;');
            for (final r in qc) {
              final msg = r.values.first.toString();
              if (msg != 'ok') throw StateError('songs quick_check: $msg');
            }
            await _markDeepChecked();
          }
        }
        _db!.execute(kEnsureSongUsageSql);
        ensureSearchColumns(_db!);

        _replayPreservedRows('custom_songs', const [
          'id',
          'title',
          'artist',
          'musical_key',
          'ccli',
          'category',
          'sections_json',
          'created_at',
          'updated_at',
        ], preservedCustomSongs ?? const []);
        _replayPreservedRows('song_usage', const [
          'song_id',
          'use_count',
          'last_used_at',
        ], preservedUsage ?? const []);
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

        // Try to salvage custom songs and usage even from a partially corrupt
        // file before it is deleted below.
        List<Map<dynamic, dynamic>> healCustom = const [];
        List<Map<dynamic, dynamic>> healUsage = const [];
        Database? salvage;
        try {
          salvage = sqlite3.open(dbFile.path, mode: OpenMode.readOnly);
          healCustom = _readPreservedRows(
            salvage,
            'SELECT id, title, artist, musical_key, ccli, category, '
            'sections_json, created_at, updated_at FROM custom_songs;',
          );
          healUsage = _readPreservedRows(
            salvage,
            'SELECT song_id, use_count, last_used_at FROM song_usage;',
          );
        } catch (_) {
        } finally {
          salvage?.close();
        }

        // Sidecars must go too: a stale -wal/-shm left beside a fresh DB
        // copy can fail WAL recovery on next open and re-corrupt it.
        for (final suffix in ['', '-wal', '-shm', '.stamp']) {
          final f = File('${dbFile.path}$suffix');
          try {
            if (f.existsSync()) f.deleteSync();
          } catch (_) {}
        }
        await AssetDbBootstrap.copyAsset(AppAssets.worshipSongsDb, dbFile);
        _db = _openSongsDatabase(dbFile.path);
        ensureSearchColumns(_db!);
        _replayPreservedRows('custom_songs', const [
          'id',
          'title',
          'artist',
          'musical_key',
          'ccli',
          'category',
          'sections_json',
          'created_at',
          'updated_at',
        ], healCustom);
        _replayPreservedRows('song_usage', const [
          'song_id',
          'use_count',
          'last_used_at',
        ], healUsage);
        AssetDbBootstrap.writeStamp(stampFile, _kWorshipSongsDbVersion);
        libraryNotice.value =
            'Song library was repaired from the bundled copy.';
      }
    } catch (e) {
      Logger.error('Failed to open worship_songs.db: $e');
    }
  }

  /// Shared row decoder for both bundled-song query paths below.
  static List<SongItem> _decodeBundledSongs(ResultSet rows) =>
      rows.map(SongItem.fromDbRow).toList();

  /// Decodes bundled song rows (full lyric JSON) off the UI isolate. Opens
  /// its own read-only connection, mirroring the bible engine's index build.
  static List<SongItem> _queryBundledSongsInIsolate(String dbPath) {
    final db = sqlite3.open(dbPath, mode: OpenMode.readOnly);
    try {
      return _decodeBundledSongs(
        db.select(
          'SELECT id, title, artist, key, ccli, category, sections_json FROM songs',
        ),
      );
    } finally {
      db.close();
    }
  }

  /// UI-thread fallback for the isolate decode (rare failure path only).
  List<SongItem> _queryBundledSongsOnConnection() {
    if (_db == null) return [];
    try {
      return _decodeBundledSongs(
        _db!.select(
          'SELECT id, title, artist, key, ccli, category, sections_json FROM songs',
          [],
        ),
      );
    } catch (e) {
      Logger.error('Error querying bundled songs: $e');
      return [];
    }
  }

  static const String _deepCheckKey = 'chancel_song_db_deep_checked_at';
  static const Duration _deepCheckInterval = Duration(hours: 24);

  /// True when the daily btree check is due. A missing timestamp means a fresh
  /// install (which already runs the FTS integrity check on the copied DB).
  Future<bool> _shouldDeepCheck() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getInt(_deepCheckKey) ?? 0;
      if (last <= 0) return true;
      return DateTime.now().millisecondsSinceEpoch - last >
          _deepCheckInterval.inMilliseconds;
    } catch (_) {
      return true;
    }
  }

  Future<void> _markDeepChecked() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_deepCheckKey, DateTime.now().millisecondsSinceEpoch);
    } catch (_) {
      // Best effort; a failed write only means the check runs again next start.
    }
  }

  /// Asynchronous song search executed in persistent background isolate (0ms UI thread overhead).
  Future<SongSearchResult> searchSongsAsync(
    String query, {
    String filter = 'all',

    /// Folded artist match keys (see [ArtistDirectory.foldArtist]) the
    /// results must credit; empty set = no artist filter. Applied as a
    /// post-filter on the ranked result lists — ranked output is small, so
    /// no FTS/schema changes are needed.
    Set<String> artistKeys = const {},

    /// Folded language match keys; empty set = no language filter. Language
    /// is derived from artist/category text (see ArtistDirectory
    /// _languageMarkers) — no DB column involved.
    Set<String> languageKeys = const {},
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
        artistKeys: artistKeys,
        languageKeys: languageKeys,
      );
      if (workerResults.songs != null) {
        return SongSearchResult(
          await _mergeExtensionResults(
            workerResults.songs!,
            clean,
            filter: filter,
            artistKeys: artistKeys,
            languageKeys: languageKeys,
            fuzzy: workerResults.fuzzy,
          ),
          fuzzy: workerResults.fuzzy,
        );
      }
    }
    final syncResults = searchSongs(
      clean,
      filter: filter,
      artistKeys: artistKeys,
      languageKeys: languageKeys,
    );
    final syncFuzzy = _lastSyncFuzzy;
    return SongSearchResult(
      await _mergeExtensionResults(
        syncResults,
        clean,
        filter: filter,
        artistKeys: artistKeys,
        languageKeys: languageKeys,
        fuzzy: syncFuzzy,
      ),
      fuzzy: syncFuzzy,
    );
  }

  /// Maps lyric-text hits to songs the library already owns, hydrating the
  /// bundled metadata row with the extension's text.
  ///
  /// Pure and testable: [base] is the search result list already found, and
  /// [libraryByKey] is keyed by [ExtensionCache.lyricKey]. Hits that do not
  /// match a library song, or whose song is already in [base], are ignored.
  @visibleForTesting
  static List<SongItem> mergeLyricTextHits({
    required Iterable<SongItem> base,
    required Iterable<({String title, String artist, String text})> hits,
    required Map<String, SongItem> libraryByKey,
  }) {
    final seen = <String>{for (final song in base) song.id};
    final result = <SongItem>[];
    for (final hit in hits) {
      final song = libraryByKey[ExtensionCache.lyricKey(hit.title, hit.artist)];
      if (song == null || !seen.add(song.id)) continue;
      result.add(
        song.sections.isEmpty
            ? SongItem(
                id: song.id,
                title: song.title,
                artist: song.artist,
                key: song.key,
                ccli: song.ccli,
                category: song.category,
                sections: parseLyricsToSections(hit.text),
              )
            : song,
      );
    }
    return result;
  }

  /// Extension songs live in per-extension SQLite caches, so only the rows a
  /// query matches are loaded — never the whole library into memory.
  Future<List<SongItem>> _mergeExtensionResults(
    List<SongItem> base,
    String query, {
    required String filter,
    required Set<String> artistKeys,
    required Set<String> languageKeys,
    bool fuzzy = false,
  }) async {
    if (filter == 'custom') return base;

    // A typo-corrected title is not a lyric query. Re-scoring it against the
    // original misspelling let lyric hits for "waymaker" outrank the actual
    // Way Maker row; extension lyric hits are noise for a corrected title, so
    // the fuzzy head passes through as-is.
    if (fuzzy) {
      // Keep lyric-text hits out of a corrected title, but still merge exact
      // extension song rows: a one-edit bundled title such as "Nothing Is
      // Wasted" must not hide "Washed" when the extension owns it.
      final extensionResults = await ExtensionService.instance.searchSongs(
        query,
        excludeLibrary: _currentLibraryLyricKeys,
      );
      final seen = <String>{for (final song in base) song.id};
      final uniqueExtensionResults = <SongItem>[];
      for (final song in extensionResults) {
        if (seen.add(song.id)) uniqueExtensionResults.add(song);
      }
      final merged = uniqueExtensionResults.isEmpty
          ? base
          : SongSearchRanker.rankSongs(
              [...uniqueExtensionResults, ...base],
              query,
              usage: _usageCounts,
              cap: kMaxReRankedRows,
            );
      if (artistKeys.isEmpty && languageKeys.isEmpty) return merged;
      return merged
          .where(
            (s) =>
                ArtistDirectory.songMatchesArtists(s, artistKeys) &&
                ArtistDirectory.songMatchesLanguages(s, languageKeys),
          )
          .toList();
    }

    // The bundled catalog is metadata-only, so its own search cannot see a
    // lyric phrase. Ask the lyrics extensions for text matches and map the
    // ones that belong to a song already in the library back to that song.
    final lyricHits = await ExtensionService.instance.searchLyricText(query);
    final lyricMatches = mergeLyricTextHits(
      base: base,
      hits: lyricHits,
      libraryByKey: _libraryByLyricKey,
    );
    for (final song in lyricMatches) {
      _songMap[song.id] = song;
    }

    final extensionResults = await ExtensionService.instance.searchSongs(
      query,
      excludeLibrary: _currentLibraryLyricKeys,
    );
    final seen = <String>{
      for (final song in base) song.id,
      for (final song in lyricMatches) song.id,
    };
    final uniqueExtensionResults = <SongItem>[];
    for (final song in extensionResults) {
      if (seen.add(song.id)) uniqueExtensionResults.add(song);
    }
    if (uniqueExtensionResults.isEmpty && lyricMatches.isEmpty) return base;
    // Extension hits go first so they compete in the capped head. The old
    // call re-scored the whole 250-row library window on the UI isolate on
    // every keystroke that an extension matched; the worker already ranked
    // that window (kMaxReRankedRows) and the tail keeps its SQL order.
    final ranked = SongSearchRanker.rankSongs(
      [...uniqueExtensionResults, ...lyricMatches, ...base],
      query,
      usage: _usageCounts,
      cap: kMaxReRankedRows,
    );
    if (artistKeys.isEmpty && languageKeys.isEmpty) return ranked;
    return ranked
        .where(
          (s) =>
              ArtistDirectory.songMatchesArtists(s, artistKeys) &&
              ArtistDirectory.songMatchesLanguages(s, languageKeys),
        )
        .toList();
  }

  /// Lightning-fast full-text search across Title, Artist, and full Lyrics.
  /// [artistKeys] (folded keys per [ArtistDirectory.foldArtist]; empty = no
  /// filter) intersects the results with songs crediting any listed artist.
  /// [languageKeys] intersects with derived-language membership.
  /// Whether the last synchronous [searchSongs] return came from the typo
  /// pass. The async wrapper reads it to keep extension merging from
  /// re-ranking a corrected title with the original misspelling.
  bool _lastSyncFuzzy = false;

  List<SongItem> searchSongs(
    String query, {
    String filter = 'all',
    Set<String> artistKeys = const {},
    Set<String> languageKeys = const {},
  }) {
    _lastSyncFuzzy = false;
    final clean = query.trim();
    bool combined(SongItem s) =>
        ArtistDirectory.songMatchesArtists(s, artistKeys) &&
        ArtistDirectory.songMatchesLanguages(s, languageKeys);

    if (filter == 'custom') {
      if (clean.isEmpty) {
        return (artistKeys.isEmpty && languageKeys.isEmpty)
            ? List.from(_customSongs)
            : _customSongs.where(combined).toList();
      }
      final filtered = _customSongs.where(combined).toList();
      final ranked = SongSearchRanker.rankSongs(
        filtered,
        clean,
        usage: _usageCounts,
      );
      if (ranked.isNotEmpty) {
        if (_hasMetadataTokens(ranked, clean)) return ranked;
        final fuzzy = _fuzzyMatches(filtered, clean);
        if (fuzzy.isNotEmpty) {
          _lastSyncFuzzy = true;
          return fuzzy;
        }
        return ranked;
      }
      final fuzzy = _fuzzyMatches(filtered, clean);
      _lastSyncFuzzy = fuzzy.isNotEmpty;
      return fuzzy;
    }

    if (clean.isEmpty) {
      if (artistKeys.isEmpty && languageKeys.isEmpty) {
        return _unmodifiableSongsView();
      }
      return _unmodifiableSongsView().where(combined).toList();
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
        // Exact phrase hits first, so they are parsed and re-scored even when
        // the LIKE boost missed them (it is punctuation-sensitive; the FTS
        // tokenizer is not). See [kSongFtsPhraseSql].
        if (qPrep.phraseFts.isNotEmpty) {
          for (final row in _db!.select(kSongFtsPhraseSql, [qPrep.phraseFts])) {
            final id = row['id'] as String;
            if (matchedIds.contains(id)) continue;
            matchedIds.add(id);
            candidates.add(_decodeCache.fromRow(row));
          }
        }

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
          candidates.add(_decodeCache.fromRow(row));
        }
      } catch (e) {
        if (_isCorruption(e)) {
          Logger.error('Corrupt DB during song search, healing: $e');
          // This path is sync, so the heal runs in the background: the
          // DB is rebuilt from the bundled asset and subsequent searches
          // hit the repaired copy. This query still returns custom +
          // default-song matches.
          unawaited(_resetDatabaseFromAsset());
        } else {
          Logger.error('FTS search error: $e');
        }
      }
    }

    // 3. Fallback check on the in-memory library (defaults + customs +
    // extras) — catches matches SQL missed without re-decoding rows. The
    // matchedIds set dedupes against the FTS/custom candidates above.
    for (final s in _songs) {
      if (!matchedIds.contains(s.id)) {
        final text = SongSearchRanker.normalizedTitleArtist(s);
        final score = SongSearchRanker.scoreSong(
          title: s.title,
          artist: s.artist,
          sections: s.sections,
          queryLower: qPrep.queryLower,
          preparedTitle: text.title,
          preparedArtist: text.artist,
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
    final ranked = SongSearchRanker.rankSongs(
      candidates,
      clean,
      usage: _usageCounts,
    );
    final library = artistKeys.isEmpty && languageKeys.isEmpty
        ? _songs
        : _songs.where(combined).toList();
    if (ranked.isNotEmpty) {
      // Exact results can still be lyric-only ("waymaker" inside another
      // song's verse). Rescue the mistyped title unless the head already
      // carries the query as a title/artist phrase.
      if (!_hasMetadataTokens(ranked, clean)) {
        final fuzzy = _fuzzyMatches(library, clean);
        if (fuzzy.isNotEmpty) {
          _lastSyncFuzzy = true;
          return fuzzy;
        }
      }
      return ranked;
    }
    // Last-resort typo tolerance, matching the worker isolate's behavior.
    final fuzzy = _fuzzyMatches(library, clean);
    _lastSyncFuzzy = fuzzy.isNotEmpty;
    return fuzzy;
  }

  /// True when [query] already matches every token as a word prefix in a
  /// ranked row's title or artist. Keeps the typo pass from overriding a
  /// genuine exact or partial title/artist search.
  bool _hasMetadataTokens(Iterable<SongItem> songs, String query) {
    final tokens = SongSearchRanker.phraseText(
      query,
    ).split(' ').where((token) => token.isNotEmpty).toList();
    if (tokens.isEmpty) return false;
    for (final song in songs) {
      final words = [
        ...SongSearchRanker.phraseText(song.title).split(' '),
        ...SongSearchRanker.phraseText(song.artist).split(' '),
      ].where((word) => word.isNotEmpty).toList();
      if (words.isEmpty) continue;
      var all = true;
      for (final token in tokens) {
        if (!words.any((word) => word.startsWith(token))) {
          all = false;
          break;
        }
      }
      if (all) return true;
    }
    return false;
  }

  /// Metadata-only last resort for mistyped titles/artists. Mirrors the
  /// worker isolate's fuzzy pass so the sync fallback behaves the same.
  List<SongItem> _fuzzyMatches(List<SongItem> library, String query) {
    final metas = [
      for (final s in library) (id: s.id, title: s.title, artist: s.artist),
    ];
    final ids = SongSearchFuzzy.rankIds(
      metas,
      query,
      limit: kMaxReRankedRows,
      usage: {
        for (final entry in _usageCounts.entries) entry.key: entry.value.count,
      },
    );
    if (ids.isEmpty) return const [];
    final byId = {for (final s in library) s.id: s};
    return [
      for (final id in ids)
        if (byId[id] != null) byId[id]!,
    ];
  }

  /// Pure custom_songs query + decode (no heal logic) so the normal load
  /// path and the post-heal restore share one implementation.
  List<SongItem> _queryCustomSongs(Database db) {
    final result = db.select('''
      SELECT id, title, artist, musical_key, ccli, category, sections_json
      FROM custom_songs
      ORDER BY created_at DESC;
    ''');
    return [
      for (final row in result)
        SongItem.fromDbRow(
          row,
          keyColumn: 'musical_key',
          artistFallback: 'Custom Artist',
          categoryFallback: 'Custom',
        ),
    ];
  }

  Future<List<SongItem>> _loadCustomSongs() async {
    List<SongItem> songs = [];
    if (_db != null) {
      try {
        songs = _queryCustomSongs(_db!);
      } catch (e) {
        if (_isCorruption(e)) {
          Logger.error('Corrupt DB reading custom_songs, healing: $e');
          await _resetDatabaseFromAsset();
          if (_db != null) {
            try {
              songs = _queryCustomSongs(_db!);
            } catch (e2) {
              Logger.error('Post-heal custom_songs retry failed: $e2');
            }
          }
        } else {
          Logger.error('Error querying custom_songs from worship_songs.db: $e');
        }
      }
    }

    if (songs.isNotEmpty) return songs;

    try {
      final appDb = AppDatabase.instance;
      await appDb.init();
      final fromAppDb = appDb.getAllCustomSongs();
      if (fromAppDb.isNotEmpty) return fromAppDb;
    } catch (_) {}

    // No custom songs anywhere (worship DB, app DB): an empty library is
    // the correct state. The old DatabaseSeeder.defaultCustomSongs sample
    // template was a placeholder, not content — it leaked a fake
    // "Sample Song Template" into the Custom tab whenever real sources
    // were empty.
    return const [];
  }

  bool isCustomSong(String songId) => _customSongs.any((s) => s.id == songId);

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

  /// Kills the background search worker isolate. Called on window close so
  /// the process exits instead of lingering invisibly on the DB file.
  void shutdownSearchWorker() {
    try {
      SongSearchWorker.shutdown();
    } catch (_) {}
  }

  /// Single SSOT write of one custom song row into worship_songs.db,
  /// shared by [addSong] and [updateCustomSong].
  void _persistCustomSongRow(SongItem song, int now) {
    if (_db == null) return;
    try {
      final stmt = _db!.prepare('''
        INSERT OR REPLACE INTO custom_songs (id, title, artist, musical_key, ccli, category, sections_json, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
      ''');
      stmt.execute([
        song.id,
        song.title,
        song.artist,
        song.key,
        song.ccli,
        song.category,
        song.sectionsJson,
        now,
        now,
      ]);
      stmt.close();
    } catch (e) {
      Logger.error('Error saving custom song to worship_songs.db: $e');
    }
  }

  SongItem addSong({
    required String title,
    required String artist,
    required String lyrics,
    String key = 'C',
    String category = 'Custom',
    String ccli = '',
  }) {
    final sections = parseLyricsToSections(lyrics);
    final now = DateTime.now().millisecondsSinceEpoch;
    final newSong = SongItem(
      id: 'song-custom-$now',
      title: title,
      artist: artist,
      key: key,
      category: category,
      ccli: ccli,
      sections: sections,
    );
    _customSongs.insert(0, newSong);
    _songs.insert(0, newSong);
    _songMap[newSong.id] = newSong;
    _invalidateLibraryViews();

    _persistCustomSongRow(newSong, now);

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
    String ccli = '',
  }) {
    final sections = parseLyricsToSections(lyrics);
    final now = DateTime.now().millisecondsSinceEpoch;
    final updated = SongItem(
      id: id,
      title: title,
      artist: artist,
      key: key,
      category: category,
      ccli: ccli,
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
    _invalidateLibraryViews();

    _persistCustomSongRow(updated, now);

    // Single SSOT write (worship_songs.db above); one-song delta to worker.
    SongSearchWorker.upsertCustomSong(updated);
    return updated;
  }

  /// Merges duplicate custom songs into [keepId], deleting the others.
  ///
  /// Firing history is summed onto the keeper: the merged card has genuinely
  /// been used as often as all of them, and dropping the count would demote
  /// the song on the Most Used shelf right after the operator cleaned it up.
  /// Returns the number of rows removed.
  int mergeCustomSongs(String keepId, Iterable<String> dropIds) {
    final drops = dropIds.where((id) => id != keepId).toList();
    if (drops.isEmpty || getSongById(keepId) == null) return 0;

    var transferred = 0;
    var lastUsed = _usageCounts[keepId]?.lastUsed ?? 0;
    for (final id in drops) {
      final usage = _usageCounts[id];
      if (usage != null) {
        transferred += usage.count;
        if (usage.lastUsed > lastUsed) lastUsed = usage.lastUsed;
        _usageCounts.remove(id);
      }
      deleteCustomSong(id);
    }

    if (transferred > 0) {
      _usageCounts[keepId] = (
        count: (_usageCounts[keepId]?.count ?? 0) + transferred,
        lastUsed: lastUsed,
      );
    }
    SongSearchWorker.mergeUsage(keepId: keepId, dropIds: drops);
    return drops.length;
  }

  void deleteCustomSong(String songId) {
    _customSongs.removeWhere((s) => s.id == songId);
    _songs.removeWhere((s) => s.id == songId);
    _songMap.remove(songId);
    _invalidateLibraryViews();

    if (_db != null) {
      try {
        final stmt = _db!.prepare('DELETE FROM custom_songs WHERE id = ?;');
        stmt.execute([songId]);
        stmt.close();
      } catch (e) {
        Logger.error('Error deleting custom song from worship_songs.db: $e');
      }
    }

    // Legacy custom songs can also live in chancel_app.db (the old seeder
    // wrote them there). Clear that copy too so a deleted song cannot return
    // on the next launch.
    try {
      final appDb = AppDatabase.instance;
      if (appDb.isInitialized) appDb.deleteCustomSong(songId);
    } catch (e) {
      Logger.error('Error deleting custom song from app DB: $e');
    }

    // Single SSOT delete (worship_songs.db above); one-song delta to worker.
    SongSearchWorker.deleteCustomSongById(songId);
  }

  /// Kept as the call-site API; the parser lives in `song_models.dart` so the
  /// extension cache can build song rows from lyric text without importing
  /// this service.
  static List<SongSection> parseLyricsToSections(String lyrics) =>
      parseLyricsIntoSections(lyrics);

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
