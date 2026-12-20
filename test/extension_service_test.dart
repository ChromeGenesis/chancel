import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:chancel/models/extension_models.dart';
import 'package:chancel/services/bible_engine.dart' as engine;
import 'package:chancel/services/extension_cache.dart';
import 'package:chancel/services/extension_service.dart';
import 'package:chancel/services/extension_urls.dart';

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.root);
  final String root;

  @override
  Future<String?> getApplicationSupportPath() async => root;
}

void main() {
  late Directory supportDir;
  late PathProviderPlatform originalPathProvider;
  late HttpServer server;
  late ExtensionService service;
  late String packageJson;
  late String contentJson;
  late String checksum;
  late String packageUrl;
  late String contentUrl;
  late String registryUrl;

  setUpAll(() async {
    supportDir = await Directory.systemTemp.createTemp('chancel_ext_test');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProvider(supportDir.path);

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final base = 'http://127.0.0.1:${server.port}';
    packageUrl = '$base/package.json';
    contentUrl = '$base/content.json';
    registryUrl = '$base/registry.json';

    contentJson = json.encode({
      'songs': [
        {
          'id': 'a',
          'title': 'Song A',
          'artist': 'Author A',
          'sections': [
            {
              'name': 'Verse 1',
              'lines': ['Line A1', 'Line A2'],
            },
          ],
        },
        {
          'id': 'b',
          'title': 'Song B',
          'artist': 'Author B',
          'sections': [
            {
              'name': 'Chorus',
              'lines': ['Line B1'],
            },
          ],
        },
      ],
      'translations': [
        {
          'id': 'TEST',
          'name': 'Test Version',
          'verses': [
            {'book': 1, 'chapter': 1, 'verse': 1, 'text': 'Verse text'},
          ],
        },
        {
          'id': 'NIVX',
          'name': 'New International Version',
          'verses': [
            {'book': 1, 'chapter': 1, 'verse': 1, 'text': 'NIV verse text'},
          ],
        },
      ],
      'lyrics': [
        {
          'title': 'Song A',
          'artist': 'Author A',
          'text': '[Verse 1]\nFilled lyric',
        },
      ],
    });

    packageJson = json.encode({
      'manifest': {
        'id': 'test-pack',
        'name': 'Test Pack',
        'version': '1.0.0',
        'capabilities': [
          'song_provider',
          'scripture_provider',
          'lyrics_provider',
        ],
      },
      'source': {
        'kind': 'url',
        'url': contentUrl,
        'version': '1',
        'checksum': sha256.convert(utf8.encode(contentJson)).toString(),
      },
    });
    checksum = sha256.convert(utf8.encode(packageJson)).toString();

    server.listen((request) async {
      final response = request.response
        ..headers.contentType = ContentType('application', 'json');
      switch (request.uri.path) {
        case '/package.json':
          response.write(packageJson);
        case '/content.json':
          response.write(contentJson);
        case '/registry.json':
          response.write(
            json.encode({
              'entries': [
                {
                  'url': packageUrl,
                  'sha256': checksum,
                  'manifest': {
                    'id': 'test-pack',
                    'name': 'Test Pack',
                    'version':
                        ((json.decode(packageJson) as Map)['manifest']
                            as Map)['version'],
                    'capabilities': ['song_provider'],
                  },
                },
              ],
            }),
          );
        default:
          response.statusCode = HttpStatus.notFound;
      }
      await response.close();
    });

    service = ExtensionService.instance;
    await service.init();
  });

  tearDownAll(() async {
    await server.close(force: true);
    PathProviderPlatform.instance = originalPathProvider;
    await supportDir.delete(recursive: true);
  });

  test('installs a pointer package without downloading content', () async {
    expect(await service.installFromUrl(packageUrl), isNull);
    expect(service.installed.length, 1);
    expect(service.installed.first.source.location, contentUrl);
    expect(service.installed.first.sha256, checksum);
  });

  test('download progress is reported to callers', () async {
    final events = <(int, int?)>[];
    final bytes = await fetchValidatedBytes(
      contentUrl,
      onProgress: (received, total) => events.add((received, total)),
    );
    expect(events, isNotEmpty);
    expect(events.last.$1, bytes.length);
  });

  test('caches content on disk in the background', () async {
    await ExtensionCache.instance.prefetch(service.installed);
    final status = service.syncStatus('test-pack');
    expect(status.state, ExtensionSyncState.ready);
    expect(status.detail, contains('songs'));
    final results = await service.searchSongs('Song A');
    expect(results.length, 2);
    final songA = results.firstWhere((s) => s.title == 'Song A');
    expect(songA.sections.first.lines, ['Line A1', 'Line A2']);

    final cacheDir = Directory(
      '${supportDir.path}${Platform.pathSeparator}extensions'
      '${Platform.pathSeparator}cache',
    );
    expect(
      File(
        '${cacheDir.path}${Platform.pathSeparator}test-pack.db',
      ).existsSync(),
      isTrue,
    );
  });

  test('reads translation summaries, verses on demand and lyrics', () async {
    await service.refreshTranslationIndex();
    final summaries = await service.translations();
    expect(summaries.map((t) => t.id), containsAll(['TEST', 'NIVX']));
    expect(summaries.first.verses, isEmpty);
    expect(await service.translationCodes(), containsAll(['TEST', 'NIV']));
    expect(await service.translationCodes(), isNot(contains('NIVX')));
    expect(service.hasTranslation('test'), isTrue);
    expect(service.hasTranslation('NIV'), isTrue);
    expect(service.hasTranslation('NIVX'), isTrue);
    expect(service.displayTranslationCode('NIVX'), 'NIV');
    expect(service.translationLabel('NIV'), 'New International Version');
    expect(service.translationLabel('NIVX'), 'New International Version');
    expect(
      engine.BibleEngine.translationLabel('NIV'),
      'New International Version',
    );
    expect(engine.BibleEngine.translationKind('NIV'), 'Extension');
    expect(engine.BibleEngine.displayTranslationCode('NIVX'), 'NIV');
    expect(await engine.BibleEngine.availableTranslations(), contains('NIV'));
    expect(service.cachedTranslationCodes, contains('NIV'));
    expect(service.cachedTranslationCodes, isNot(contains('NIVX')));

    final byReference = await service.versesForReference(
      'TEST',
      book: 1,
      chapter: 1,
      verseStart: 1,
    );
    expect(byReference.first.text, 'Verse text');

    final cleanAlias = await service.versesForReference(
      'NIV',
      book: 1,
      chapter: 1,
      verseStart: 1,
    );
    expect(cleanAlias.first.text, 'NIV verse text');

    final verses = await service.versesOf('test-pack', 'TEST', book: 1);
    expect(verses.first.text, 'Verse text');
    expect(
      await service.lyricsFor('Song A', 'Author A'),
      contains('Filled lyric'),
    );
    expect(await service.lyricsFor('Unknown', 'Nobody'), isNull);
  });

  test('loads one full song on demand', () async {
    final song = await service.getSong('test-pack', 'b');
    expect(song?.title, 'Song B');
    expect(song?.sections.first.lines, ['Line B1']);
  });

  test('rejects a checksum mismatch without installing', () async {
    final error = await service.installBytes(
      utf8.encode(packageJson),
      expectedSha256: 'bad-checksum',
    );
    expect(error, contains('Checksum mismatch'));
    expect(service.installed.length, 1);
  });

  test('registry loads and supplies the expected checksum', () async {
    expect(await service.addRegistry(registryUrl), isNull);
    expect(service.registryEntries(registryUrl).first.sha256, checksum);
  });

  test('disabling a provider removes its search results', () async {
    service.setEnabled('test-pack', false);
    expect(await service.searchSongs('Song A'), isEmpty);
    service.setEnabled('test-pack', true);
    expect((await service.searchSongs('Song A')).length, 2);
  });

  test('lyric text search finds entries that fill bundled songs', () async {
    final hits = await service.searchLyricText('filled lyric');
    final song = hits.firstWhere((hit) => hit.title == 'Song A');
    expect(song.artist, 'Author A');
    expect(song.text, contains('Filled lyric'));

    // FTS must ignore case and punctuation, matching how an operator types.
    final punctuated = await service.searchLyricText('FILLED, lyric!');
    expect(punctuated.map((hit) => hit.title), contains('Song A'));
  });

  test('GitHub repo URLs resolve to registry.json', () {
    expect(
      ExtensionService.normalizeRegistryUrl(
        'https://github.com/ChromeGenesis/rhema-extensions',
      ),
      'https://raw.githubusercontent.com/ChromeGenesis/rhema-extensions/main/registry.json',
    );
    expect(
      ExtensionService.normalizeRegistryUrl(
        'https://github.com/owner/repo/tree/dev',
      ),
      'https://raw.githubusercontent.com/owner/repo/dev/registry.json',
    );
    expect(
      ExtensionService.normalizeRegistryUrl('https://rhema-extensions.web.app'),
      'https://rhema-extensions.web.app/registry.json',
    );
    expect(
      ExtensionService.normalizeRegistryUrl(
        'https://rhema-extensions.web.app/',
      ),
      'https://rhema-extensions.web.app/registry.json',
    );
    const raw =
        'https://raw.githubusercontent.com/owner/repo/main/registry.json';
    expect(ExtensionService.normalizeRegistryUrl(raw), raw);
  });

  test('detects a registry change and upgrades the cache in place', () async {
    await service.setAutoUpdateExtensions(false);
    final nextContent = json.encode({
      'songs': [
        {
          'id': 'a',
          'title': 'Song A',
          'artist': 'Author A',
          'sections': [
            {
              'name': 'Verse 1',
              'lines': ['Line A1', 'Line A2'],
            },
          ],
        },
        {
          'id': 'b',
          'title': 'Song B',
          'artist': 'Author B',
          'sections': [
            {
              'name': 'Chorus',
              'lines': ['Line B1'],
            },
          ],
        },
        {'id': 'c', 'title': 'Song C', 'artist': 'Author C', 'sections': []},
      ],
      'translations': [
        {
          'id': 'TEST',
          'name': 'Test Version',
          'verses': [
            {'book': 1, 'chapter': 1, 'verse': 1, 'text': 'Verse text'},
          ],
        },
      ],
      'lyrics': [
        {
          'title': 'Song A',
          'artist': 'Author A',
          'text': '[Verse 1]\nFilled lyric',
        },
        {
          'title': 'Song C',
          'artist': 'Author C',
          'text': '[Verse 1]\nSong C lyric',
        },
        {
          'title': 'New Song',
          'artist': 'New Artist',
          'text': '[Verse 1]\nBrand new line\n\n[Chorus]\nChorus line',
        },
      ],
    });
    packageJson = json.encode({
      'manifest': {
        'id': 'test-pack',
        'name': 'Test Pack',
        'version': '1.0.1',
        'capabilities': [
          'song_provider',
          'scripture_provider',
          'lyrics_provider',
        ],
      },
      'source': {
        'kind': 'url',
        'url': contentUrl,
        'version': '2',
        'checksum': sha256.convert(utf8.encode(nextContent)).toString(),
      },
    });
    contentJson = nextContent;
    checksum = sha256.convert(utf8.encode(packageJson)).toString();

    expect(await service.addRegistry(registryUrl), isNull);
    await service.checkForUpdates();
    expect(service.updateCount, 1);
    expect(service.updates['test-pack']?.version, '1.0.1');

    expect(await service.applyAvailableUpdates(), 1);
    expect(service.updateCount, 0);
    expect(service.installed.first.manifest.version, '1.0.1');
    expect(service.syncStatus('test-pack').state, ExtensionSyncState.ready);

    final results = await service.searchSongs('Song');
    expect(results.map((song) => song.title).toSet(), {
      'Song A',
      'Song B',
      'Song C',
    });
    expect(
      await service.lyricsFor('Song A', 'Author A'),
      contains('Filled lyric'),
    );
    // The incremental update must also refresh the lyrics FTS index.
    final lyricHits = await service.searchLyricText('brand new line');
    expect(lyricHits.map((hit) => hit.title), contains('New Song'));

    // A metadata-only song row still opens with the text from its matching
    // lyrics entry instead of a blank lyric view.
    final songC = await service.getSong('test-pack', 'c');
    expect(songC?.sections.single.lines.single, 'Song C lyric');
  });

  test('offers lyric-only songs, then adds them on acceptance', () async {
    // The content carries "New Song" as lyrics only. It must not appear in
    // the library unasked, and the operator must get a concrete offer.
    final offers = await service.pendingLyricSongOffers();
    expect(offers.length, 1);
    expect(offers.first.extensionId, 'test-pack');
    expect(offers.first.count, 1);

    var library = await service.librarySongs();
    expect(library.map((song) => song.title), isNot(contains('New Song')));
    expect(
      (await service.searchSongs('Brand new line')).map((song) => song.title),
      isNot(contains('New Song')),
    );

    // "Not now" silences the banner but keeps the offer reachable in Settings.
    await service.dismissLyricSongOffer('test-pack');
    expect(await service.pendingLyricSongOffers(), isEmpty);
    final kept = await service.pendingLyricSongOffers(includePrompted: true);
    expect(kept.single.prompted, isTrue);
    expect(kept.single.count, 1);

    expect(await service.includeLyricSongs('test-pack'), 1);
    expect(await service.pendingLyricSongOffers(), isEmpty);
    expect(
      await service.pendingLyricSongOffers(includePrompted: true),
      isEmpty,
    );

    library = await service.librarySongs();
    final newSong = library.firstWhere((song) => song.title == 'New Song');
    expect(newSong.artist, 'New Artist');
    // Metadata only until the operator opens it.
    expect(newSong.sections, isEmpty);

    final full = await service.getSong(
      'test-pack',
      newSong.id.substring(newSong.id.indexOf(':') + 1),
    );
    expect(full?.sections.first.name, 'Verse 1');
    expect(full?.sections.first.lines, ['Brand new line']);
    expect(full?.sections.last.name, 'Chorus');

    final results = await service.searchSongs('Brand new line');
    expect(results.map((song) => song.title), contains('New Song'));
  });

  test('uninstall removes the package and its cache', () async {
    await service.uninstall('test-pack');
    expect(service.installed, isEmpty);
    expect(await service.searchSongs('Song A'), isEmpty);
  });
}
