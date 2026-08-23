import 'dart:convert';
import 'package:sqlite3/sqlite3.dart';

import '../../models/models.dart';
import '../logger.dart';

/// Seeds default templates, service order plans, cue presets, and custom songs into SQLite.
class DatabaseSeeder {
  DatabaseSeeder._();

  /// Runs complete database seeding within a single transaction.
  static void seedAll(Database db) {
    db.execute('BEGIN TRANSACTION;');
    try {
      seedCuePresets(db);
      seedDefaultServicePlans(db);
      seedCustomSongs(db);
      db.execute('COMMIT;');
      Logger.info('DatabaseSeeder: Successfully seeded default SQLite templates, plans, and songs.');
    } catch (e) {
      db.execute('ROLLBACK;');
      Logger.error('DatabaseSeeder: Failed to seed database: $e');
      rethrow;
    }
  }

  /// Seeds standard custom songs (e.g. Eze Abata by Chinyere Udoma).
  static void seedCustomSongs(Database db) {
    final stmt = db.prepare('''
      INSERT OR REPLACE INTO custom_songs (id, title, artist, musical_key, ccli, category, sections_json, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
    ''');

    final now = DateTime.now().millisecondsSinceEpoch;
    for (final song in defaultCustomSongs) {
      stmt.execute([
        song.id,
        song.title,
        song.artist,
        song.key,
        song.ccli,
        song.category,
        json.encode(song.sections.map((s) => s.toJson()).toList()),
        now,
        now,
      ]);
    }
    stmt.close();
  }

  /// Seeds standard presets for Stage Cues, Countdowns, Church Branding, and Alerts.
  static void seedCuePresets(Database db) {
    final stmt = db.prepare('''
      INSERT OR REPLACE INTO cue_presets (id, type, title, subtitle, duration_minutes, icon_name, payload_json, sort_order)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?);
    ''');

    for (int i = 0; i < defaultStageCuePresets.length; i++) {
      final p = defaultStageCuePresets[i];
      stmt.execute([
        p.id,
        p.type.name,
        p.title,
        p.subtitle,
        p.durationMinutes,
        p.iconName,
        json.encode(p.payload),
        i,
      ]);
    }

    for (int i = 0; i < defaultCountdownPresets.length; i++) {
      final p = defaultCountdownPresets[i];
      stmt.execute([
        p.id,
        p.type.name,
        p.title,
        p.subtitle,
        p.durationMinutes,
        p.iconName,
        json.encode(p.payload),
        i,
      ]);
    }

    for (int i = 0; i < defaultSplashPresets.length; i++) {
      final p = defaultSplashPresets[i];
      stmt.execute([
        p.id,
        p.type.name,
        p.title,
        p.subtitle,
        p.durationMinutes,
        p.iconName,
        json.encode(p.payload),
        i,
      ]);
    }

    for (int i = 0; i < defaultAlertPresets.length; i++) {
      final p = defaultAlertPresets[i];
      stmt.execute([
        p.id,
        p.type.name,
        p.title,
        p.subtitle,
        p.durationMinutes,
        p.iconName,
        json.encode(p.payload),
        i,
      ]);
    }

    stmt.close();
  }

  /// Seeds default Sunday Morning, Midweek Communion, and Youth Encounter plans.
  static void seedDefaultServicePlans(Database db) {
    final planStmt = db.prepare('''
      INSERT OR REPLACE INTO service_plans (id, title, theme, leader, date, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?);
    ''');

    final cueStmt = db.prepare('''
      INSERT OR REPLACE INTO service_cues (id, plan_id, type, title, subtitle, duration_minutes, notes, is_completed, payload_json, sort_order)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
    ''');

    for (final plan in buildDefaultServicePlans()) {
      planStmt.execute([
        plan.id,
        plan.title,
        plan.theme,
        plan.leader,
        plan.date,
        plan.createdAtEpochMs,
        plan.updatedAtEpochMs,
      ]);

      for (int i = 0; i < plan.items.length; i++) {
        final cue = plan.items[i];
        cueStmt.execute([
          cue.id,
          plan.id,
          cue.type.name,
          cue.title,
          cue.subtitle,
          cue.durationMinutes,
          cue.notes,
          cue.isCompleted ? 1 : 0,
          json.encode(cue.payload),
          i,
        ]);
      }
    }

    planStmt.close();
    cueStmt.close();
  }

