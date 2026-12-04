// Guards the reported bug: an operator typing a contraction without its
// apostrophe ("dont worry") got zero results, because FTS5's unicode61
// tokenizer stores "don't" as the tokens `don` + `t` and the query builder
// searched only the joined spelling, which appears nowhere in the corpus.
//
// The modern translations that exposed this bug now live in an extension, so
// the test uses a tiny in-memory corpus with the same wording instead of
// depending on the bundled asset. It still runs the exact expression the app
// ships (buildScriptureFtsQuery / buildVerseFtsQuery).
import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/services/bible_engine.dart';
import 'package:sqlite3/sqlite3.dart';

const _translation = 'TEST';

/// Verse references (book chapter:verse) the shipped query returns.
Set<String> refsFor(Database db, String typed, {int limit = 50}) {
  final fts = buildScriptureFtsQuery(typed);
  expect(fts, isNotEmpty, reason: 'no FTS expression built for "$typed"');
  final (:sql, :params) = buildVerseFtsQuery(
    ftsQuery: fts,
    searchCode: _translation,
    displayCode: _translation,
    testament: 'all',
    limit: limit,
  );
  return db
      .select(sql, params)
      .map((r) => '${r['book_name']} ${r['chapter']}:${r['verse']}')
      .toSet();
}

int rowCount(Database db, String fts, String translation) =>
    db.select(
          'SELECT count(*) AS c FROM verses_fts WHERE verses_fts MATCH ? AND translation = ?',
          [fts, translation],
        ).first['c'] as int;

void main() {
  late Database db;

  setUpAll(() {
    db = sqlite3.openInMemory();
    db.execute('''
      CREATE TABLE verses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        book_index INTEGER NOT NULL,
        book_name TEXT NOT NULL,
        chapter INTEGER NOT NULL,
        verse INTEGER NOT NULL
      );
      CREATE VIRTUAL TABLE verses_fts USING fts5(
        text, translation UNINDEXED, verse_id UNINDEXED,
        tokenize='unicode61'
      );
    ''');
    final verseStmt = db.prepare(
      'INSERT INTO verses(book_index, book_name, chapter, verse) VALUES (?, ?, ?, ?);',
    );
    final ftsStmt = db.prepare(
      'INSERT INTO verses_fts(text, translation, verse_id) VALUES (?, ?, ?);',
    );
    const fixtures = [
      "Don't worry, the Lord is near",
      "Didn't he say the same thing?",
      "Isn't he the one we expected?",
      "We've been waiting for this day",
    ];
    db.execute('BEGIN TRANSACTION;');
    for (var i = 0; i < fixtures.length; i++) {
      verseStmt.execute([40, 'Fixture', 1, i + 1]);
      ftsStmt.execute([fixtures[i], _translation, i + 1]);
    }
    db.execute('COMMIT;');
    verseStmt.close();
    ftsStmt.close();
  });

  tearDownAll(() => db.close());

  test(
    'an apostrophe-free contraction reaches the same verse as the punctuated one',
    () {
      final without = refsFor(db, 'dont worry');
      final punctuated = refsFor(db, "don't worry");

      expect(without, isNotEmpty, reason: '"dont worry" must not return zero rows');
      expect(
        without,
        punctuated,
        reason: '"dont worry" must reach the same verses as "don\'t worry"',
      );
    },
  );

  test('recall holds across the other common apostrophe-free contractions', () {
    const pairs = <(String, String)>[
      ('didnt he', "didn't he"),
      ('isnt he', "isn't he"),
      ('weve been', "we've been"),
    ];
    for (final (plain, withApostrophe) in pairs) {
      expect(
        refsFor(db, plain),
        refsFor(db, withApostrophe),
        reason: '"$plain" must reach the same verses as "$withApostrophe"',
      );
    }
  });

  test('the fix lives in the query, not in a loosened corpus', () {
    final expanded = rowCount(db, '"don t worry"', _translation);
    expect(expanded, greaterThan(0));
    expect(rowCount(db, '"dont worry"', _translation), 0);
  });

  test('a real word is not hijacked by a contraction of the same letters', () {
    expect(buildScriptureFtsQuery('lets go'), isNot(contains('let s')));
    expect(buildScriptureFtsQuery('lets go'), '"lets go" OR (lets*)');
  });
}
