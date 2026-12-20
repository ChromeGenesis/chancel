import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../models/models.dart';
import '../logger.dart';
import 'database_seeder.dart';

part 'app_database_plans.dart';
part 'app_database_templates.dart';

/// Central SQLite Application Database managing service plans, cues, custom songs,
/// media items/assets, and church branding templates.
class AppDatabase {
  static final AppDatabase instance = AppDatabase._();

  static const int _currentSchemaVersion = 9;
  Database? _db;
  bool _isInitialized = false;

  AppDatabase._();

  bool get isInitialized => _isInitialized;
  Database get db {
    if (_db == null) {
      throw StateError(
        'AppDatabase has not been initialized. Call init() first.',
      );
    }
    return _db!;
  }

  Future<void>? _initFuture;

  /// Initializes the SQLite application database and runs seeding/migrations.
  ///
  /// Idempotent and single-flight: several engines call this during startup,
  /// and without the shared future they could open/migrate the same file
  /// twice before `_isInitialized` flips.
  Future<void> init() {
    if (_isInitialized) return Future.value();
    final inFlight = _initFuture;
    if (inFlight != null) return inFlight;
    final future = _initDatabase();
    _initFuture = future.whenComplete(() {
      if (!_isInitialized) _initFuture = null;
    });
    return _initFuture!;
  }

  Future<void> _initDatabase() async {
    try {
      final docDir = await getApplicationDocumentsDirectory();
      final dbFile = File('${docDir.path}/chancel_app.db');

      _db = sqlite3.open(dbFile.path);
      _db!.execute('PRAGMA foreign_keys = ON;');
      _db!.execute('PRAGMA journal_mode = WAL;');
      // WAL + FULL fsync per write is overkill for this app; NORMAL keeps the
      // crash safety of WAL for application crashes while dropping the fsync
      // per commit (only on OS/power loss can the last commits roll back).
      _db!.execute('PRAGMA synchronous = NORMAL;');

      _checkAndMigrateSchema();
      _isInitialized = true;
      Logger.info('AppDatabase initialized successfully at: ${dbFile.path}');
    } catch (e) {
      Logger.error('Failed to initialize AppDatabase: $e');
      rethrow;
    }
  }

