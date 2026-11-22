import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/extension_models.dart';
import '../models/song_models.dart';
import 'app_storage.dart';
import 'logger.dart';

/// Owns user-installed extensions: storage, state, registries and the three
/// provider lookups. Extensions are data-only JSON packages, never code.
///
/// Packages are decoded once and cached by id; every lookup after that walks
/// the in-memory payloads. Install state lives in one small `state.json` file
/// so nothing has to be written back into an extension package.
class ExtensionService extends ChangeNotifier {
  static final ExtensionService instance = ExtensionService._();
  ExtensionService._();

  static const _stateFileName = 'state.json';
  static const _packageFileName = 'extension.json';

  final List<InstalledExtension> _installed = [];
  final List<String> _registries = [];
  final Map<String, List<RegistryEntry>> _registryEntries = {};
  final Map<String, ExtensionPayload> _payloads = {};

  bool _isLoaded = false;
  String? _lastError;

  bool get isLoaded => _isLoaded;
  String? get lastError => _lastError;

  /// Enabled first, in priority order, then disabled ones.
  List<InstalledExtension> get installed {
    final sorted = [..._installed]
      ..sort((a, b) {
        if (a.enabled != b.enabled) return a.enabled ? -1 : 1;
        final byPriority = a.priority.compareTo(b.priority);
        if (byPriority != 0) return byPriority;
        return a.manifest.name.compareTo(b.manifest.name);
      });
    return List.unmodifiable(sorted);
  }

  List<String> get registries => List.unmodifiable(_registries);

  List<RegistryEntry> registryEntries(String url) =>
      List.unmodifiable(_registryEntries[url] ?? const []);

  Future<void> init() async {
    if (_isLoaded) return;
    final dir = await AppStorage.getExtensionsDirectory();
    final stateFile = File('${dir.path}${Platform.pathSeparator}$_stateFileName');
    try {
      if (stateFile.existsSync()) {
        final decoded = jsonDecode(stateFile.readAsStringSync());
        if (decoded is Map) {
          for (final value in decoded['installed'] as List<dynamic>? ?? const []) {
            if (value is! Map) continue;
            try {
              final item = InstalledExtension.fromJson(
                Map<String, dynamic>.from(value),
              );
              final package = File(
                '${dir.path}${Platform.pathSeparator}installed'
                '${Platform.pathSeparator}${item.id}'
                '${Platform.pathSeparator}$_packageFileName',
              );
              if (package.existsSync()) _installed.add(item);
            } catch (e) {
              Logger.warning('Skipping unreadable extension state: $e');
            }
          }
          for (final value in decoded['registries'] as List<dynamic>? ?? const []) {
            final url = value.toString();
            if (url.isNotEmpty && !_registries.contains(url)) {
              _registries.add(url);
            }
          }
        }
      }
    } catch (e) {
      Logger.error('ExtensionService.init failed: $e');
    }
    _isLoaded = true;
    notifyListeners();
  }

  void _setError(String? message) {
    _lastError = message;
    notifyListeners();
  }

  Future<void> _persist() async {
    final dir = await AppStorage.getExtensionsDirectory();
    final target = File('${dir.path}${Platform.pathSeparator}$_stateFileName');
    final tmp = File('${target.path}.tmp');
    final payload = json.encode({
      'installed': _installed.map((e) => e.toJson()).toList(),
      'registries': _registries,
    });
    try {
      await tmp.writeAsString(payload, flush: true);
      if (target.existsSync()) await target.delete();
      await tmp.rename(target.path);
    } catch (e) {
      Logger.error('ExtensionService._persist failed: $e');
      _setError('Could not save extension state: $e');
    }
  }

