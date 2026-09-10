import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:rhema/services/bible_engine_interlinear.dart';

/// Tests the Strong's concordance + FTS5 definition-search service methods
/// against the real bundled `bible_strongs.db`.
///
/// The service copies the asset to the app-support directory on first use;
/// the test mocks that path to a temp dir pre-seeded with a copy of the
/// real DB, so the ~83 MB asset bundle is never loaded.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory supportDir;

  setUpAll(() async {
    final tempRoot = await Directory.systemTemp.createTemp('rhema_strongs');
    supportDir = await tempRoot.createTemp('support');
    await File('${supportDir.path}/bible_strongs.db').writeAsBytes(
      await File('assets/data/bible_strongs.db').readAsBytes(),
      flush: true,
    );
    PathProviderPlatform.instance = _MockPathProvider(supportDir);
  });

  tearDownAll(() async {
    BibleInterlinear.dispose();
    try {
      await supportDir.parent.delete(recursive: true);
    } catch (_) {}
  });

  test('countVersesByStrongs — H430 (Elohim) appears in many verses', () async {
    final count = await BibleInterlinear.countVersesByStrongs('H430');
    expect(count, greaterThan(2000));
  });

  test('countVersesByStrongs — case-insensitive id', () async {
    final lower = await BibleInterlinear.countVersesByStrongs('h430');
    final upper = await BibleInterlinear.countVersesByStrongs('H430');
    expect(lower, equals(upper));
  });

  test('countVersesByStrongs — unknown id returns 0', () async {
    expect(await BibleInterlinear.countVersesByStrongs('H99999'), 0);
  });

  test('searchByStrongs — H7225 (beginning) starts at Genesis 1:1', () async {
    final refs = await BibleInterlinear.searchByStrongs('H7225', limit: 10);
    expect(refs, isNotEmpty);
    expect(refs.first, 'Genesis 1:1');
  });

  test('searchByStrongs — canonical order across books', () async {
    final refs = await BibleInterlinear.searchByStrongs('H430', limit: 200);
    expect(refs.length, greaterThan(20));
    // Genesis first (the source rows were inserted alphabetically, so this
    // verifies the canonical re-sort actually kicked in).
    expect(refs.first.startsWith('Genesis'), isTrue);
  });

  test('searchByStrongs — respects limit', () async {
    final refs = await BibleInterlinear.searchByStrongs('H430', limit: 5);
    expect(refs.length, 5);
  });

  test('searchByStrongs — G2316 (theos) starts in Matthew', () async {
    final refs = await BibleInterlinear.searchByStrongs('G2316', limit: 50);
    expect(refs, isNotEmpty);
    expect(refs.first.startsWith('Matthew'), isTrue);
  });

  test('getVerseStrongsNumbers — John 3:16 contains G3588 and G2316', () async {
    final ids = await BibleInterlinear.getVerseStrongsNumbers('John', 3, 16);
    expect(ids, contains('G3588'));
    expect(ids, contains('G2316'));
  });

  test('searchDefinitions — "love" finds agapao (G25)', () async {
    final results = await BibleInterlinear.searchDefinitions('love');
    expect(results, isNotEmpty);
    final g25 = results.where((e) => e.id == 'G25');
    expect(g25, isNotEmpty);
    expect(g25.first.lemma, isNotEmpty);
  });

  test('searchDefinitions — greek scope excludes Hebrew entries', () async {
    final results = await BibleInterlinear.searchDefinitions(
      'love',
      language: 'greek',
    );
    expect(results, isNotEmpty);
    expect(results.every((e) => e.isGreek), isTrue);
  });

  test('searchDefinitions — hebrew scope excludes Greek entries', () async {
    final results = await BibleInterlinear.searchDefinitions(
      'love',
      language: 'hebrew',
    );
    expect(results, isNotEmpty);
    expect(results.every((e) => e.isHebrew), isTrue);
  });

  test('searchDefinitions — FTS-injected punctuation is escaped safely', () async {
    // A raw quote / OR injection attempt must not throw and must not match
    // everything.
    final results = await BibleInterlinear.searchDefinitions('" OR 1=1 --');
    expect(results.length, lessThanOrEqualTo(40));
  });

  test('searchDefinitions — empty query returns nothing', () async {
    expect(await BibleInterlinear.searchDefinitions('  '), isEmpty);
  });
}

class _MockPathProvider extends PathProviderPlatform {
  final Directory supportDir;

  _MockPathProvider(this.supportDir);

  @override
  Future<String?> getApplicationSupportPath() async => supportDir.path;
}
