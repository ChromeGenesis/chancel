import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/models/extension_models.dart';

Map<String, dynamic> manifestFor(String id, List<String> capabilities) => {
  'id': id,
  'name': 'Test Extension',
  'version': '1.0.0',
  'capabilities': capabilities,
};

void main() {
  group('ExtensionManifest', () {
    test('parses capabilities and network permissions', () {
      final manifest = ExtensionManifest.fromJson({
        ...manifestFor('my-ext', ['song_provider', 'lyrics_provider']),
        'permissions': {
          'network': ['example.com'],
        },
      });
      expect(manifest.id, 'my-ext');
      expect(manifest.capabilities, [
        ExtensionCapability.songProvider,
        ExtensionCapability.lyricsProvider,
      ]);
      expect(manifest.networkHosts, ['example.com']);
      expect(manifest.provides(ExtensionCapability.songProvider), isTrue);
      expect(manifest.provides(ExtensionCapability.scriptureProvider), isFalse);
    });

    test('rejects invalid ids and unknown capabilities', () {
      expect(
        () => ExtensionManifest.fromJson(
          manifestFor('Bad ID', ['song_provider']),
        ),
        throwsFormatException,
      );
      expect(
        () => ExtensionManifest.fromJson(manifestFor('ok', ['unknown'])),
        throwsFormatException,
      );
    });
  });

  group('ExtensionPayload', () {
    test('decodes package bytes and exposes typed lists', () {
      final bytes = utf8.encode(
        json.encode({
          'manifest': manifestFor('p', ['song_provider']),
          'songs': [
            {'id': 's1', 'title': 'Song'},
            'not a map',
          ],
        }),
      );
      final payload = ExtensionPayload.decode(bytes);
      expect(payload.list('songs').length, 1);
      expect(payload.list('missing'), isEmpty);
    });
  });

  group('ExtensionSource', () {
    test('reads the pointer to remote content', () {
      final payload = ExtensionPayload.decode(
        utf8.encode(
          json.encode({
            'source': {
              'kind': 'url',
              'url': 'https://example.com/data.json',
              'version': '2',
              'checksum': 'ABC123',
            },
          }),
        ),
      );
      expect(payload.source.kind, ExtensionSourceKind.url);
      expect(payload.source.location, 'https://example.com/data.json');
      expect(payload.source.version, '2');
      expect(payload.source.checksum, 'abc123');
    });
  });

  group('RegistryEntry', () {
    test('reads entry-level manifest and normalizes checksum', () {
      final entry = RegistryEntry.fromJson({
        'url': 'https://example.com/ext.json',
        'sha256': 'ABC123',
        ...manifestFor('registry-ext', ['song_provider']),
      });
      expect(entry.manifest.id, 'registry-ext');
      expect(entry.sha256, 'abc123');
    });
  });

  group('ExtensionTranslation', () {
    test('keeps only complete verses', () {
      final translation = ExtensionTranslation.fromJson({
        'id': 'TEST',
        'name': 'Test Version',
        'verses': [
          {'book': 1, 'chapter': 1, 'verse': 1, 'text': 'ok'},
          {'book': 'bad', 'chapter': 1, 'verse': 1, 'text': 'skip'},
        ],
      });
      expect(translation.verses.length, 1);
      expect(translation.verses.first.text, 'ok');
    });
  });
}