  /// Writes a transaction-consistent snapshot of the open database.
  ///
  /// Used by the backup service while the app is running; copying the main
  /// file alone would miss WAL pages, so `VACUUM INTO` is the only safe
  /// snapshot here.
  Future<void> backupTo(String path) async {
    final db = _db;
    if (db == null) throw StateError('AppDatabase is not initialized');
    final target = File(path);
    if (target.existsSync()) await target.delete();
    db.execute("VACUUM INTO '${path.replaceAll("'", "''")}'");
  }

  void _checkAndMigrateSchema() {
    // Legacy installs had a placeholder "Sample Song Template" seeded here.
    // It cannot be deleted permanently from the songs DB alone, so remove it
    // on every launch regardless of schema version.
    try {
      _db!.execute(
        "DELETE FROM custom_songs WHERE id = 'song-custom-sample-template';",
      );
    } catch (e) {
      Logger.error('AppDatabase: sample-song cleanup failed: $e');
    }

    final versionResult = _db!.select('PRAGMA user_version;');
    final currentVersion = versionResult.first.values.first as int;

    if (currentVersion >= _currentSchemaVersion) {
      // Schema is current — skip re-parsing the 13 CREATE ... IF NOT EXISTS
      // statements on every warm launch.
      return;
    }

    if (currentVersion == 0) {
      Logger.info(
        'AppDatabase: Fresh database detected. Creating schema and seeding templates...',
      );
      _createTables();
      DatabaseSeeder.seedAll(_db!);
    } else {
      // Older version: the IF NOT EXISTS DDL is idempotent, so re-running it
      // upgrades in place without touching existing data.
      _createTables();
      _migrateToV5(currentVersion);
      _migrateToV8(currentVersion);
    }
    _db!.execute('PRAGMA user_version = $_currentSchemaVersion;');
  }

  /// v8: remember how each media file fills the stage.
  ///
  /// Smart is the safe default: whole frame visible, blurred sides. Existing
  /// libraries therefore start on the no-crop presentation without a data
  /// rewrite.
  void _migrateToV8(int currentVersion) {
    if (currentVersion >= 8) return;
    try {
      final cols = _db!
          .select('PRAGMA table_info(media_file_meta);')
          .map((r) => r['name'] as String)
          .toSet();
      if (!cols.contains('display_fit')) {
        _db!.execute(
          "ALTER TABLE media_file_meta ADD COLUMN display_fit TEXT NOT NULL DEFAULT 'smart';",
        );
        Logger.info('AppDatabase: added media_file_meta.display_fit');
      }
    } catch (e) {
      Logger.error('AppDatabase._migrateToV8 error (non-fatal): $e');
    }
  }

  /// v5: retire the per-preset splash motion columns.
  ///
  /// `animation` / `animation_intensity` used to be stored per preset, which
  /// made "how much should the splash move?" a per-slide answer. Motion is a
  /// single operator preference now, persisted separately by
  /// `SplashMotionPreferences` and re-stamped onto every preset on load, so
  /// the columns are dead weight that could only ever disagree with it.
  ///
  /// Failure here is deliberately non-fatal: nothing reads these columns any
  /// more, so a SQLite too old for `DROP COLUMN` just leaves them inert.
  void _migrateToV5(int currentVersion) {
    if (currentVersion >= 5) return;
    try {
      final cols = _db!
          .select('PRAGMA table_info(church_logo_templates);')
          .map((r) => r['name'] as String)
          .toSet();
      // Dropping the dependent column first keeps SQLite's "cannot drop a
      // column another column depends on" check happy on older engines.
      for (final col in ['animation_intensity', 'animation']) {
        if (cols.contains(col)) {
          _db!.execute('ALTER TABLE church_logo_templates DROP COLUMN $col;');
          Logger.info('AppDatabase: dropped retired column $col');
        }
      }
    } catch (e) {
      Logger.error('AppDatabase._migrateToV5 error (non-fatal): $e');
    }
  }

  void _createTables() {
    // 1. Service Plans & Cues
    _db!.execute('''
      CREATE TABLE IF NOT EXISTS service_plans (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        theme TEXT,
        leader TEXT,
        date TEXT,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      );
    ''');

    _db!.execute('''
      CREATE TABLE IF NOT EXISTS service_cues (
        id TEXT PRIMARY KEY,
        plan_id TEXT NOT NULL,
        type TEXT NOT NULL,
        title TEXT NOT NULL,
        subtitle TEXT,
        duration_minutes INTEGER NOT NULL DEFAULT 5,
        notes TEXT,
        is_completed INTEGER NOT NULL DEFAULT 0,
        payload_json TEXT,
        sort_order INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (plan_id) REFERENCES service_plans (id) ON DELETE CASCADE
      );
    ''');

    _db!.execute('''
      CREATE TABLE IF NOT EXISTS cue_presets (
        id TEXT PRIMARY KEY,
        type TEXT NOT NULL,
        title TEXT NOT NULL,
        subtitle TEXT,
        duration_minutes INTEGER NOT NULL DEFAULT 5,
        icon_name TEXT,
        payload_json TEXT,
        sort_order INTEGER NOT NULL DEFAULT 0
      );
    ''');

    // 2. Custom User Worship Songs
    _db!.execute('''
      CREATE TABLE IF NOT EXISTS custom_songs (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        artist TEXT NOT NULL,
        musical_key TEXT NOT NULL DEFAULT 'C',
        ccli TEXT,
        category TEXT NOT NULL DEFAULT 'Custom',
        sections_json TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      );
    ''');

    // Reusable per-song play orders. Lyrics stay canonical; only section
    // references, repeats and hidden flags are stored here.
    _db!.execute('''
      CREATE TABLE IF NOT EXISTS song_arrangements (
        song_id TEXT PRIMARY KEY,
        name TEXT NOT NULL DEFAULT 'Service arrangement',
        entries_json TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      );
    ''');

    // 3. User Media Assets (Slides & Imported Media)
    _db!.execute('''
      CREATE TABLE IF NOT EXISTS user_media (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'Presentation',
        type TEXT NOT NULL DEFAULT 'slide',
        image_path TEXT,
        title_text TEXT,
        subtitle_text TEXT,
        css_background TEXT,
        thumb TEXT NOT NULL DEFAULT 'amber',
        created_at INTEGER NOT NULL
      );
    ''');

    _db!.execute('''
      CREATE TABLE IF NOT EXISTS media_file_paths (
        path TEXT PRIMARY KEY,
        media_type TEXT NOT NULL, -- 'video' or 'photo'
        added_at INTEGER NOT NULL
      );
    ''');

    // Operator metadata per imported file: favourite, tags, firing history.
    // Kept beside media_file_paths rather than inside it so the path list
    // stays a pure, cheap rewrite (it is rewritten whole on every add).
    _db!.execute('''
      CREATE TABLE IF NOT EXISTS media_file_meta (
        path TEXT PRIMARY KEY,
        is_favourite INTEGER NOT NULL DEFAULT 0,
        tags TEXT NOT NULL DEFAULT '',
        use_count INTEGER NOT NULL DEFAULT 0,
        last_used_at INTEGER NOT NULL DEFAULT 0,
        display_fit TEXT NOT NULL DEFAULT 'smart'
      );
    ''');

    // 4. Church Identity & Logo Templates
    _createSplashTemplateTable();
    _createCountdownTemplateTable();
    _createAlertTemplateTable();

    // 5. Song searches that found nothing.
    //
    // Added in schema v9. The unique normalized key is the dedupe rule: the
    // same search saved twice updates one row instead of piling up duplicates.
    _db!.execute('''
      CREATE TABLE IF NOT EXISTS song_wishlist (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        query TEXT NOT NULL,
        normalized TEXT NOT NULL UNIQUE,
        context TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        last_seen_at INTEGER NOT NULL
      );
    ''');

    _db!.execute(
      'CREATE INDEX IF NOT EXISTS idx_service_cues_plan_id ON service_cues(plan_id);',
    );
    _db!.execute(
      'CREATE INDEX IF NOT EXISTS idx_cue_presets_type ON cue_presets(type);',
    );
    _db!.execute(
      'CREATE INDEX IF NOT EXISTS idx_custom_songs_title ON custom_songs(title);',
    );
    _db!.execute(
      'CREATE INDEX IF NOT EXISTS idx_media_file_paths_type ON media_file_paths(media_type);',
    );
  }

  // ── Custom User Worship Songs ─────────────────────────────────────────────

  List<SongItem> getAllCustomSongs() {
    if (_db == null) return [];
    try {
      final result = _db!.select(
        'SELECT id, title, artist, musical_key, ccli, category, sections_json FROM custom_songs ORDER BY created_at DESC;',
      );

      return result
          .map(
            (row) => SongItem.fromDbRow(
              row,
              keyColumn: 'musical_key',
              categoryFallback: 'Custom',
            ),
          )
          .toList();
    } catch (e) {
      Logger.error('AppDatabase.getAllCustomSongs error: $e');
      return [];
    }
  }

  void saveCustomSong(SongItem song) {
    if (_db == null) return;
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      final stmt = _db!.prepare('''
        INSERT OR REPLACE INTO custom_songs (id, title, artist, musical_key, ccli, category, sections_json, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, COALESCE((SELECT created_at FROM custom_songs WHERE id = ?), ?), ?);
      ''');
      stmt.execute([
        song.id,
        song.title,
        song.artist,
        song.key,
        song.ccli,
        song.category,
        song.sectionsJson,
        song.id,
        now,
        now,
      ]);
      stmt.close();
    } catch (e) {
      Logger.error('AppDatabase.saveCustomSong error: $e');
    }
  }