  /// Installs raw package bytes. Returns null on success, error text otherwise.
  Future<String?> installBytes(
    List<int> bytes, {
    String? expectedSha256,
  }) async {
    try {
      final digest = sha256.convert(bytes).toString();
      if (expectedSha256 != null &&
          expectedSha256.isNotEmpty &&
          digest != expectedSha256.toLowerCase()) {
        return 'Checksum mismatch — package was not installed';
      }

      final payload = ExtensionPayload.decode(bytes);
      final rawManifest = payload.raw['manifest'];
      if (rawManifest is! Map) {
        return 'Package has no manifest';
      }
      final manifest = ExtensionManifest.fromJson(
        Map<String, dynamic>.from(rawManifest),
      );

      final dir = await AppStorage.getExtensionsDirectory();
      final packageDir = Directory(
        '${dir.path}${Platform.pathSeparator}installed'
        '${Platform.pathSeparator}${manifest.id}',
      );
      if (!packageDir.existsSync()) {
        await packageDir.create(recursive: true);
      }
      final packageFile = File(
        '${packageDir.path}${Platform.pathSeparator}$_packageFileName',
      );
      await packageFile.writeAsBytes(bytes, flush: true);

      final existing = _installed.indexWhere((e) => e.id == manifest.id);
      final next = InstalledExtension(
        manifest: manifest,
        sha256: digest,
        installedAt: existing == -1
            ? DateTime.now()
            : _installed[existing].installedAt,
        enabled: existing == -1 ? true : _installed[existing].enabled,
        priority: existing == -1 ? _installed.length : _installed[existing].priority,
      );
      if (existing == -1) {
        _installed.add(next);
      } else {
        _installed[existing] = next;
      }
      _payloads[manifest.id] = payload;
      await _persist();
      _setError(null);
      return null;
    } on FormatException catch (e) {
      return e.message;
    } catch (e) {
      Logger.error('Extension install failed: $e');
      return 'Could not install extension: $e';
    }
  }

  Future<String?> installFromPath(String path) async {
    try {
      return await installBytes(await File(path).readAsBytes());
    } catch (e) {
      return 'Could not read extension file: $e';
    }
  }