  // ── Seed Templates (Add sample items here for future seeding) ─────────────

  /// Template example for adding custom songs
  static final List<SongItem> defaultCustomSongs = [
    SongItem(
      id: 'song-custom-sample-template',
      title: 'Sample Song Template',
      artist: 'Sample Worship Leader',
      key: 'C',
      category: 'Worship',
      sections: [
        const SongSection(
          name: 'Verse 1',
          lines: [
            'Line 1 of sample lyrics',
            'Line 2 of sample lyrics',
          ],
        ),
        const SongSection(
          name: 'Chorus',
          lines: [
            'Chorus line 1',
            'Chorus line 2',
          ],
        ),
      ],
    ),
  ];

  /// Template example for adding stage header cues
  static const List<PresetTemplateItem> defaultStageCuePresets = [
    PresetTemplateItem(
      id: 'stage_sample_header',
      type: ServiceCueType.header,
      title: 'Sample Order Item Header',
      subtitle: 'Sample Subtitle or Ministry Role',
      durationMinutes: 5,
      iconName: 'music_note_rounded',
    ),
  ];

  /// Template example for adding countdown presets
  static const List<PresetTemplateItem> defaultCountdownPresets = [
    PresetTemplateItem(
      id: 'countdown_sample_5m',
      type: ServiceCueType.countdown,
      title: 'Sample 5-Minute Countdown',
      subtitle: 'Pre-Service Countdown',
      durationMinutes: 5,
      payload: {'countdownSeconds': 300},
    ),
  ];

  /// Template example for adding church branding/splash cards
  static const List<PresetTemplateItem> defaultSplashPresets = [
    PresetTemplateItem(
      id: 'splash_sample_card',
      type: ServiceCueType.splash,
      title: 'Sample Church Splash',
      subtitle: 'Main sanctuary display card',
      durationMinutes: 5,
      iconName: 'flare_outlined',
      payload: {'splashTemplateId': 'clean'},
    ),
  ];

  static const List<PresetTemplateItem> defaultLogoPresets = defaultSplashPresets;

  /// Template example for adding lower-third alert presets
  static const List<PresetTemplateItem> defaultAlertPresets = [
    PresetTemplateItem(
      id: 'alert_sample_ticker',
      type: ServiceCueType.alert,
      title: 'Sample Lower-Third Alert Ticker',
      subtitle: 'Marquee Notice',
      durationMinutes: 3,
      payload: {'alertText': 'Sample announcement banner text'},
    ),
  ];

  /// Template example for adding service plan templates
  static List<ServicePlan> buildDefaultServicePlans() {
    final now = DateTime.now();
    final dateStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final epoch = now.millisecondsSinceEpoch;

    return [
      ServicePlan(
        id: 'template_sample_service',
        title: 'Sample Service Template',
        theme: 'Faith and Worship',
        leader: 'Worship Team',
        date: dateStr,
        createdAtEpochMs: epoch,
        updatedAtEpochMs: epoch,
        items: const [
          ServiceCueItem(
            id: 'cue_sample_1',
            type: ServiceCueType.countdown,
            title: 'Pre-Service Countdown (5m)',
            subtitle: 'Welcome to Sanctuary',
            durationMinutes: 5,
            notes: 'Start countdown before service',
            payload: {'countdownSeconds': 300},
          ),
          ServiceCueItem(
            id: 'cue_sample_2',
            type: ServiceCueType.header,
            title: 'Opening Worship & Praise',
            subtitle: 'Worship Ministration',
            durationMinutes: 15,
            notes: 'Call to worship',
          ),
        ],
      ),
    ];
  }
}
