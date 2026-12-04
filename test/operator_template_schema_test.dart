// Verifies the countdown / alert template schema against a real SQLite engine.
//
// These tables are new (schema v6) and hand-written raw SQL, so the things
// worth pinning are that the DDL is valid, that an edited preset round-trips
// with its exact field values, and that the type conversions that differ from
// Dart (bool <-> INTEGER, int <-> REAL) are not lossy or inverted — a silently
// flipped `count_up_when_finished` would count the wrong way on air. Runtime
// timer state must never be persisted into a template row.
//
// Dropped deliberately: the single-column cases (`count_up_when_finished`
// true, null `target_time`, re-save-replaces, sort_order ordering, single-row
// delete) — each is a fragment of the round-trip or of the SQL's own
// `INSERT OR REPLACE` / `ORDER BY` text rather than a defect — and the
// "built-in catalog is the full original set" list, which is a snapshot of
// data. Id uniqueness is kept: the store's add-missing-built-ins pass keys on
// id, so a duplicate would drop a preset. Do not re-add the rest.
import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/models/models.dart';
import 'package:chancel/services/alert_templates.dart';
import 'package:chancel/services/countdown_templates.dart';
import 'package:sqlite3/sqlite3.dart';

/// Creates both tables exactly as AppDatabase does.
void createTemplateTables(Database db) {
  db.execute('''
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
  db.execute('''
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

void insertCountdown(
  Database db,
  CountdownItem item, {
  int sortOrder = 0,
}) {
  db.execute(
    'INSERT OR REPLACE INTO countdown_templates (id, title, subtitle, '
    'total_seconds, style, end_message, count_up_when_finished, target_time, '
    'sort_order, updated_at) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?);',
    [
      item.id,
      item.title,
      item.subtitle,
      item.totalSeconds,
      item.style,
      item.endMessage,
      item.countUpWhenFinished ? 1 : 0,
      item.targetTime,
      sortOrder,
      1700000000000,
    ],
  );
}

/// Mirrors AppDatabase.getAllCountdownTemplates.
List<CountdownItem> readCountdowns(Database db) {
  return db
      .select(
        'SELECT id, title, subtitle, total_seconds, style, end_message, '
        'count_up_when_finished, target_time, sort_order '
        'FROM countdown_templates ORDER BY sort_order ASC;',
      )
      .map(
        (row) => CountdownItem(
          id: row['id'] as String,
          title: row['title'] as String,
          subtitle: (row['subtitle'] as String?) ?? '',
          totalSeconds: (row['total_seconds'] as num?)?.toInt() ?? 300,
          style: (row['style'] as String?) ?? 'glow',
          endMessage: (row['end_message'] as String?) ?? '',
          countUpWhenFinished:
              ((row['count_up_when_finished'] as num?)?.toInt() ?? 1) != 0,
          targetTime: row['target_time'] as String?,
        ),
      )
      .toList();
}

void insertAlert(Database db, AlertItem item, {int sortOrder = 0}) {
  db.execute(
    'INSERT OR REPLACE INTO alert_templates (id, text, category, icon_name, '
    'style, speed, loop_count, sort_order, updated_at) '
    'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?);',
    [
      item.id,
      item.text,
      item.category,
      item.iconName,
      item.style,
      item.speed,
      item.loopCount,
      sortOrder,
      1700000000000,
    ],
  );
}

/// Mirrors AppDatabase.getAllAlertTemplates.
List<AlertItem> readAlerts(Database db) {
  return db
      .select(
        'SELECT id, text, category, icon_name, style, speed, loop_count, sort_order '
        'FROM alert_templates ORDER BY sort_order ASC;',
      )
      .map(
        (row) => AlertItem(
          id: row['id'] as String,
          text: row['text'] as String,
          category: (row['category'] as String?) ?? 'Notice',
          iconName: (row['icon_name'] as String?) ?? 'campaign',
          style: (row['style'] as String?) ?? 'amber',
          speed: (row['speed'] as String?) ?? 'normal',
          loopCount: (row['loop_count'] as num?)?.toInt() ?? 0,
        ),
      )
      .toList();
}

void main() {
  late Database db;

  setUp(() {
    db = sqlite3.openInMemory();
    createTemplateTables(db);
  });

  tearDown(() => db.close());

  test('an edited template round-trips with every field intact', () {
    final countdown = CountdownItem(
      id: 'prelude_15m',
      title: 'Renamed Prelude',
      subtitle: 'Edited Subtitle',
      totalSeconds: 1234,
      style: 'ring',
      endMessage: 'Edited End Message',
      countUpWhenFinished: false,
      targetTime: '09:30 AM',
    );
    insertCountdown(db, countdown);

    final readCountdown = readCountdowns(db).single;
    expect(readCountdown.id, 'prelude_15m');
    expect(readCountdown.title, 'Renamed Prelude');
    expect(readCountdown.subtitle, 'Edited Subtitle');
    expect(readCountdown.totalSeconds, 1234);
    expect(readCountdown.style, 'ring');
    expect(readCountdown.endMessage, 'Edited End Message');
    // The bool <-> INTEGER conversion is the easiest thing to get backwards.
    expect(readCountdown.countUpWhenFinished, isFalse);
    expect(readCountdown.targetTime, '09:30 AM');

    final alert = AlertItem(
      id: 'nursery_call',
      text: 'Edited message',
      category: 'Urgent',
      iconName: 'favorite',
      style: 'emerald',
      speed: 'fast',
      loopCount: 5,
    );
    insertAlert(db, alert);

    final readAlert = readAlerts(db).single;
    expect(readAlert.id, 'nursery_call');
    expect(readAlert.text, 'Edited message');
    expect(readAlert.category, 'Urgent');
    expect(readAlert.iconName, 'favorite');
    expect(readAlert.style, 'emerald');
    expect(readAlert.speed, 'fast');
    expect(readAlert.loopCount, 5);
  });

  test('a template never carries stale live state', () {
    // The countdown editor resolves a target time into totalSeconds at save
    // time. Reading it back must give the stored total, not a running timer.
    insertCountdown(
      db,
      CountdownItem(
        id: 'a',
        title: 'A',
        totalSeconds: 300,
        isRunning: true,
        remainingSeconds: 42,
        targetEpochMs: 1700000000000,
      ),
    );
    final read = readCountdowns(db).single;
    // The columns for those runtime fields do not exist at all, so they
    // necessarily come back at their model defaults.
    expect(read.isRunning, isFalse);
    expect(read.remainingSeconds, 300);
    expect(read.targetEpochMs, 0);
  });

  // ── Built-in catalogs ────────────────────────────────────────────────────
  //
  // These presets used to be hardcoded inside the deck widgets. Moving them
  // to the store must not duplicate one, because the store keys its
  // "add missing built-ins" pass on id.

  test('every built-in countdown and alert has a unique id', () {
    final countdownIds = kDefaultCountdownTemplates.map((c) => c.id).toList();
    expect(
      countdownIds.toSet().length,
      countdownIds.length,
      reason: 'duplicate countdown id',
    );
    final alertIds = kDefaultAlertTemplates.map((a) => a.id).toList();
    expect(
      alertIds.toSet().length,
      alertIds.length,
      reason: 'duplicate alert id',
    );
  });
}