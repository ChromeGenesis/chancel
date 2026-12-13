import 'dart:convert';

/// What an extension supplies. Data-only — extensions never execute code.
enum ExtensionCapability {
  songProvider('song_provider'),
  scriptureProvider('scripture_provider'),
  lyricsProvider('lyrics_provider');

  const ExtensionCapability(this.value);
  final String value;

  static ExtensionCapability? fromValue(Object? value) {
    for (final capability in values) {
      if (capability.value == value) return capability;
    }
    return null;
  }
}

/// Identity and declared capabilities of an extension.
///
/// Parsed once at install time and cached; every other path reads the cached
/// object instead of re-decoding the package.
class ExtensionManifest {
  final String id;
  final String name;
  final String version;
  final String author;
  final String description;
  final List<ExtensionCapability> capabilities;
  final List<String> networkHosts;
  final String minAppVersion;

  const ExtensionManifest({
    required this.id,
    required this.name,
    required this.version,
    this.author = '',
    this.description = '',
    required this.capabilities,
    this.networkHosts = const [],
    this.minAppVersion = '1.0.0',
  });

  factory ExtensionManifest.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String? ?? '').trim();
    final name = (json['name'] as String? ?? '').trim();
    if (id.isEmpty || name.isEmpty) {
      throw const FormatException('Extension needs an id and a name');
    }
    if (!RegExp(r'^[a-z0-9][a-z0-9_-]*$').hasMatch(id)) {
      throw const FormatException(
        'Extension id must be lowercase letters, digits, - or _',
      );
    }
    final rawCapabilities = json['capabilities'] as List<dynamic>? ?? const [];
    final capabilities = <ExtensionCapability>[];
    for (final value in rawCapabilities) {
      final capability = ExtensionCapability.fromValue(value);
      if (capability != null && !capabilities.contains(capability)) {
        capabilities.add(capability);
      }
    }
    if (capabilities.isEmpty) {
      throw const FormatException('Extension declares no known capabilities');
    }
    final permissions = json['permissions'] is Map
        ? Map<String, dynamic>.from(json['permissions'] as Map)
        : const <String, dynamic>{};
    return ExtensionManifest(
      id: id,
      name: name,
      version: (json['version'] as String? ?? '1.0.0').trim(),
      author: (json['author'] as String? ?? '').trim(),
      description: (json['description'] as String? ?? '').trim(),
      capabilities: capabilities,
      networkHosts: (permissions['network'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      minAppVersion: (json['minAppVersion'] as String? ?? '1.0.0').trim(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'version': version,
    'author': author,
    'description': description,
    'capabilities': capabilities.map((c) => c.value).toList(),
    'permissions': {'network': networkHosts},
    'minAppVersion': minAppVersion,
  };

  bool provides(ExtensionCapability capability) =>
      capabilities.contains(capability);
}

/// One entry in a registry: where to get a package and its expected checksum.
class RegistryEntry {
  final ExtensionManifest manifest;
  final String url;
  final String sha256;

  const RegistryEntry({
    required this.manifest,
    required this.url,
    required this.sha256,
  });

  factory RegistryEntry.fromJson(Map<String, dynamic> json) {
    final url = (json['url'] as String? ?? '').trim();
    if (url.isEmpty) throw const FormatException('Registry entry needs a url');
    return RegistryEntry(
      manifest: ExtensionManifest.fromJson(
        json['manifest'] is Map
            ? Map<String, dynamic>.from(json['manifest'] as Map)
            : json,
      ),
      url: url,
      sha256: (json['sha256'] as String? ?? '').trim().toLowerCase(),
    );
  }
}

/// A locally installed extension plus its mutable state.
class InstalledExtension {
  final ExtensionManifest manifest;
  final ExtensionSource source;
  final String sha256;
  final DateTime installedAt;
  final bool enabled;
  final int priority;

  const InstalledExtension({
    required this.manifest,
    required this.source,
    required this.sha256,
    required this.installedAt,
    this.enabled = true,
    this.priority = 0,
  });

  String get id => manifest.id;

  InstalledExtension copyWith({bool? enabled, int? priority}) =>
      InstalledExtension(
        manifest: manifest,
        source: source,
        sha256: sha256,
        installedAt: installedAt,
        enabled: enabled ?? this.enabled,
        priority: priority ?? this.priority,
      );

  Map<String, dynamic> toJson() => {
    'manifest': manifest.toJson(),
    'source': source.toJson(),
    'sha256': sha256,
    'installedAt': installedAt.toIso8601String(),
    'enabled': enabled,
    'priority': priority,
  };

  factory InstalledExtension.fromJson(Map<String, dynamic> json) {
    final installedAt =
        DateTime.tryParse(json['installedAt'] as String? ?? '') ??
        DateTime.now();
    return InstalledExtension(
      manifest: ExtensionManifest.fromJson(
        Map<String, dynamic>.from(json['manifest'] as Map),
      ),
      source: ExtensionSource.fromJson(
        Map<String, dynamic>.from(json['source'] as Map),
      ),
      sha256: json['sha256'] as String? ?? '',
      installedAt: installedAt,
      enabled: json['enabled'] as bool? ?? true,
      priority: json['priority'] as int? ?? 0,
    );
  }
}

/// A newer package for an installed extension, found in a registry.
///
/// Detection is checksum-based: a registry entry whose package hash differs
/// from the installed one means the publisher shipped new bytes. The version
/// is only used for display, because content-only releases often keep the
/// same manifest version.
class ExtensionUpdate {
  final InstalledExtension installed;
  final RegistryEntry entry;

  const ExtensionUpdate({required this.installed, required this.entry});

  String get id => installed.id;

  String get version => entry.manifest.version;

  bool get isNewerVersion =>
      entry.manifest.version != installed.manifest.version;
}

/// Where an extension's content actually lives.
///
/// The package itself is tiny — it only carries this descriptor. Content is
/// fetched once into a local cache database, so the app never holds thousands
/// of full songs in memory.
enum ExtensionSourceKind { url, asset, file }

class ExtensionSource {
  final ExtensionSourceKind kind;
  final String location;
  final String version;
  final String checksum;

  const ExtensionSource({
    required this.kind,
    required this.location,
    this.version = '1',
    this.checksum = '',
  });

  factory ExtensionSource.fromJson(Map<String, dynamic> json) {
    final kind = switch (json['kind']?.toString()) {
      'asset' => ExtensionSourceKind.asset,
      'file' => ExtensionSourceKind.file,
      _ => ExtensionSourceKind.url,
    };
    final url = json['url']?.toString().trim() ?? '';
    final asset = json['asset']?.toString().trim() ?? '';
    final path = json['path']?.toString().trim() ?? '';
    final location = switch (kind) {
      ExtensionSourceKind.asset => asset,
      ExtensionSourceKind.file => path.isEmpty ? url : path,
      ExtensionSourceKind.url => url,
    };
    if (location.isEmpty) {
      throw FormatException(
        'Extension source kind ${kind.name} needs a '
        '${kind == ExtensionSourceKind.asset ? 'asset' : 'url'} field',
      );
    }
    return ExtensionSource(
      kind: kind,
      location: location,
      version: (json['version'] ?? '1').toString(),
      checksum: (json['checksum'] ?? '').toString().trim().toLowerCase(),
    );
  }

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    // Keep `url` for older readers; `path` is authoritative for file sources
    // and lets a locally authored package be reinstalled.
    'url': location,
    if (kind == ExtensionSourceKind.file) 'path': location,
    'version': version,
    'checksum': checksum,
  };
}

/// Parsed payload of an extension package.
class ExtensionPayload {
  final Map<String, dynamic> raw;

  const ExtensionPayload(this.raw);

  ExtensionSource get source {
    final value = raw['source'];
    if (value is! Map) {
      throw const FormatException('Extension package has no source descriptor');
    }
    return ExtensionSource.fromJson(Map<String, dynamic>.from(value));
  }

  factory ExtensionPayload.decode(List<int> bytes) {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map) {
      throw const FormatException('Extension package must be a JSON object');
    }
    return ExtensionPayload(Map<String, dynamic>.from(decoded));
  }

  List<Map<String, dynamic>> list(String key) =>
      (raw[key] as List<dynamic>? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
}

/// A translation supplied by a scripture provider.
class ExtensionTranslation {
  final String id;
  final String name;
  final String language;
  final List<({int book, int chapter, int verse, String text})> verses;

  const ExtensionTranslation({
    required this.id,
    required this.name,
    required this.language,
    required this.verses,
  });

  factory ExtensionTranslation.fromJson(Map<String, dynamic> json) {
    final verses = <({int book, int chapter, int verse, String text})>[];
    for (final value in json['verses'] as List<dynamic>? ?? const []) {
      if (value is! Map) continue;
      final book = int.tryParse(value['book']?.toString() ?? '');
      final chapter = int.tryParse(value['chapter']?.toString() ?? '');
      final verse = int.tryParse(value['verse']?.toString() ?? '');
      if (book == null || chapter == null || verse == null) continue;
      verses.add((
        book: book,
        chapter: chapter,
        verse: verse,
        text: value['text']?.toString() ?? '',
      ));
    }
    return ExtensionTranslation(
      id: (json['id'] as String? ?? '').toString(),
      name: (json['name'] as String? ?? '').toString(),
      language: (json['language'] as String? ?? 'en').toString(),
      verses: verses,
    );
  }
}

/// Where an extension's content download stands.
///
/// Installing a package only stores a pointer; the content download is what
/// makes its songs/lyrics/translations usable. Without a visible state, an
/// operator sees "installed" but an empty library and no explanation.
enum ExtensionSyncState { pending, downloading, indexing, ready, failed }

/// New songs an extension supplies as lyric-only entries — text with no song
/// row of its own, which the operator has not added to the library yet.
///
/// Publishers can add a whole song as a lyrics entry; the app offers those
/// instead of silently changing the library, so a bulk lyrics pack cannot
/// flood the operator's song list unasked.
class ExtensionLibraryOffer {
  final String extensionId;
  final String extensionName;
  final int count;

  /// The operator already said "Not now" for this content revision. Songs
  /// keeps the banner quiet; the extension card still shows the offer so it
  /// remains reachable.
  final bool prompted;

  const ExtensionLibraryOffer({
    required this.extensionId,
    required this.extensionName,
    required this.count,
    this.prompted = false,
  });

  @override
  bool operator ==(Object other) =>
      other is ExtensionLibraryOffer &&
      other.extensionId == extensionId &&
      other.count == count &&
      other.prompted == prompted;

  @override
  int get hashCode => Object.hash(extensionId, count, prompted);
}

class ExtensionSyncStatus {
  final ExtensionSyncState state;
  final int received;
  final int? total;
  final String? error;

  /// Human summary of what is now usable, e.g. "2 songs · 1 translation".
  final String? detail;

  const ExtensionSyncStatus({
    this.state = ExtensionSyncState.pending,
    this.received = 0,
    this.total,
    this.error,
    this.detail,
  });

  bool get isBusy =>
      state == ExtensionSyncState.pending ||
      state == ExtensionSyncState.downloading ||
      state == ExtensionSyncState.indexing;
}
