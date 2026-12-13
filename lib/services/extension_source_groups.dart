import '../models/extension_models.dart';

/// Where an installed package or a catalog entry comes from.
enum ExtensionSourceGroupKind { registry, direct, device }

/// One source in the Extensions pane: a configured registry, a direct link,
/// or this device. Installed packages and still-installable catalog entries
/// hang off the same parent so the hierarchy matches where the bytes live.
class ExtensionSourceGroup {
  final String key;
  final ExtensionSourceGroupKind kind;
  final String title;
  final String? url;
  final List<InstalledExtension> installed;
  final List<RegistryEntry> available;
  final int catalogCount;

  const ExtensionSourceGroup({
    required this.key,
    required this.kind,
    required this.title,
    required this.installed,
    required this.available,
    required this.catalogCount,
    required this.minOrder,
    this.url,
  });

  /// Earliest position of one of this source's packages in the caller's
  /// installed order, used to keep the flattened order identical to the
  /// service's enabled-first, priority-sorted list.
  final int minOrder;

  bool get hasInstalled => installed.isNotEmpty;

  /// Every capability supplied by the installed or available packages,
  /// in the enum's display order.
  List<ExtensionCapability> get capabilities {
    final seen = <ExtensionCapability>{};
    for (final extension in installed) {
      seen.addAll(extension.manifest.capabilities);
    }
    for (final entry in available) {
      seen.addAll(entry.manifest.capabilities);
    }
    return [
      for (final capability in ExtensionCapability.values)
        if (seen.contains(capability)) capability,
    ];
  }
}

/// Groups installed packages and registry catalogs by the source they came
/// from.
///
/// A package is matched to a registry by its id first (the catalog knows its
/// own packages), then by URL origin. That second rule matters right after a
/// registry is added and its catalog has not downloaded yet: the installed
/// package still belongs under its host instead of floating in a separate
/// column. Packages with no registry land under their direct link host, and
/// bundled or file packages land under "This device".
List<ExtensionSourceGroup> groupExtensionsBySource({
  required List<InstalledExtension> installed,
  required List<String> registries,
  required Map<String, List<RegistryEntry>> entriesByRegistry,
}) {
  final builders = <String, _SourceBuilder>{};

  _SourceBuilder registryBuilder(String url) => builders.putIfAbsent(
    'registry:$url',
    () => _SourceBuilder(
      key: 'registry:$url',
      kind: ExtensionSourceGroupKind.registry,
      title: sourceDisplayTitle(url),
      url: url,
    ),
  );

  for (final url in registries) {
    registryBuilder(url);
  }

  final installedIds = installed.map((extension) => extension.id).toSet();

  for (final extension in installed) {
    String? registryUrl;
    if (extension.source.kind == ExtensionSourceKind.url) {
      registryUrl =
          _registryListing(registries, entriesByRegistry, extension.id) ??
          _registryMatchingSource(registries, extension.source.location);
    }

    if (registryUrl != null) {
      registryBuilder(registryUrl).installed.add(extension);
      continue;
    }

    if (extension.source.kind == ExtensionSourceKind.url) {
      final identity = packageSourceIdentity(extension.source.location);
      builders
          .putIfAbsent(
            identity.key,
            () => _SourceBuilder(
              key: identity.key,
              kind: ExtensionSourceGroupKind.direct,
              title: identity.title,
              url: identity.url,
            ),
          )
          .installed
          .add(extension);
    } else {
      builders
          .putIfAbsent(
            'device',
            () => _SourceBuilder(
              key: 'device',
              kind: ExtensionSourceGroupKind.device,
              title: 'This device',
            ),
          )
          .installed
          .add(extension);
    }
  }

  for (final url in registries) {
    final entries = entriesByRegistry[url] ?? const <RegistryEntry>[];
    final builder = registryBuilder(url);
    builder.catalogCount = entries.length;
    final seen = <String>{};
    builder.available = [
      for (final entry in entries)
        if (!installedIds.contains(entry.manifest.id) &&
            seen.add(entry.manifest.id))
          entry,
    ];
  }

  final installedOrder = {
    for (var i = 0; i < installed.length; i++) installed[i].id: i,
  };
  final groups = [
    for (final builder in builders.values)
      builder.build(
        installedOrder: installedOrder,
        fallbackOrder: builders.length,
      ),
  ];
  final order = {for (var i = 0; i < groups.length; i++) groups[i].key: i};
  final withInstalled = groups.where((group) => group.hasInstalled).toList()
    ..sort((a, b) {
      final position = a.minOrder.compareTo(b.minOrder);
      return position != 0 ? position : order[a.key]!.compareTo(order[b.key]!);
    });
  final withoutInstalled = groups
      .where((group) => !group.hasInstalled)
      .toList();
  return [...withInstalled, ...withoutInstalled];
}

