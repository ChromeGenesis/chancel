import 'package:chancel/models/extension_models.dart';
import 'package:chancel/services/extension_source_groups.dart';
import 'package:flutter_test/flutter_test.dart';

InstalledExtension _installed(
  String id, {
  ExtensionSourceKind kind = ExtensionSourceKind.url,
  String location = 'https://chancel-extensions.web.app/extensions/lyrics.json',
  int priority = 0,
  List<ExtensionCapability> capabilities = const [
    ExtensionCapability.songProvider,
    ExtensionCapability.lyricsProvider,
  ],
}) => InstalledExtension(
  manifest: ExtensionManifest(
    id: id,
    name: 'Package $id',
    version: '1.0.0',
    capabilities: capabilities,
  ),
  source: ExtensionSource(kind: kind, location: location),
  sha256: '',
  installedAt: DateTime(2026),
  priority: priority,
);

RegistryEntry _entry(
  String id, {
  String? url,
  List<ExtensionCapability> capabilities = const [
    ExtensionCapability.songProvider,
    ExtensionCapability.lyricsProvider,
  ],
}) => RegistryEntry(
  manifest: ExtensionManifest(
    id: id,
    name: 'Package $id',
    version: '1.0.0',
    capabilities: capabilities,
  ),
  url: url ?? 'https://chancel-extensions.web.app/extensions/$id.json',
  sha256: '',
);

void main() {
  group('groupExtensionsBySource', () {
    test('puts an installed package under the registry that lists its id', () {
      final groups = groupExtensionsBySource(
        installed: [
          _installed(
            'chancel-lyrics',
            location: 'https://elsewhere.example/packages/lyrics.json',
          ),
        ],
        registries: ['https://chancel-extensions.web.app/registry.json'],
        entriesByRegistry: {
          'https://chancel-extensions.web.app/registry.json': [
            _entry('chancel-lyrics'),
          ],
        },
      );

      expect(groups, hasLength(1));
      expect(groups.single.kind, ExtensionSourceGroupKind.registry);
      expect(groups.single.title, 'chancel-extensions.web.app');
      expect(groups.single.installed.single.id, 'chancel-lyrics');
      expect(groups.single.available, isEmpty);
    });

    test('groups by host when the catalog has not loaded yet', () {
      final groups = groupExtensionsBySource(
        installed: [_installed('chancel-lyrics')],
        registries: ['https://chancel-extensions.web.app/registry.json'],
        entriesByRegistry: {
          'https://chancel-extensions.web.app/registry.json': [],
        },
      );

      expect(groups, hasLength(1));
      expect(groups.single.kind, ExtensionSourceGroupKind.registry);
      expect(groups.single.installed.single.id, 'chancel-lyrics');
      expect(groups.single.catalogCount, 0);
    });

    test('keeps a direct link under its own host', () {
      final groups = groupExtensionsBySource(
        installed: [
          _installed(
            'sermon-songs',
            location: 'https://songs.example.org/packages/sermon.json',
          ),
        ],
        registries: const [],
        entriesByRegistry: const {},
      );

      expect(groups.single.kind, ExtensionSourceGroupKind.direct);
      expect(groups.single.title, 'songs.example.org');
      expect(groups.single.url, 'https://songs.example.org');
    });

    test('puts file and bundled packages under this device', () {
      final groups = groupExtensionsBySource(
        installed: [
          _installed(
            'local-songs',
            kind: ExtensionSourceKind.file,
            location: '/home/operator/local-songs.json',
          ),
          _installed(
            'bundled-songs',
            kind: ExtensionSourceKind.asset,
            location: 'assets/extensions/songs.json',
          ),
        ],
        registries: const [],
        entriesByRegistry: const {},
      );

      expect(groups.single.kind, ExtensionSourceGroupKind.device);
      expect(groups.single.title, 'This device');
      expect(groups.single.installed, hasLength(2));
    });

    test('lists only registry entries that are not installed', () {
      final groups = groupExtensionsBySource(
        installed: [_installed('chancel-lyrics')],
        registries: ['https://chancel-extensions.web.app/registry.json'],
        entriesByRegistry: {
          'https://chancel-extensions.web.app/registry.json': [
            _entry('chancel-lyrics'),
            _entry('niv'),
            _entry('niv'),
          ],
        },
      );

      expect(groups.single.available.map((entry) => entry.manifest.id), [
        'niv',
      ]);
      expect(
        groups.single.capabilities,
        contains(ExtensionCapability.songProvider),
      );
    });

    test('keeps the service installed order across sources', () {
      final groups = groupExtensionsBySource(
        installed: [
          _installed('first', location: 'https://other.example/package.json'),
          _installed('middle'),
          _installed('later'),
        ],
        registries: ['https://chancel-extensions.web.app/registry.json'],
        entriesByRegistry: {
          'https://chancel-extensions.web.app/registry.json': [
            _entry('later'),
            _entry('middle'),
          ],
        },
      );

      expect(groups.expand((group) => group.installed).map((e) => e.id), [
        'first',
        'middle',
        'later',
      ]);
      expect(groups.first.kind, ExtensionSourceGroupKind.direct);
    });

    test('does not let one repository claim another on the same host', () {
      final groups = groupExtensionsBySource(
        installed: [
          _installed(
            'repo-b',
            location:
                'https://raw.githubusercontent.com/owner/repo-b/main/pkg.json',
          ),
        ],
        registries: [
          'https://raw.githubusercontent.com/owner/repo-a/main/registry.json',
        ],
        entriesByRegistry: {
          'https://raw.githubusercontent.com/owner/repo-a/main/registry.json':
              [],
        },
      );

      expect(groups, hasLength(2));
      expect(groups.first.kind, ExtensionSourceGroupKind.direct);
      expect(groups.first.title, 'owner/repo-b');
      expect(groups.last.kind, ExtensionSourceGroupKind.registry);
    });
  });
}