  Future<String?> installFromUrl(String url) async {
    try {
      final uri = Uri.parse(url);
      if (!uri.isAbsolute || !(uri.isScheme('http') || uri.isScheme('https'))) {
        return 'Enter an http(s) link';
      }
      final response = await http.get(uri).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        return 'Download failed (${response.statusCode})';
      }
      final matches = _registryEntries.values
          .expand((entries) => entries)
          .where((e) => e.url == url)
          .map((e) => e.sha256)
          .toList();
      final expected = matches.isEmpty ? null : matches.first;
      return await installBytes(response.bodyBytes, expectedSha256: expected);
    } catch (e) {
      return 'Could not download extension: $e';
    }
  }

  Future<String?> addRegistry(String url) async {
    try {
      final uri = Uri.parse(url);
      if (!uri.isAbsolute || !(uri.isScheme('http') || uri.isScheme('https'))) {
        return 'Enter an http(s) link';
      }
      if (!_registries.contains(url)) _registries.add(url);
      final error = await refreshRegistry(url);
      if (error != null) return error;
      await _persist();
      _setError(null);
      return null;
    } catch (e) {
      return 'Invalid registry link: $e';
    }
  }

  Future<String?> refreshRegistry(String url) async {
    try {
      final response =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        return 'Registry download failed (${response.statusCode})';
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map || decoded['entries'] is! List) {
        return 'Registry must contain an "entries" list';
      }
      final entries = <RegistryEntry>[];
      for (final value in decoded['entries'] as List<dynamic>) {
        if (value is! Map) continue;
        try {
          entries.add(
            RegistryEntry.fromJson(Map<String, dynamic>.from(value)),
          );
        } catch (e) {
          Logger.warning('Skipping bad registry entry: $e');
        }
      }
      _registryEntries[url] = entries;
      _setError(null);
      return null;
    } catch (e) {
      return 'Could not read registry: $e';
    }
  }

  Future<void> removeRegistry(String url) async {
    _registries.remove(url);
    _registryEntries.remove(url);
    await _persist();
    notifyListeners();
  }

  void setEnabled(String id, bool enabled) {
    final index = _installed.indexWhere((e) => e.id == id);
    if (index == -1) return;
    _installed[index] = _installed[index].copyWith(enabled: enabled);
    _persist();
    notifyListeners();
  }

  void movePriority(String id, int delta) {
    final sorted = [..._installed]
      ..sort((a, b) => a.priority.compareTo(b.priority));
    final index = sorted.indexWhere((e) => e.id == id);
    final target = index + delta;
    if (index == -1 || target < 0 || target >= sorted.length) return;
    final item = sorted.removeAt(index);
    sorted.insert(target, item);
    for (var i = 0; i < sorted.length; i++) {
      _installed[_installed.indexWhere((e) => e.id == sorted[i].id)] =
          sorted[i].copyWith(priority: i);
    }
    _persist();
    notifyListeners();
  }

  Future<void> uninstall(String id) async {
    _installed.removeWhere((e) => e.id == id);
    _payloads.remove(id);
    final dir = await AppStorage.getExtensionsDirectory();
    final packageDir = Directory(
      '${dir.path}${Platform.pathSeparator}installed'
      '${Platform.pathSeparator}$id',
    );
    try {
      if (packageDir.existsSync()) {
        await packageDir.delete(recursive: true);
      }
    } catch (e) {
      Logger.error('Could not delete extension directory for $id: $e');
    }
    await _persist();
    notifyListeners();
  }

  Future<ExtensionPayload?> _payloadFor(InstalledExtension extension) async {
    final cached = _payloads[extension.id];
    if (cached != null) return cached;
    try {
      final dir = await AppStorage.getExtensionsDirectory();
      final file = File(
        '${dir.path}${Platform.pathSeparator}installed'
        '${Platform.pathSeparator}${extension.id}'
        '${Platform.pathSeparator}$_packageFileName',
      );
      final payload = ExtensionPayload.decode(await file.readAsBytes());
      _payloads[extension.id] = payload;
      return payload;
    } catch (e) {
      Logger.error('Could not read extension ${extension.id}: $e');
      return null;
    }
  }

  List<InstalledExtension> _enabled(ExtensionCapability capability) => installed
      .where((e) => e.enabled && e.manifest.provides(capability))
      .toList();

  /// Songs from every enabled song provider, in priority order.
  Future<List<SongItem>> songs() async {
    final result = <SongItem>[];
    for (final extension in _enabled(ExtensionCapability.songProvider)) {
      final payload = await _payloadFor(extension);
      if (payload == null) continue;
      for (final raw in payload.list('songs')) {
        final id = (raw['id'] as String? ?? '').trim();
        final title = (raw['title'] as String? ?? '').trim();
        if (id.isEmpty || title.isEmpty) continue;
        final sections = <SongSection>[];
        for (final value in raw['sections'] as List<dynamic>? ?? const []) {
          if (value is! Map) continue;
          sections.add(
            SongSection(
              name: (value['name'] as String? ?? '').toString(),
              lines: (value['lines'] as List<dynamic>? ?? const [])
                  .map((line) => line.toString())
                  .toList(),
            ),
          );
        }
        result.add(
          SongItem(
            id: '${extension.id}:$id',
            title: title,
            artist: (raw['artist'] as String? ?? '').toString(),
            key: (raw['key'] as String? ?? 'C').toString(),
            ccli: (raw['ccli'] as String? ?? '').toString(),
            category: (raw['category'] as String? ?? 'Hymn').toString(),
            sections: sections,
          ),
        );
      }
    }
    return List.unmodifiable(result);
  }

  /// Translations from every enabled scripture provider, in priority order.
  Future<List<ExtensionTranslation>> translations() async {
    final result = <ExtensionTranslation>[];
    for (final extension in _enabled(ExtensionCapability.scriptureProvider)) {
      final payload = await _payloadFor(extension);
      if (payload == null) continue;
      for (final raw in payload.list('translations')) {
        final translation = ExtensionTranslation.fromJson(raw);
        if (translation.id.isEmpty || translation.name.isEmpty) continue;
        result.add(translation);
      }
    }
    return List.unmodifiable(result);
  }

  /// First matching lyric text from enabled lyrics providers.
  Future<String?> lyricsFor(String title, String artist) async {
    final wantedTitle = _normalize(title);
    final wantedArtist = _normalize(artist);
    for (final extension in _enabled(ExtensionCapability.lyricsProvider)) {
      final payload = await _payloadFor(extension);
      if (payload == null) continue;
      for (final raw in payload.list('lyrics')) {
        final rawTitle = _normalize(raw['title']?.toString() ?? '');
        final rawArtist = _normalize(raw['artist']?.toString() ?? '');
        final artistMatches = rawArtist.isEmpty ||
            wantedArtist.isEmpty ||
            rawArtist == wantedArtist;
        if (rawTitle == wantedTitle && artistMatches) {
          return raw['text']?.toString();
        }
      }
    }
    return null;
  }

  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();
}