/// Human title for a registry or package URL. GitHub registries are stored on
/// the raw host, so show the repository instead of `raw.githubusercontent.com`.
String sourceDisplayTitle(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return url;
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if ((uri.host == 'raw.githubusercontent.com' || uri.host == 'github.com') &&
      segments.length >= 2) {
    return '${segments[0]}/${segments[1]}';
  }
  return uri.host;
}

/// Stable identity and label for a package installed from a direct URL.
({String key, String title, String url}) packageSourceIdentity(
  String location,
) {
  final uri = Uri.tryParse(location);
  if (uri == null || uri.host.isEmpty) {
    return (key: 'direct:$location', title: location, url: location);
  }
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if ((uri.host == 'raw.githubusercontent.com' || uri.host == 'github.com') &&
      segments.length >= 2) {
    final repo = '${segments[0]}/${segments[1]}';
    return (
      key: 'direct:github:$repo',
      title: repo,
      url: 'https://github.com/$repo',
    );
  }
  return (key: 'direct:host:${uri.host}', title: uri.host, url: uri.origin);
}

/// Whether [location] plausibly belongs to the registry at [registryUrl].
///
/// Host equality is enough for a dedicated host. Hosts shared by many
/// repositories (GitHub) compare the owner/repository path instead, and a
/// registry under a path prefix only claims URLs inside that prefix.
bool isSameExtensionSource(String location, String registryUrl) {
  final source = Uri.tryParse(location);
  final registry = Uri.tryParse(registryUrl);
  if (source == null || registry == null) return false;
  if (source.host.toLowerCase() != registry.host.toLowerCase()) return false;

  final sourceSegments = source.pathSegments
      .where((s) => s.isNotEmpty)
      .toList();
  final registrySegments = registry.pathSegments
      .where((s) => s.isNotEmpty)
      .toList();
  if (registry.host == 'raw.githubusercontent.com' ||
      registry.host == 'github.com') {
    return sourceSegments.length >= 2 &&
        registrySegments.length >= 2 &&
        sourceSegments[0] == registrySegments[0] &&
        sourceSegments[1] == registrySegments[1];
  }

  var prefix = registry.path;
  if (prefix.endsWith('/registry.json')) {
    prefix = prefix.substring(0, prefix.length - '/registry.json'.length);
  }
  return prefix.isEmpty || source.path.startsWith(prefix);
}

String? _registryListing(
  List<String> registries,
  Map<String, List<RegistryEntry>> entriesByRegistry,
  String extensionId,
) {
  for (final url in registries) {
    final entries = entriesByRegistry[url] ?? const <RegistryEntry>[];
    if (entries.any((entry) => entry.manifest.id == extensionId)) return url;
  }
  return null;
}

String? _registryMatchingSource(
  List<String> registries,
  String sourceLocation,
) {
  for (final url in registries) {
    if (isSameExtensionSource(sourceLocation, url)) return url;
  }
  return null;
}

class _SourceBuilder {
  _SourceBuilder({
    required this.key,
    required this.kind,
    required this.title,
    this.url,
  });

  final String key;
  final ExtensionSourceGroupKind kind;
  final String title;
  final String? url;
  final List<InstalledExtension> installed = [];
  List<RegistryEntry> available = const [];
  int catalogCount = 0;

  ExtensionSourceGroup build({
    required Map<String, int> installedOrder,
    required int fallbackOrder,
  }) => ExtensionSourceGroup(
    key: key,
    kind: kind,
    title: title,
    url: url,
    installed: List.unmodifiable(installed),
    available: List.unmodifiable(available),
    catalogCount: catalogCount,
    minOrder: installed.isEmpty
        ? fallbackOrder
        : installed
              .map((extension) => installedOrder[extension.id] ?? fallbackOrder)
              .reduce((a, b) => a < b ? a : b),
  );
}
