import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/services/bible_engine.dart';

/// Spoken detection feeds auto-push, so a phantom citation can reach the
/// projector. These cases pin the parser and detector to the same refs.
List<String> refs(String text) => BibleEngine.detectBibleReferences(text)
    .map((d) => d.reference)
    .toList();

void main() {
  test('two-digit chapters do not fabricate a 2:3 phantom', () {
    expect(refs('Psalm 23'), ['Psalms 23:1']);
    expect(refs('Hebrews 11'), ['Hebrews 11:1']);
    expect(refs('Romans 13:1'), ['Romans 13:1']);
    expect(refs('1 Corinthians 13'), ['1 Corinthians 13:1']);
  });

  test('numbered books do not also emit the bare book', () {
    expect(refs('1 John 3:16'), ['1 John 3:16']);
    expect(refs('2 John 1:1'), ['2 John 1:1']);
    expect(refs('2 Timothy 3:16'), ['2 Timothy 3:16']);
  });

  test('invalid ranges are rejected like typed references', () {
    expect(refs('John 3:16-2'), isEmpty);
    expect(refs('John 3:16-999999'), isEmpty);
  });

  test('spoken "chapter 3 verse 16" does not add a chapter-only phantom', () {
    expect(refs('John 3 verse 16'), ['John 3:16']);
    expect(refs('John chapter 3 verse 16'), ['John 3:16']);
  });

  test('hundreds phrasing keeps word boundaries', () {
    expect(
      BibleEngine.normalizeSpokenWords('one hundred years'),
      '100 years',
    );
  });

  test('unusual common spellings resolve', () {
    expect(
      BibleEngine.parseReferenceString('Zachariah 1:1')?.book,
      'Zechariah',
    );
  });
}
