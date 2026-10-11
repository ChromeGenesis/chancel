// Verifies the countdown / alert template schema against a real SQLite engine.
//
// These tables are new (schema v6) and hand-written raw SQL, so the things
// worth pinning are: the DDL is valid, a saved preset round-trips with its
// exact field values, ordering survives, and the type conversions that differ
// from Dart (bool <-> INTEGER, int <-> REAL) behave.
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';
import 'package:rhema/services/alert_templates.dart';
import 'package:rhema/services/countdown_templates.dart';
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
    'sort_order, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);',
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
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);',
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

  test('an edited countdown round-trips with every field intact', () {
    final item = CountdownItem(
      id: 'prelude_15m',
      title: 'Renamed Prelude',
      subtitle: 'Edited Subtitle',
      totalSeconds: 1234,
      style: 'ring',
      endMessage: 'Edited End Message',
      countUpWhenFinished: false,
      targetTime: '09:30 AM',
    );
    insertCountdown(db, item);

    final read = readCountdowns(db).single;
    expect(read.id, 'prelude_15m');
    expect(read.title, 'Renamed Prelude');
    expect(read.subtitle, 'Edited Subtitle');
    expect(read.totalSeconds, 1234);
    expect(read.style, 'ring');
    expect(read.endMessage, 'Edited End Message');
    // The bool <-> INTEGER conversion is the easiest thing to get backwards.
    expect(read.countUpWhenFinished, isFalse);
    expect(read.targetTime, '09:30 AM');
  });

  test('count_up_when_finished survives as true', () {
    insertCountdown(
      db,
      CountdownItem(
        id: 'a',
        title: 'A',
        totalSeconds: 60,
        countUpWhenFinished: true,
      ),
    );
    expect(readCountdowns(db).single.countUpWhenFinished, isTrue);
  });

  test('a null target_time stays null', () {
    insertCountdown(
      db,
      CountdownItem(id: 'a', title: 'A', totalSeconds: 60),
    );
    expect(readCountdowns(db).single.targetTime, isNull);
  });

  test('re-saving the same id replaces rather than duplicates', () {
    insertCountdown(
      db,
      CountdownItem(id: 'a', title: 'Before', totalSeconds: 60),
    );
    insertCountdown(
      db,
      CountdownItem(id: 'a', title: 'After', totalSeconds: 60),
    );
    final all = readCountdowns(db);
    expect(all.length, 1);
    expect(all.single.title, 'After');
  });

  test('countdowns come back in sort_order', () {
    insertCountdown(
      db,
      CountdownItem(id: 'c', title: 'C', totalSeconds: 60),
      sortOrder: 2,
    );
    insertCountdown(
      db,
      CountdownItem(id: 'a', title: 'A', totalSeconds: 60),
      sortOrder: 0,
    );
    insertCountdown(
      db,
      CountdownItem(id: 'b', title: 'B', totalSeconds: 60),
      sortOrder: 1,
    );
    expect(readCountdowns(db).map((c) => c.id), ['a', 'b', 'c']);
  });

  test('delete removes only the targeted row', () {
    insertCountdown(
      db,
      CountdownItem(id: 'a', title: 'A', totalSeconds: 60),
    );
    insertCountdown(
      db,
      CountdownItem(id: 'b', title: 'B', totalSeconds: 60),
    );
    db.execute('DELETE FROM countdown_templates WHERE id = ?;', ['a']);
    expect(readCountdowns(db).map((c) => c.id), ['b']);
  });

  test('an edited alert round-trips with every field intact', () {
    final item = AlertItem(
      id: 'nursery_call',
      text: 'Edited message',
      category: 'Urgent',
      iconName: 'favorite',
      style: 'emerald',
      speed: 'fast',
      loopCount: 5,
    );
    insertAlert(db, item);

    final read = readAlerts(db).single;
    expect(read.id, 'nursery_call');
    expect(read.text, 'Edited message');
    expect(read.category, 'Urgent');
    expect(read.iconName, 'favorite');
    expect(read.style, 'emerald');
    expect(read.speed, 'fast');
    expect(read.loopCount, 5);
  });

  test('alert loop_count of 0 (continuous) is preserved', () {
    insertAlert(db, AlertItem(id: 'a', text: 'A'));
    expect(readAlerts(db).single.loopCount, 0);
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
  // to the store must not silently drop, rename or duplicate one, because the
  // store keys its "add missing built-ins" pass on id.

  test('every built-in countdown has a unique id', () {
    final ids = kDefaultCountdownTemplates.map((c) => c.id).toList();
    expect(ids.toSet().length, ids.length, reason: 'duplicate countdown id');
  });

  test('every built-in alert has a unique id', () {
    final ids = kDefaultAlertTemplates.map((a) => a.id).toList();
    expect(ids.toSet().length, ids.length, reason: 'duplicate alert id');
  });

  test('the built-in countdown catalog is the full original set', () {
    expect(
      kDefaultCountdownTemplates.map((c) => c.id).toSet(),
      {
        'pre_service_8am',
        'debate_session_3m',
        'welcome_10m',
        'prelude_15m',
        'sermon_30m',
        'giving_1m',
      },
    );
  });

  test('the built-in alert catalog is the full original set', () {
    expect(
      kDefaultAlertTemplates.map((a) => a.id).toSet(),
      {
        'nursery_call',
        'vehicle_notice',
        'tithes_giving',
        'sanctuary_notice',
        'ushers_meeting',
        'prayer_altar',
      },
    );
  });

  test('built-in presets carry no blank titles or messages', () {
    for (final c in kDefaultCountdownTemplates) {
      expect(c.title.trim(), isNotEmpty, reason: '${c.id} has a blank title');
    }
    for (final a in kDefaultAlertTemplates) {
      expect(a.text.trim(), isNotEmpty, reason: '${a.id} has blank text');
    }
  });
}