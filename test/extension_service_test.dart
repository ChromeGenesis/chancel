import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:rhema/models/extension_models.dart';
import 'package:rhema/services/extension_service.dart';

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
  late String checksum;
  late String packageUrl;
  late String registryUrl;

  setUpAll(() async {
    supportDir = await Directory.systemTemp.createTemp('rhema_ext_test');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProvider(supportDir.path);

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
      'songs': [
        {
          'id': 'a',
          'title': 'Song A',
          'artist': 'Author A',
          'sections': [
            {'name': 'Verse 1', 'lines': ['Line A1', 'Line A2']},
          ],
        },
        {
          'id': 'b',
          'title': 'Song B',
          'artist': 'Author B',
          'sections': [
            {'name': 'Chorus', 'lines': ['Line B1']},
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
      ],
      'lyrics': [
        {
          'title': 'Song A',
          'artist': 'Author A',
          'text': '[Verse 1]\nFilled lyric',
        },
      ],
    });
    checksum = sha256.convert(utf8.encode(packageJson)).toString();

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final base = 'http://127.0.0.1:${server.port}';
    packageUrl = '$base/package.json';
    registryUrl = '$base/registry.json';
    server.listen((request) async {
      final response = request.response
        ..headers.contentType = ContentType('application', 'json');
      if (request.uri.path == '/package.json') {
        response.write(packageJson);
      } else if (request.uri.path == '/registry.json') {
        response.write(json.encode({
          'entries': [
            {
              'url': packageUrl,
              'sha256': checksum,
              'manifest': {
                'id': 'test-pack',
                'name': 'Test Pack',
                'version': '1.0.0',
                'capabilities': ['song_provider'],
              },
            },
          ],
        }));
      } else {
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

  test('installs from a link and records the manifest', () async {
    expect(await service.installFromUrl(packageUrl), isNull);
    expect(service.installed.length, 1);
    expect(service.installed.first.id, 'test-pack');
    expect(
      service.installed.first.manifest.capabilities,
      contains(ExtensionCapability.songProvider),
    );
    expect(service.installed.first.sha256, checksum);
    expect(service.lastError, isNull);
  });

  test('reads songs from the installed package', () async {
    final songs = await service.songs();
    expect(songs.length, 2);
    expect(songs.first.title, 'Song A');
    expect(songs.first.sections.first.lines, ['Line A1', 'Line A2']);
    expect(songs.last.sections.first.lines, ['Line B1']);
  });

  test('reads translations and matches lyrics', () async {
    final translations = await service.translations();
    expect(translations.length, 1);
    expect(translations.first.verses.first.text, 'Verse text');

    expect(await service.lyricsFor('Song A', 'Author A'), contains('Filled lyric'));
    expect(await service.lyricsFor('Unknown', 'Nobody'), isNull);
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
    expect(service.registries, contains(registryUrl));
    expect(service.registryEntries(registryUrl).length, 1);
    expect(service.registryEntries(registryUrl).first.sha256, checksum);
  });

  test('disable removes providers, enable restores them', () async {
    service.setEnabled('test-pack', false);
    expect(await service.songs(), isEmpty);
    service.setEnabled('test-pack', true);
    expect((await service.songs()).length, 2);
  });

  test('uninstall removes the package and its state', () async {
    await service.uninstall('test-pack');
    expect(service.installed, isEmpty);
    expect(await service.songs(), isEmpty);
  });
}
