import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../models/models.dart';
import '../logger.dart';
import 'database_seeder.dart';

/// Central SQLite Application Database managing service plans, cues, custom songs,
/// media items/assets, and church branding templates.
class AppDatabase {
  static final AppDatabase instance = AppDatabase._();

  static const int _currentSchemaVersion = 3;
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

  /// Initializes the SQLite application database and runs seeding/migrations.
  Future<void> init() async {
    if (_isInitialized) return;

    try {
      final docDir = await getApplicationDocumentsDirectory();
      final dbFile = File('${docDir.path}/rhema_app.db');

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

  void _checkAndMigrateSchema() {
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
    }
    _db!.execute('PRAGMA user_version = $_currentSchemaVersion;');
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

    // 4. Church Identity & Logo Templates
    _db!.execute('''
      CREATE TABLE IF NOT EXISTS church_logo_templates (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        tagline TEXT,
        monogram TEXT,
        template TEXT NOT NULL,
        image_path TEXT,
        sort_order INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL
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

  // ── Service Plans & Cues CRUD Operations ──────────────────────────────────

  List<ServicePlan> getAllPlans() {
    if (_db == null) return [];

    try {
      final plansResult = _db!.select(
        'SELECT id, title, theme, leader, date, created_at, updated_at FROM service_plans ORDER BY updated_at DESC;',
      );

      // One pass over ALL cues, grouped in memory — the old loop ran one
      // SELECT per plan (getAllPlans is called twice at startup: after open
      // and again after seeding).
      final cuesByPlan = <String, List<Map<String, Object?>>>{};
      for (final cRow in _db!.select(
        'SELECT id, plan_id, type, title, subtitle, duration_minutes, notes, is_completed, payload_json FROM service_cues ORDER BY sort_order ASC;',
      )) {
        cuesByPlan.putIfAbsent(cRow['plan_id'] as String, () => []).add(cRow);
      }

      final List<ServicePlan> plans = [];
      for (final row in plansResult) {
        final planId = row['id'] as String;

        final items = (cuesByPlan[planId] ?? const <Map<String, Object?>>[])
            .map((cRow) {
              Map<String, dynamic> payload = {};
              final payloadStr = cRow['payload_json'] as String?;
              if (payloadStr != null && payloadStr.isNotEmpty) {
                try {
                  payload = json.decode(payloadStr) as Map<String, dynamic>;
                } catch (_) {}
              }

              return ServiceCueItem(
                id: cRow['id'] as String,
                type: ServiceCueType.fromString(cRow['type'] as String?),
                title: cRow['title'] as String,
                subtitle: (cRow['subtitle'] as String?) ?? '',
                durationMinutes: (cRow['duration_minutes'] as int?) ?? 5,
                notes: (cRow['notes'] as String?) ?? '',
                isCompleted: (cRow['is_completed'] as int? ?? 0) == 1,
                payload: payload,
              );
            })
            .toList();

        plans.add(
          ServicePlan(
            id: planId,
            title: row['title'] as String,
            theme: (row['theme'] as String?) ?? '',
            leader: (row['leader'] as String?) ?? '',
            date: (row['date'] as String?) ?? '',
            createdAtEpochMs: (row['created_at'] as int?) ?? 0,
            updatedAtEpochMs: (row['updated_at'] as int?) ?? 0,
            items: items,
          ),
        );
      }

      return plans;
    } catch (e) {
      Logger.error('AppDatabase.getAllPlans error: $e');
      return [];
    }
  }

  // Cached prepared statements for savePlan (#78): it runs per cue edit, so
  // preparing + closing the upserts on every call wasted work. The statements
  // are immutable SQL reused with fresh bindings each call. Note: AppDatabase
  // has no close method (the connection lives for the process lifetime), so
  // there is no finalize-on-close hook; the statements die with the DB.
  PreparedStatement? _planUpsertStmt;
  PreparedStatement? _cueUpsertStmt;

  void savePlan(ServicePlan plan) {
    if (_db == null) return;

    _db!.execute('BEGIN TRANSACTION;');
    try {
      final planStmt = _planUpsertStmt ??= _db!.prepare('''
        INSERT OR REPLACE INTO service_plans (id, title, theme, leader, date, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?);
      ''');

      planStmt.execute([
        plan.id,
        plan.title,
        plan.theme,
        plan.leader,
        plan.date,
        plan.createdAtEpochMs,
        plan.updatedAtEpochMs,
      ]);

      // Diff against the stored cue rows and write only what changed. Cue
      // mutations used to DELETE + re-INSERT every row of the plan, so even
      // a single notes edit cost O(plan size) — this keeps writes
      // proportional to the actual change (reorders still rewrite most rows'
      // sort_order, but those are rare drag actions).
      final existing = _db!.select(
        'SELECT id, type, title, subtitle, duration_minutes, notes, is_completed, payload_json, sort_order FROM service_cues WHERE plan_id = ?;',
        [plan.id],
      );
      final existingById = {
        for (final row in existing) row['id'] as String: row,
      };

      final upsertStmt = _cueUpsertStmt ??= _db!.prepare('''
        INSERT OR REPLACE INTO service_cues (id, plan_id, type, title, subtitle, duration_minutes, notes, is_completed, payload_json, sort_order)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
      ''');

      final keptIds = <String>{};
      for (int i = 0; i < plan.items.length; i++) {
        final cue = plan.items[i];
        keptIds.add(cue.id);
        final payloadJson = json.encode(cue.payload);
        final row = existingById[cue.id];
        final unchanged =
            row != null &&
            row['type'] == cue.type.name &&
            row['title'] == cue.title &&
            row['subtitle'] == cue.subtitle &&
            row['duration_minutes'] == cue.durationMinutes &&
            row['notes'] == cue.notes &&
            (row['is_completed'] as int? ?? 0) == (cue.isCompleted ? 1 : 0) &&
            row['payload_json'] == payloadJson &&
            row['sort_order'] == i;
        if (unchanged) continue;
        upsertStmt.execute([
          cue.id,
          plan.id,
          cue.type.name,
          cue.title,
          cue.subtitle,
          cue.durationMinutes,
          cue.notes,
          cue.isCompleted ? 1 : 0,
          payloadJson,
          i,
        ]);
      }

      for (final row in existing) {
        final id = row['id'] as String;
        if (!keptIds.contains(id)) {
          _db!.execute('DELETE FROM service_cues WHERE id = ?;', [id]);
        }
      }

      _db!.execute('COMMIT;');
    } catch (e) {
      _db!.execute('ROLLBACK;');
      Logger.error('AppDatabase.savePlan error for ${plan.id}: $e');
      rethrow;
    }
  }

  void deletePlan(String planId) {
    if (_db == null) return;
    try {
      _db!.execute('DELETE FROM service_plans WHERE id = ?;', [planId]);
    } catch (e) {
      Logger.error('AppDatabase.deletePlan error for $planId: $e');
    }
  }

  // ── Cue Presets & Templates Operations ───────────────────────────────────

  // Preset cache (#54): the cue pickers call getPresets from build(), so
  // every rebuild of a stage/countdown/splash/alert picker ran a synchronous
  // SELECT. Load once, serve filtered copies from memory; savePreset busts it.
  List<PresetTemplateItem>? _presetCache;

  List<PresetTemplateItem> getPresets({ServiceCueType? type}) {
    final cache = _presetCache ??= _loadAllPresets();
    if (type == null) return List.of(cache);
    return cache.where((p) => p.type == type).toList();
  }

  List<PresetTemplateItem> _loadAllPresets() {
    if (_db == null) return [];

    try {
      final ResultSet result = _db!.select(
        'SELECT id, type, title, subtitle, duration_minutes, icon_name, payload_json, sort_order FROM cue_presets ORDER BY sort_order ASC;',
      );

      return result.map((row) {
        Map<String, dynamic> payload = {};
        final payloadStr = row['payload_json'] as String?;
        if (payloadStr != null && payloadStr.isNotEmpty) {
          try {
            payload = json.decode(payloadStr) as Map<String, dynamic>;
          } catch (_) {}
        }

        return PresetTemplateItem(
          id: row['id'] as String,
          type: ServiceCueType.fromString(row['type'] as String?),
          title: row['title'] as String,
          subtitle: (row['subtitle'] as String?) ?? '',
          durationMinutes: (row['duration_minutes'] as int?) ?? 5,
          iconName: (row['icon_name'] as String?) ?? '',
          payload: payload,
          sortOrder: (row['sort_order'] as int?) ?? 0,
        );
      }).toList();
    } catch (e) {
      Logger.error('AppDatabase.getPresets error: $e');
      return [];
    }
  }

  void savePreset(PresetTemplateItem preset) {
    if (_db == null) return;
    try {
      final stmt = _db!.prepare('''
        INSERT OR REPLACE INTO cue_presets (id, type, title, subtitle, duration_minutes, icon_name, payload_json, sort_order)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?);
      ''');
      stmt.execute([
        preset.id,
        preset.type.name,
        preset.title,
        preset.subtitle,
        preset.durationMinutes,
        preset.iconName,
        json.encode(preset.payload),
        preset.sortOrder,
      ]);
      stmt.close();
      _presetCache = null;
    } catch (e) {
      Logger.error('AppDatabase.savePreset error: $e');
    }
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
        json.encode(song.sections.map((s) => s.toJson()).toList()),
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
        'SELECT path FROM media_file_paths WHERE media_type = ? ORDER BY added_at DESC;',
        [mediaType],
      );
      return result.map((r) => r['path'] as String).toList();
    } catch (e) {
      Logger.error('AppDatabase.getMediaFilePaths error: $e');
      return [];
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

  // ── Church Splash & Identity Templates ───────────────────────────────────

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
          template: (row['template'] as String?) ?? 'clean',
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