  void deleteCustomSong(String songId) {
    if (_db == null) return;
    try {
      _db!.execute('DELETE FROM custom_songs WHERE id = ?;', [songId]);
    } catch (e) {
      Logger.error('AppDatabase.deleteCustomSong error: $e');
    }
  }

  // ── User Media Assets & Library ───────────────────────────────────────────

  List<MediaItem> getAllMediaItems() {
    if (_db == null) return [];
    try {
      final result = _db!.select(
        'SELECT id, title, category, type, image_path, title_text, subtitle_text, css_background, thumb FROM user_media ORDER BY created_at ASC;',
      );

      return result.map((row) {
        return MediaItem(
          id: row['id'] as String,
          title: row['title'] as String,
          category: (row['category'] as String?) ?? 'Presentation',
          type: (row['type'] as String?) ?? 'slide',
          imagePath: row['image_path'] as String?,
          titleText: row['title_text'] as String?,
          subtitleText: row['subtitle_text'] as String?,
          cssBackground: row['css_background'] as String?,
          thumb: (row['thumb'] as String?) ?? 'amber',
        );
      }).toList();
    } catch (e) {
      Logger.error('AppDatabase.getAllMediaItems error: $e');
      return [];
    }
  }

  void saveMediaItem(MediaItem item) {
    if (_db == null) return;
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      final stmt = _db!.prepare('''
        INSERT OR REPLACE INTO user_media (id, title, category, type, image_path, title_text, subtitle_text, css_background, thumb, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, COALESCE((SELECT created_at FROM user_media WHERE id = ?), ?));
      ''');
      stmt.execute([
        item.id,
        item.title,
        item.category,
        item.type,
        item.imagePath,
        item.titleText,
        item.subtitleText,
        item.cssBackground,
        item.thumb,
        item.id,
        now,
      ]);
      stmt.close();
    } catch (e) {
      Logger.error('AppDatabase.saveMediaItem error: $e');
    }
  }

  void saveAllMediaItems(List<MediaItem> items) {
    if (_db == null) return;
    _db!.execute('BEGIN TRANSACTION;');
    try {
      _db!.execute('DELETE FROM user_media;');
      final now = DateTime.now().millisecondsSinceEpoch;
      final stmt = _db!.prepare('''
        INSERT INTO user_media (id, title, category, type, image_path, title_text, subtitle_text, css_background, thumb, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
      ''');
      for (final item in items) {
        stmt.execute([
          item.id,
          item.title,
          item.category,
          item.type,
          item.imagePath,
          item.titleText,
          item.subtitleText,
          item.cssBackground,
          item.thumb,
          now,
        ]);
      }
      stmt.close();
      _db!.execute('COMMIT;');
    } catch (e) {
      _db!.execute('ROLLBACK;');
      Logger.error('AppDatabase.saveAllMediaItems error: $e');
    }
  }

  void deleteMediaItem(String mediaId) {
    if (_db == null) return;
    try {
      _db!.execute('DELETE FROM user_media WHERE id = ?;', [mediaId]);
    } catch (e) {
      Logger.error('AppDatabase.deleteMediaItem error: $e');
    }
  }

  List<String> getMediaFilePaths(String mediaType) {
    if (_db == null) return [];
    try {
      final result = _db!.select(
        'SELECT path FROM media_file_paths WHERE media_type = ? '
        'ORDER BY added_at DESC, rowid DESC;',
        [mediaType],
      );
      return result.map((r) => r['path'] as String).toList();
    } catch (e) {
      Logger.error('AppDatabase.getMediaFilePaths error: $e');
      return [];
    }
  }

  /// All per-file metadata rows, keyed by path.
  Map<String, MediaFileMeta> getAllMediaFileMeta() {
    if (_db == null) return {};
    try {
      final rows = _db!.select(
        'SELECT path, is_favourite, tags, use_count, last_used_at, '
        'display_fit FROM media_file_meta;',
      );
      return {
        for (final row in rows)
          row['path'] as String: MediaFileMeta(
            path: row['path'] as String,
            isFavourite: (row['is_favourite'] as int? ?? 0) != 0,
            tags: normalizeMediaTags((row['tags'] as String? ?? '').split(',')),
            useCount: row['use_count'] as int? ?? 0,
            lastUsedAt: row['last_used_at'] as int? ?? 0,
            displayFit: MediaFitMode.fromStorage(row['display_fit'] as String?),
          ),
      };
    } catch (e) {
      Logger.error('AppDatabase.getAllMediaFileMeta error: $e');
      return {};
    }
  }

  void saveMediaFileMeta(MediaFileMeta meta) {
    if (_db == null) return;
    try {
      _db!.execute(
        'INSERT OR REPLACE INTO media_file_meta '
        '(path, is_favourite, tags, use_count, last_used_at, display_fit) '
        'VALUES (?, ?, ?, ?, ?, ?);',
        [
          meta.path,
          meta.isFavourite ? 1 : 0,
          meta.tags.join(','),
          meta.useCount,
          meta.lastUsedAt,
          meta.displayFit.name,
        ],
      );
    } catch (e) {
      Logger.error('AppDatabase.saveMediaFileMeta error: $e');
    }
  }

  void deleteMediaFileMeta(String path) {
    if (_db == null) return;
    try {
      _db!.execute('DELETE FROM media_file_meta WHERE path = ?;', [path]);
    } catch (e) {
      Logger.error('AppDatabase.deleteMediaFileMeta error: $e');
    }
  }

  /// Moves a library entry (and its metadata) to a new path.
  ///
  /// Used by relink: the file was renamed or moved on disk, so the row that
  /// used to point at it must follow, or the library keeps a dead card and
  /// loses the favourite/tags/history that were attached to it.
  void relinkMediaFilePath({
    required String oldPath,
    required String newPath,
    required String mediaType,
  }) {
    if (_db == null || oldPath == newPath) return;
    _db!.execute('BEGIN TRANSACTION;');
    try {
      // Relinking onto a path the library already holds replaces that entry
      // rather than blowing up on the primary key — the operator is telling
      // us these are the same file.
      _db!.execute(
        'DELETE FROM media_file_paths WHERE path = ? AND media_type = ?;',
        [newPath, mediaType],
      );
      _db!.execute('DELETE FROM media_file_meta WHERE path = ?;', [newPath]);
      _db!.execute(
        'UPDATE media_file_paths SET path = ? WHERE path = ? AND media_type = ?;',
        [newPath, oldPath, mediaType],
      );
      _db!.execute('UPDATE media_file_meta SET path = ? WHERE path = ?;', [
        newPath,
        oldPath,
      ]);
      _db!.execute('COMMIT;');
    } catch (e) {
      _db!.execute('ROLLBACK;');
      Logger.error('AppDatabase.relinkMediaFilePath error: $e');
    }
  }

  void saveMediaFilePaths(String mediaType, List<String> paths) {
    if (_db == null) return;
    _db!.execute('BEGIN TRANSACTION;');
    try {
      _db!.execute('DELETE FROM media_file_paths WHERE media_type = ?;', [
        mediaType,
      ]);
      final now = DateTime.now().millisecondsSinceEpoch;
      final stmt = _db!.prepare('''
        INSERT OR REPLACE INTO media_file_paths (path, media_type, added_at)
        VALUES (?, ?, ?);
      ''');
      for (int i = 0; i < paths.length; i++) {
        stmt.execute([paths[i], mediaType, now - i]);
      }
      stmt.close();
      _db!.execute('COMMIT;');
    } catch (e) {
      _db!.execute('ROLLBACK;');
      Logger.error('AppDatabase.saveMediaFilePaths error: $e');
    }
  }

  /// Single-path writes for the common add/remove flow.
  ///
  /// [saveMediaFilePaths] rewrites the whole list, which made importing N
  /// files O(N²) row writes (and launched an N-row transaction per file).
  /// The ordered list is rebuilt from added_at, so one row is enough.
  void addMediaFilePath(String mediaType, String path) {
    if (_db == null) return;
    try {
      _db!.execute(
        'INSERT OR REPLACE INTO media_file_paths (path, media_type, added_at) '
        'VALUES (?, ?, ?);',
        [path, mediaType, DateTime.now().millisecondsSinceEpoch],
      );
    } catch (e) {
      Logger.error('AppDatabase.addMediaFilePath error: $e');
    }
  }

  void removeMediaFilePath(String mediaType, String path) {
    if (_db == null) return;
    try {
      _db!.execute(
        'DELETE FROM media_file_paths WHERE media_type = ? AND path = ?;',
        [mediaType, path],
      );
    } catch (e) {
      Logger.error('AppDatabase.removeMediaFilePath error: $e');
    }
  }

  // ── Church Splash & Identity Templates ───────────────────────────────────

  /// Splash templates carry look only (name, tagline, monogram, layout,
  /// photo). Motion is deliberately NOT here — it is one global operator
  /// preference owned by `SplashMotionPreferences` and re-stamped by
  /// `DisplaySyncService.updateChurchSplash`, so a row loaded here always
  /// starts from the model defaults and is corrected on the way to the
  /// projector. Storing it per preset only ever fought that.
  List<ChurchSplashInfo> getAllSplashTemplates() {
    if (_db == null) return [];
    try {
      final result = _db!.select(
        'SELECT id, name, tagline, monogram, template, image_path, sort_order FROM church_logo_templates ORDER BY sort_order ASC;',
      );
      return result.map((row) {
        return ChurchSplashInfo(
          id: row['id'] as String,
          name: row['name'] as String,
          tagline: (row['tagline'] as String?) ?? '',
          monogram: (row['monogram'] as String?) ?? '',
          template: (row['template'] as String?) ?? 'horizon',
          imagePath: (row['image_path'] as String?) ?? '',
        );
      }).toList();
    } catch (e) {
      Logger.error('AppDatabase.getAllSplashTemplates error: $e');
      return [];
    }
  }

  List<ChurchSplashInfo> getAllLogoTemplates() => getAllSplashTemplates();

  void saveSplashTemplate(ChurchSplashInfo splash, {int sortOrder = 0}) {
    if (_db == null) return;
    try {
      final stmt = _db!.prepare('''
        INSERT OR REPLACE INTO church_logo_templates (id, name, tagline, monogram, template, image_path, sort_order, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?);
      ''');
      stmt.execute([
        splash.id,
        splash.name,
        splash.tagline,
        splash.monogram,
        splash.template,
        splash.imagePath,
        sortOrder,
        DateTime.now().millisecondsSinceEpoch,
      ]);
      stmt.close();
    } catch (e) {
      Logger.error('AppDatabase.saveSplashTemplate error: $e');
    }
  }

  void saveLogoTemplate(ChurchSplashInfo logo, {int sortOrder = 0}) =>
      saveSplashTemplate(logo, sortOrder: sortOrder);

  void saveAllSplashTemplates(List<ChurchSplashInfo> templates) {
    if (_db == null) return;
    _db!.execute('BEGIN TRANSACTION;');
    try {
      _db!.execute('DELETE FROM church_logo_templates;');
      final now = DateTime.now().millisecondsSinceEpoch;
      final stmt = _db!.prepare('''
        INSERT INTO church_logo_templates (id, name, tagline, monogram, template, image_path, sort_order, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?);
      ''');
      for (int i = 0; i < templates.length; i++) {
        final t = templates[i];
        stmt.execute([
          t.id,
          t.name,
          t.tagline,
          t.monogram,
          t.template,
          t.imagePath,
          i,
          now,
        ]);
      }
      stmt.close();
      _db!.execute('COMMIT;');
    } catch (e) {
      _db!.execute('ROLLBACK;');
      Logger.error('AppDatabase.saveAllSplashTemplates error: $e');
    }
  }

  void saveAllLogoTemplates(List<ChurchSplashInfo> templates) =>
      saveAllSplashTemplates(templates);

  void deleteSplashTemplate(String templateId) {
    if (_db == null) return;
    try {
      _db!.execute('DELETE FROM church_logo_templates WHERE id = ?;', [
        templateId,
      ]);
    } catch (e) {
      Logger.error('AppDatabase.deleteSplashTemplate error: $e');
    }
  }

  void deleteLogoTemplate(String templateId) =>
      deleteSplashTemplate(templateId);
}
