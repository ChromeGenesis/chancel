part of 'app_database.dart';

/// Template persistence for the three operator-editable template families
/// (splash, countdown, alert).
///
/// These live in an extension rather than on the class so the 200-line file
/// is not stretched further; extension members still sit in the same library,
/// so they can reach AppDatabase's private `_db`.
extension AppDatabaseTemplates on AppDatabase {
  // ── Splash template table ────────────────────────────────────────────────

  void _createSplashTemplateTable() {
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
  }

  // ── Countdown Preset Templates ──────────────────────────────────────────
  //
  // Schema note: only the *template* half of a countdown is stored. Runtime
  // fields (remainingSeconds, isRunning, targetEpochMs) belong to a single
  // broadcast and are recomputed every time the preset goes on air, so
  // persisting them would just freeze a stale "running" flag into the next
  // launch.
  void _createCountdownTemplateTable() {
    _db!.execute('''
      CREATE TABLE IF NOT EXISTS countdown_templates (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        subtitle TEXT,
        total_seconds INTEGER NOT NULL DEFAULT 300,
        style TEXT NOT NULL DEFAULT 'glow',
        end_message TEXT,
        count_up_when_finished INTEGER NOT NULL DEFAULT 1,
        target_time TEXT,
        sort_order INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL
      );
    ''');
  }

  void _createAlertTemplateTable() {
    _db!.execute('''
      CREATE TABLE IF NOT EXISTS alert_templates (
        id TEXT PRIMARY KEY,
        text TEXT NOT NULL,
        category TEXT,
        icon_name TEXT,
        style TEXT,
        speed TEXT,
        loop_count INTEGER NOT NULL DEFAULT 0,
        sort_order INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL
      );
    ''');
  }

  List<CountdownItem> getAllCountdownTemplates() {
    if (_db == null) return [];
    try {
      final result = _db!.select(
        'SELECT id, title, subtitle, total_seconds, style, end_message, '
        'count_up_when_finished, target_time, sort_order '
        'FROM countdown_templates ORDER BY sort_order ASC;',
      );
      return result.map((row) {
        return CountdownItem(
          id: row['id'] as String,
          title: row['title'] as String,
          subtitle: (row['subtitle'] as String?) ?? '',
          totalSeconds: (row['total_seconds'] as num?)?.toInt() ?? 300,
          style: (row['style'] as String?) ?? 'glow',
          endMessage: (row['end_message'] as String?) ?? '',
          countUpWhenFinished:
              ((row['count_up_when_finished'] as num?)?.toInt() ?? 1) != 0,
          targetTime: row['target_time'] as String?,
        );
      }).toList();
    } catch (e) {
      Logger.error('AppDatabase.getAllCountdownTemplates error: $e');
      return [];
    }
  }

  void saveCountdownTemplate(CountdownItem item, {int sortOrder = 0}) {
    if (_db == null) return;
    try {
      final stmt = _db!.prepare('''
        INSERT OR REPLACE INTO countdown_templates (id, title, subtitle, total_seconds, style, end_message, count_up_when_finished, target_time, sort_order, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
      ''');
      stmt.execute([
        item.id,
        item.title,
        item.subtitle,
        item.totalSeconds,
        item.style,
        item.endMessage,
        item.countUpWhenFinished ? 1 : 0,
        item.targetTime,
        sortOrder,
        DateTime.now().millisecondsSinceEpoch,
      ]);
      stmt.close();
    } catch (e) {
      Logger.error('AppDatabase.saveCountdownTemplate error: $e');
    }
  }

  void saveAllCountdownTemplates(List<CountdownItem> items) {
    if (_db == null) return;
    _db!.execute('BEGIN TRANSACTION;');
    try {
      _db!.execute('DELETE FROM countdown_templates;');
      for (int i = 0; i < items.length; i++) {
        saveCountdownTemplate(items[i], sortOrder: i);
      }
      _db!.execute('COMMIT;');
    } catch (e) {
      _db!.execute('ROLLBACK;');
      Logger.error('AppDatabase.saveAllCountdownTemplates error: $e');
    }
  }

  void deleteCountdownTemplate(String id) {
    if (_db == null) return;
    try {
      _db!.execute('DELETE FROM countdown_templates WHERE id = ?;', [id]);
    } catch (e) {
      Logger.error('AppDatabase.deleteCountdownTemplate error: $e');
    }
  }

  // ── Alert Preset Templates ───────────────────────────────────────────────
  //
  // isLive / createdAtEpochMs are deliberately not stored: a saved alert is a
  // script to run later, never a broadcast that is currently running.

  List<AlertItem> getAllAlertTemplates() {
    if (_db == null) return [];
    try {
      final result = _db!.select(
        'SELECT id, text, category, icon_name, style, speed, loop_count, sort_order '
        'FROM alert_templates ORDER BY sort_order ASC;',
      );
      return result.map((row) {
        return AlertItem(
          id: row['id'] as String,
          text: row['text'] as String,
          category: (row['category'] as String?) ?? 'Notice',
          iconName: (row['icon_name'] as String?) ?? 'campaign',
          style: (row['style'] as String?) ?? 'amber',
          speed: (row['speed'] as String?) ?? 'normal',
          loopCount: (row['loop_count'] as num?)?.toInt() ?? 0,
        );
      }).toList();
    } catch (e) {
      Logger.error('AppDatabase.getAllAlertTemplates error: $e');
      return [];
    }
  }

  void saveAlertTemplate(AlertItem item, {int sortOrder = 0}) {
    if (_db == null) return;
    try {
      final stmt = _db!.prepare('''
        INSERT OR REPLACE INTO alert_templates (id, text, category, icon_name, style, speed, loop_count, sort_order, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
      ''');
      stmt.execute([
        item.id,
        item.text,
        item.category,
        item.iconName,
        item.style,
        item.speed,
        item.loopCount,
        sortOrder,
        DateTime.now().millisecondsSinceEpoch,
      ]);
      stmt.close();
    } catch (e) {
      Logger.error('AppDatabase.saveAlertTemplate error: $e');
    }
  }

  void saveAllAlertTemplates(List<AlertItem> items) {
    if (_db == null) return;
    _db!.execute('BEGIN TRANSACTION;');
    try {
      _db!.execute('DELETE FROM alert_templates;');
      for (int i = 0; i < items.length; i++) {
        saveAlertTemplate(items[i], sortOrder: i);
      }
      _db!.execute('COMMIT;');
    } catch (e) {
      _db!.execute('ROLLBACK;');
      Logger.error('AppDatabase.saveAllAlertTemplates error: $e');
    }
  }

  void deleteAlertTemplate(String id) {
    if (_db == null) return;
    try {
      _db!.execute('DELETE FROM alert_templates WHERE id = ?;', [id]);
    } catch (e) {
      Logger.error('AppDatabase.deleteAlertTemplate error: $e');
    }
  }
}
