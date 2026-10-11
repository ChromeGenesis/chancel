// Verifies the v5 splash-template schema change against a real SQLite engine.
//
// Two things are easy to get wrong here and impossible to catch by reading:
//   1. `ALTER TABLE ... DROP COLUMN` needs SQLite >= 3.35 and refuses to drop
//      a column another column depends on.
//   2. The retired CRUD SQL must still round-trip real rows.
//
// This builds the OLD table (with the motion columns), runs the same migration
// AppDatabase._migrateToV5 runs, then exercises the new read/write paths.
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Database db;

  setUp(() {
    db = sqlite3.openInMemory();
  });

  tearDown(() => db.close());

  /// The pre-v5 table, exactly as shipped before the columns were retired.
  void createOldTable() {
    db.execute('''
      CREATE TABLE church_logo_templates (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        tagline TEXT,
        monogram TEXT,
        template TEXT NOT NULL,
        image_path TEXT,
        animation TEXT NOT NULL DEFAULT 'emblem_pulse',
        animation_intensity REAL NOT NULL DEFAULT 0,
        sort_order INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL
      );
    ''');
  }

  Set<String> columns() => db
      .select('PRAGMA table_info(church_logo_templates);')
      .map((r) => r['name'] as String)
      .toSet();

  test('sqlite engine supports DROP COLUMN', () {
    final version = db.select('SELECT sqlite_version() AS v;').first['v'];
    // ignore: avoid_print
    print('sqlite version: $version');
    createOldTable();
    // Should throw if the engine is too old.
    expect(() => db.execute('ALTER TABLE church_logo_templates '
        'DROP COLUMN animation_intensity;'), returnsNormally);
  });

  test('v5 migration drops both retired columns and keeps the data', () {
    createOldTable();
    db.execute(
      "INSERT INTO church_logo_templates (id, name, tagline, monogram, "
      "template, image_path, animation, animation_intensity, sort_order, "
      "updated_at) VALUES ('tpl-bold', 'Church', 'Tag', 'M', 'bold', '', "
      "'bounce', 2.2, 0, 1);",
    );

    // Same sequence as AppDatabase._migrateToV5.
    final cols = columns();
    for (final col in ['animation_intensity', 'animation']) {
      if (cols.contains(col)) {
        db.execute('ALTER TABLE church_logo_templates DROP COLUMN $col;');
      }
    }

    final after = columns();
    expect(after.contains('animation'), isFalse);
    expect(after.contains('animation_intensity'), isFalse);
    // The look fields must survive the drop.
    for (final kept in [
      'id',
      'name',
      'tagline',
      'monogram',
      'template',
      'image_path',
      'sort_order',
      'updated_at',
    ]) {
      expect(after.contains(kept), isTrue, reason: '$kept must survive');
    }

    final row = db.select('SELECT * FROM church_logo_templates;').first;
    expect(row['id'], 'tpl-bold');
    expect(row['name'], 'Church');
    expect(row['template'], 'bold');
  });

  test('migration is idempotent on a table that never had the columns', () {
    // A pre-v4 install upgrading straight through: the columns are absent, so
    // the guarded drops must not throw.
    db.execute('''
      CREATE TABLE church_logo_templates (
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

    final cols = columns();
    for (final col in ['animation_intensity', 'animation']) {
      if (cols.contains(col)) {
        db.execute('ALTER TABLE church_logo_templates DROP COLUMN $col;');
      }
    }
    expect(columns().contains('animation'), isFalse);
  });

  test('new SELECT and INSERT round-trip a row', () {
    createOldTable();
    db.execute(
      "ALTER TABLE church_logo_templates DROP COLUMN animation_intensity;",
    );
    db.execute('ALTER TABLE church_logo_templates DROP COLUMN animation;');

    // Mirrors AppDatabase.saveSplashTemplate.
    final stmt = db.prepare('''
      INSERT OR REPLACE INTO church_logo_templates (id, name, tagline, monogram, template, image_path, sort_order, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?);
    ''');
    stmt.execute([
      'custom-1',
      'Grace Church',
      'All are welcome',
      'G',
      'cross_clean',
      '',
      3,
      1700000000000,
    ]);
    stmt.close();

    // Mirrors AppDatabase.getAllSplashTemplates.
    final rows = db.select(
      'SELECT id, name, tagline, monogram, template, image_path, sort_order '
      'FROM church_logo_templates ORDER BY sort_order ASC;',
    );
    expect(rows.length, 1);
    expect(rows.first['id'], 'custom-1');
    expect(rows.first['name'], 'Grace Church');
    expect(rows.first['tagline'], 'All are welcome');
    expect(rows.first['template'], 'cross_clean');
    expect(rows.first['sort_order'], 3);
  });
}