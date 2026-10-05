// Guards the reported bug: an operator typing a contraction without its
// apostrophe ("dont worry") got zero results, because FTS5's unicode61
// tokenizer stores "don't" as the tokens `don` + `t` and the query builder
// searched only the joined spelling, which appears nowhere in the corpus. The
// search then fell through to weak topic guesses instead of the verse.
//
// Runs the exact expression the app ships (buildScriptureFtsQuery) against
// the real bundled index, so it fails if the fix is reverted.
//
// NLT is the translation under test on purpose: contractions exist only in
// the modern renderings (NLT 22 rows, MSG 26), while KJV and ASV contain
// none at all.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/services/bible_engine.dart';
import 'package:sqlite3/sqlite3.dart';

const _translation = 'NLT';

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
        ).first['c']
        as int;

void main() {
  late Database db;

  setUpAll(() {
    final file = File('assets/data/bible_translations.db');
    expect(
      file.existsSync(),
      isTrue,
      reason: 'run `python3 scripts/fetch_data_assets.py` before this test',
    );
    // Read-only: the test must never mutate the shipped asset.
    db = sqlite3.open(file.path, mode: OpenMode.readOnly);
  });

  tearDownAll(() => db.close());

  test(
    'an apostrophe-free contraction reaches the same verse as the punctuated one',
    () {
      final without = refsFor(db, 'dont worry');
      final punctuated = refsFor(db, "don't worry");

      // The reported failure: this was empty.
      expect(
        without,
        isNotEmpty,
        reason: '"dont worry" must not return zero rows',
      );
      expect(
        without,
        punctuated,
        reason: '"dont worry" must reach the same verses as "don\'t worry"',
      );
    },
  );

  test('recall holds across the other common apostrophe-free contractions', () {
    // Each of these measured zero rows on the unpunctuated side before the fix.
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
    // Pins the actual mechanism: the expanded phrase branch is what recovers
    // the rows, so removing it drops the result back to zero.
    final expanded = rowCount(db, '"don t worry"', _translation);
    expect(expanded, greaterThan(0));
    // The joined spelling alone still matches nothing, which is the bug.
    expect(rowCount(db, '"dont worry"', _translation), 0);
  });

  test('a real word is not hijacked by a contraction of the same letters', () {
    // "were" is the past tense of "be" and is in the stop-word list, so it is
    // never expanded. A non-stop-word real word that looks like a contraction
    // must also be left alone; "lets" is the case that matters, since
    // "let's" is a contraction but "lets" is a verb.
    expect(buildScriptureFtsQuery('lets go'), isNot(contains('let s')));

    // Expanding it would drag in contraction text; assert the shipped
    // expression is unchanged from the plain two-branch shape. ("go" is a
    // stop word, so it is dropped from the keyword branch.)
    expect(buildScriptureFtsQuery('lets go'), '"lets go" OR (lets*)');
  });

  test('an ordinary query with no contraction is unchanged', () {
    // Guards the dedupe: with no contraction the builder must still emit the
    // original two-branch shape, not a redundant third one. ("so" is a stop
    // word and is dropped from the keyword branch, as it always has been.)
    expect(
      buildScriptureFtsQuery('for god so loved the world'),
      '"for god so loved the world" OR (god* AND loved* AND world*)',
    );
  });
}
