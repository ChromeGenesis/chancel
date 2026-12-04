import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/services/bible_speech_parser.dart';

/// Fuzzy typed references: the operator types shorthand into the scripture
/// search field ("jn316", "ps23") and expects the verse, not a keyword hunt.
///
/// Kept here are the rules that are easy to get wrong and hard to eyeball:
/// the glued chapter:verse split, the two-digit chapter reading, numbered
/// books holding their leading digit, alias collisions resolving to the book
/// the abbreviation actually names ("jn" is John's alias, not Jonah's), and
/// the bounds check that leaves an out-of-range chapter unresolved instead of
/// guessing.
///
/// Dropped deliberately: the explicit-verse probe (restated by the spaced
/// cases), the glued-range test that compares the parser against itself, and
/// the empty/null input probe. No UI-structure or layout assertions.
void main() {
  String? ref(String input) => BibleSpeechParser.parseReferenceString(input)?.reference;

  group('compact typed references', () {
    test('short alias glued onto a three-digit chapter:verse', () {
      expect(ref('jn316'), 'John 3:16');
      expect(ref('rom828'), 'Romans 8:28');
      expect(ref('psa231'), 'Psalms 23:1');
    });

    test('two digits read as a chapter, matching the spaced form', () {
      expect(ref('ps23'), 'Psalms 23:1');
      expect(ref('jn3'), 'John 3:1');
    });

    test('numbered books keep their leading digit', () {
      expect(ref('1cor13'), '1 Corinthians 13:1');
      expect(ref('1jn4:8'), '1 John 4:8');
      expect(ref('2tim3'), '2 Timothy 3:1');
    });
  });

  group('reference parsing regressions', () {
    test('spaced references are unchanged', () {
      expect(ref('John 3:16'), 'John 3:16');
      expect(ref('1 Corinthians 13:4-7'), '1 Corinthians 13:4-7');
      expect(ref('Genesis 1'), 'Genesis 1:1');
    });

    test('a half-typed unique book name still resolves', () {
      expect(ref('PSA 90:1'), 'Psalms 90:1');
      expect(ref('PSAL 90:1'), 'Psalms 90:1');
      expect(ref('psalm 23'), 'Psalms 23:1');
    });

    test('prose and keywords are still not references', () {
      expect(ref('grace and mercy'), isNull);
      expect(ref('love 316'), isNull);
      expect(ref('amazing grace how sweet the sound'), isNull);
    });

    test('a chapter past the end of the book stays unresolved', () {
      expect(ref('Acts 29'), isNull);
      expect(ref('jn99'), isNull);
      expect(ref('obadiah 99'), isNull);
    });

    test('nonexistent verses stay unresolved', () {
      expect(ref('Psalms 23:19'), isNull);
      expect(ref('John 3:0'), isNull);
      expect(ref('obadiah 1:999'), isNull);
      expect(ref('Genesis 1:0-2'), isNull);
      expect(ref('jn3162'), isNull);
    });

    test('alias collisions resolve to the book the abbreviation names', () {
      // 'jn' is claimed by John's aliases and — before the fix — by Jonah's
      // abbrev, which findBook reaches first because it walks the canon in
      // order. Same story for 'jud' (Judges abbrev vs Jude alias).
      expect(ref('jn3'), 'John 3:1');
      expect(ref('jud1'), 'Jude 1:1');
      expect(ref('jdg1'), 'Judges 1:1');
    });
  });
}