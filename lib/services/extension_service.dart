import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'bible_engine.dart';
import 'app_storage.dart';
import 'extension_cache.dart';
import 'extension_urls.dart';
import 'logger.dart';

/// Owns user-installed extensions: storage, state, registries and the three
/// provider lookups. Extensions are data-only JSON packages, never code.
///
/// A package only points at its content. Content is cached on disk by
/// [ExtensionCache] and fetched in the background, so lookups never download
/// on a keystroke and never hold a whole library in memory. Install state
/// lives in one small `state.json` file.
class ExtensionService extends ChangeNotifier {
  static final ExtensionService instance = ExtensionService._();
  ExtensionService._();

  static const _stateFileName = 'state.json';
  static const _libraryFileName = 'library.json';
  static const _packageFileName = 'extension.json';

  final List<InstalledExtension> _installed = [];
  final List<String> _registries = [];
  final Map<String, List<RegistryEntry>> _registryEntries = {};
  final Map<String, InstalledExtension> _translationOwners = {};
  final Map<String, String> _translationLabels = {};
  final Map<String, String> _translationAliases = {};

  /// Newer packages found in the configured registries, keyed by extension id.
  final Map<String, ExtensionUpdate> _updates = {};

  bool _isLoaded = false;
  bool _autoUpdate = true;
  bool _applyingUpdates = false;
  bool _cacheListenerAttached = false;
  Timer? _contentNotify;
  String? _lastError;

  /// The CLI tool can drop `resync.<id>` in the extensions directory after
  /// an agent edits content. Polling that marker lets a headless tool trigger
  /// a live reload without driving the UI.
  Timer? _resyncWatcher;
  bool _checkingMarkers = false;

  /// Registries are re-read at most every [registryRefreshInterval] while the
  /// app stays open, so a long-running console still notices new releases.
  static const Duration registryRefreshInterval = Duration(hours: 6);
  Timer? _registryWatcher;
  DateTime? _lastRegistryRefresh;
  bool _refreshingRegistries = false;

  bool get isLoaded => _isLoaded;
  String? get lastError => _lastError;

  /// Live content-download state. Settings listens to this directly: do NOT
  /// forward progress ticks through [notifyListeners], which would rebuild
  /// the entire song index on every downloaded chunk.
  ValueListenable<Map<String, ExtensionSyncStatus>> get syncStatuses =>
      ExtensionCache.instance.statuses;

  ExtensionSyncStatus syncStatus(String id) =>
      ExtensionCache.instance.statusOf(id);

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

  /// Packages whose registry checksum no longer matches the installed one.
  Map<String, ExtensionUpdate> get updates => Map.unmodifiable(_updates);

  int get updateCount => _updates.length;

  /// Downloads new package versions at launch and whenever a registry refresh
  /// finds one. Turning this off keeps the update available for the operator
  /// to apply from Settings.
  bool get autoUpdateExtensions => _autoUpdate;

  bool get isApplyingUpdates => _applyingUpdates;

  Future<void>? _initFuture;

  Future<void> init() {
    final pending = _initFuture;
    if (pending != null) return pending;
    if (_isLoaded) return Future.value();
    final future = _doInit();
    _initFuture = future;
    return future.whenComplete(() => _initFuture = null);
  }

  /// Re-reads state.json after an external tool changed it. The CLI writes
  /// the new source/checksum there when an agent adds extension content.
  Future<void> reloadState() async {
    final dir = await AppStorage.getExtensionsDirectory();
    final stateFile = File(
      '${dir.path}${Platform.pathSeparator}$_stateFileName',
    );
    final loaded = <InstalledExtension>[];
    final loadedRegistries = <String>[];
    try {
      if (stateFile.existsSync()) {
        final decoded = jsonDecode(stateFile.readAsStringSync());
        if (decoded is Map) {
          for (final value
              in decoded['installed'] as List<dynamic>? ?? const []) {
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
              if (package.existsSync()) loaded.add(item);
            } catch (e) {
              Logger.warning('Skipping unreadable extension state: $e');
            }
          }
          for (final value
              in decoded['registries'] as List<dynamic>? ?? const []) {
            final url = value.toString();
            if (url.isNotEmpty && !loadedRegistries.contains(url)) {
              loadedRegistries.add(url);
            }
          }
          _autoUpdate = decoded['autoUpdate'] as bool? ?? true;
        }
      }
    } catch (e) {
      Logger.error('ExtensionService.reloadState failed: $e');
    }
    _installed
      ..clear()
      ..addAll(loaded);
    _registries
      ..clear()
      ..addAll(loadedRegistries);
    _updates.removeWhere(
      (id, _) => !_installed.any((extension) => extension.id == id),
    );
    _isLoaded = true;
    notifyListeners();
  }

  Future<void> _doInit() async {
    await reloadState();
    await _loadLibraryDecisions();

    if (!_cacheListenerAttached) {
      _cacheListenerAttached = true;
      ExtensionCache.instance.contentRevision.addListener(_onContentReady);
    }

    // Warm caches and registry metadata off the startup path. Search itself
    // never waits on a download.
    unawaited(() async {
      await ExtensionCache.instance.prefetch(_installed);
      await refreshTranslationIndex();
    }());
    unawaited(refreshRegistries());
    _registryWatcher?.cancel();
    _registryWatcher = Timer.periodic(
      registryRefreshInterval,
      (_) => unawaited(refreshRegistries()),
    );
    _startResyncWatcher();
  }

  /// Re-reads every registry, then lets [checkForUpdates] decide what changed.
  /// Serial rather than parallel: registries are tiny, and one shared check at
  /// the end avoids several auto-update passes racing each other.
  Future<void> refreshRegistries() async {
    if (_refreshingRegistries || _registries.isEmpty) return;
    _refreshingRegistries = true;
    _lastRegistryRefresh = DateTime.now();
    try {
      for (final url in List<String>.from(_registries)) {
        await refreshRegistry(url);
      }
    } finally {
      _refreshingRegistries = false;
    }
  }

  /// Called when Settings opens: a cheap freshness check without a download
  /// on every visit.
  Future<void> refreshRegistriesIfStale({
    Duration maxAge = const Duration(minutes: 30),
  }) async {
    final last = _lastRegistryRefresh;
    if (last != null && DateTime.now().difference(last) < maxAge) return;
    await refreshRegistries();
  }

  /// A cache finished syncing or updating. SongEngine listens to this
  /// service, so one debounced notification reloads the library without a
  /// restart even when several packages finish together.
  void _onContentReady() {
    _contentNotify?.cancel();
    _contentNotify = Timer(const Duration(milliseconds: 250), () {
      notifyListeners();
    });
  }

  void _startResyncWatcher() {
    _resyncWatcher?.cancel();
    _resyncWatcher = Timer.periodic(
      const Duration(seconds: 4),
      (_) => unawaited(_checkResyncMarkers()),
    );
  }

  Future<void> _checkResyncMarkers() async {
    if (_checkingMarkers || !_isLoaded) return;
    // No extension content yet: there is nothing to resync, and the console
    // should not wake every four seconds for the whole service just to find
    // that out.
    if (_installed.isEmpty && _registries.isEmpty) return;
    _checkingMarkers = true;
    try {
      final dir = await AppStorage.getExtensionsDirectory();
      // Async listing: listSync blocked the UI isolate on slow volumes.
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (!name.startsWith('resync.')) continue;
        final id = name.substring('resync.'.length);
        try {
          await entity.delete();
        } catch (_) {}
        if (id.isNotEmpty) {
          await reloadState();
          await retrySync(id);
        }
      }
    } catch (e) {
      Logger.warning('Extension resync marker check failed: $e');
    } finally {
      _checkingMarkers = false;
    }
  }

  void _setError(String? message) {
    _lastError = message;
    notifyListeners();
  }

  Future<void>? _persistChain;

  Future<void> _persist() {
    final previous = _persistChain ?? Future.value();
    final next = previous.then((_) => _writeState());
    _persistChain = next;
    return next.whenComplete(() {
      if (identical(_persistChain, next)) _persistChain = null;
    });
  }

  Future<void> _writeState() async {
    final dir = await AppStorage.getExtensionsDirectory();
    final target = File('${dir.path}${Platform.pathSeparator}$_stateFileName');
    final tmp = File('${target.path}.tmp');
    final payload = json.encode({
      'installed': _installed.map((e) => e.toJson()).toList(),
      'registries': _registries,
      'autoUpdate': _autoUpdate,
    });
    try {
      await tmp.writeAsString(payload, flush: true);
      try {
        await tmp.rename(target.path);
      } catch (_) {
        // Windows cannot rename over an existing file.
        if (target.existsSync()) await target.delete();
        await tmp.rename(target.path);
      }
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
      const maxPackageBytes = 256 * 1024;
      if (bytes.length > maxPackageBytes) {
        return 'Package is larger than 256 KB';
      }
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
      // Validate the source before anything touches disk: a package without a
      // usable pointer must never leave an orphan file behind.
      final source = payload.source;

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
      if (existing != -1) {
        final old = _installed[existing];
        // Same location + kind means the same cache can be upgraded in place.
        // Only a moved source invalidates the file; version and checksum
        // changes are reconciled by [ExtensionCache.ensureSynced].
        if (old.source.kind != source.kind ||
            old.source.location != source.location) {
          await ExtensionCache.instance.remove(manifest.id);
        }
      }
      final next = InstalledExtension(
        manifest: manifest,
        source: source,
        sha256: digest,
        installedAt: existing == -1
            ? DateTime.now()
            : _installed[existing].installedAt,
        enabled: existing == -1 ? true : _installed[existing].enabled,
        priority: existing == -1 ? 0 : _installed[existing].priority,
      );
      if (existing == -1) {
        _installed.add(next);
      } else {
        _installed[existing] = next;
      }
      // Reassign contiguous priorities from the canonical order so uninstall
      // and reinstall cannot leave duplicate ranks.
      final ordered = installed;
      for (var i = 0; i < ordered.length; i++) {
        final idx = _installed.indexWhere((e) => e.id == ordered[i].id);
        _installed[idx] = ordered[i].copyWith(priority: i);
      }
      await _persist();
      // The package on disk now matches the registry entry.
      _updates.remove(manifest.id);
      _setError(null);
      // Show the pending state immediately: the content download is what
      // makes this extension usable, and it can take seconds on a big pack.
      ExtensionCache.instance.markPending(next.id);
      unawaited(() async {
        await ExtensionCache.instance.prefetch([next]);
        await refreshTranslationIndex();
      }());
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
      final bytes = await fetchValidatedBytes(
        url,
        maxBytes: 256 * 1024,
        timeout: const Duration(seconds: 20),
      );
      final matches = _registryEntries.values
          .expand((entries) => entries)
          .where((e) => e.url == url)
          .map((e) => e.sha256.trim().toLowerCase())
          .where((sha) => sha.isNotEmpty)
          .toSet();
      if (matches.length > 1) {
        return 'Registries disagree on this package checksum';
      }
      return await installBytes(
        bytes,
        expectedSha256: matches.isEmpty ? null : matches.first,
      );
    } catch (e) {
      return 'Could not download extension: $e';
    }
  }

  /// Accepts a GitHub repo URL and resolves its `registry.json` on the raw
  /// host. Already-raw registry URLs and direct URLs pass through unchanged.
  static String normalizeRegistryUrl(String input) {
    final raw = input.trim();
    final uri = Uri.tryParse(raw);
    if (uri == null) return raw;
    final host = uri.host.toLowerCase();
    if (host != 'github.com' && host != 'www.github.com') {
      // A hosting root such as https://my-project.web.app means its
      // registry.json; a URL already ending in .json is used as-is.
      final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
      if ((path.isEmpty || path == '') &&
          (uri.isScheme('http') || uri.isScheme('https'))) {
        return '${uri.origin}/registry.json';
      }
      return raw;
    }

    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length < 2) return raw;
    final owner = segments[0];
    final repo = segments[1].endsWith('.git')
        ? segments[1].substring(0, segments[1].length - 4)
        : segments[1];
    var branch = 'main';
    final tree = segments.indexOf('tree');
    if (tree != -1 && segments.length > tree + 1) {
      branch = segments[tree + 1];
    }
    return 'https://raw.githubusercontent.com/$owner/$repo/$branch/registry.json';
  }

  Future<String?> addRegistry(String input) async {
    try {
      final url = normalizeRegistryUrl(input);
      final uri = Uri.parse(url);
      if (!uri.isAbsolute || !(uri.isScheme('http') || uri.isScheme('https'))) {
        return 'Enter an http(s) link';
      }
      final error = await refreshRegistry(url);
      if (error != null) return error;
      if (!_registries.contains(url)) _registries.add(url);
      await _persist();
      _setError(null);
      return null;
    } catch (e) {
      return 'Invalid registry link: $e';
    }
  }

  Future<String?> refreshRegistry(String url) async {
    try {
      final bytes = await fetchValidatedBytes(
        url,
        maxBytes: 1024 * 1024,
        timeout: const Duration(seconds: 20),
      );
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map || decoded['entries'] is! List) {
        return 'Registry must contain an "entries" list';
      }
      final entries = <RegistryEntry>[];
      for (final value in decoded['entries'] as List<dynamic>) {
        if (value is! Map) continue;
        try {
          entries.add(RegistryEntry.fromJson(Map<String, dynamic>.from(value)));
        } catch (e) {
          Logger.warning('Skipping bad registry entry: $e');
        }
      }
      _registryEntries[url] = entries;
      _setError(null);
      unawaited(checkForUpdates());
      return null;
    } catch (e) {
      _setError('Could not read registry: $e');
      return 'Could not read registry: $e';
    }
  }

  /// Turns background updates on or off. Enabling it immediately checks the
  /// registries that are already in memory.
  Future<void> setAutoUpdateExtensions(bool value) async {
    if (_autoUpdate == value) return;
    _autoUpdate = value;
    await _persist();
    notifyListeners();
    if (value) unawaited(checkForUpdates());
  }

  /// Compares installed packages with every configured registry. This is
  /// cheap: registry metadata is already in memory, and no content downloads
  /// until an update is applied.
  Future<int> checkForUpdates() async {
    if (!_isLoaded) return 0;

    final found = <String, ExtensionUpdate>{};
    for (final extension in _installed) {
      if (extension.source.kind != ExtensionSourceKind.url) continue;
      final matches = <RegistryEntry>[];
      for (final entries in _registryEntries.values) {
        for (final entry in entries) {
          if (entry.manifest.id == extension.id) matches.add(entry);
        }
      }
      if (matches.isEmpty) continue;
      final checksums = matches
          .map((entry) => entry.sha256.trim().toLowerCase())
          .where((sha) => sha.isNotEmpty)
          .toSet();
      // Unknown or conflicting hashes are not safe to install automatically.
      if (checksums.length != 1) continue;
      final candidate = matches.firstWhere(
        (entry) => entry.sha256.trim().isNotEmpty,
      );
      if (checksums.first == extension.sha256.trim().toLowerCase()) continue;
      found[extension.id] = ExtensionUpdate(
        installed: extension,
        entry: candidate,
      );
    }

    final changed =
        found.length != _updates.length ||
        found.entries.any(
          (entry) =>
              _updates[entry.key]?.entry.sha256 != entry.value.entry.sha256,
        );
    _updates
      ..clear()
      ..addAll(found);
    if (changed) notifyListeners();

    if (_autoUpdate && _updates.isNotEmpty) {
      unawaited(applyAvailableUpdates(auto: true));
    }
    return _updates.length;
  }

  /// Applies every known update. [auto] skips packages the operator disabled:
  /// a disabled package is not consuming its new songs, so it can wait.
  Future<int> applyAvailableUpdates({bool auto = false}) async {
    if (_applyingUpdates || _updates.isEmpty) return 0;
    _applyingUpdates = true;
    notifyListeners();
    var updated = 0;
    try {
      final targets = _updates.values
          .where((update) => !auto || update.installed.enabled)
          .map((update) => update.id)
          .toList();
      for (final id in targets) {
        if (!_updates.containsKey(id)) continue;
        if (await _applyUpdate(id)) updated++;
      }
    } finally {
      _applyingUpdates = false;
      notifyListeners();
    }
    return updated;
  }

  /// Applies one update. Returns false when the download or index fails; the
  /// previous content stays usable and the update stays available.
  Future<bool> updateExtension(String id) async {
    if (_applyingUpdates) return false;
    _applyingUpdates = true;
    notifyListeners();
    try {
      return await _applyUpdate(id);
    } finally {
      _applyingUpdates = false;
      notifyListeners();
    }
  }

  Future<bool> _applyUpdate(String id) async {
    final update = _updates[id];
    if (update == null) return false;
    final error = await installFromUrl(update.entry.url);
    if (error != null) {
      Logger.warning('Extension update failed for $id: $error');
      return false;
    }
    InstalledExtension? installedNow;
    for (final extension in _installed) {
      if (extension.id == id) {
        installedNow = extension;
        break;
      }
    }
    if (installedNow != null) {
      try {
        await ExtensionCache.instance.ensureSynced(installedNow);
      } catch (e) {
        Logger.warning('Extension update content failed for $id: $e');
        return false;
      }
    }
    _updates.remove(id);
    notifyListeners();
    return true;
  }

  Future<void> removeRegistry(String url) async {
    _registries.remove(url);
    _registryEntries.remove(url);
    await _persist();
    notifyListeners();
  }

  Future<void> setEnabled(String id, bool enabled) async {
    final index = _installed.indexWhere((e) => e.id == id);
    if (index == -1) return;
    _installed[index] = _installed[index].copyWith(enabled: enabled);
    await _persist();
    await refreshTranslationIndex();
    notifyListeners();
  }

  Future<void> movePriority(String id, int delta) async {
    final sorted = [..._installed]
      ..sort((a, b) => a.priority.compareTo(b.priority));
    final index = sorted.indexWhere((e) => e.id == id);
    final target = index + delta;
    if (index == -1 || target < 0 || target >= sorted.length) return;
    final item = sorted.removeAt(index);
    sorted.insert(target, item);
    for (var i = 0; i < sorted.length; i++) {
      _installed[_installed.indexWhere((e) => e.id == sorted[i].id)] = sorted[i]
          .copyWith(priority: i);
    }
    await _persist();
    await refreshTranslationIndex();
    notifyListeners();
  }

  Future<void> uninstall(String id) async {
    _installed.removeWhere((e) => e.id == id);
    _updates.remove(id);
    _includedLyricSongs.remove(id);
    _promptedLyricRevision.remove(id);
    _lyricSongKeys.remove(id);
    await _persistLibrary();
    await ExtensionCache.instance.remove(id);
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
    await refreshTranslationIndex();
    notifyListeners();
  }

  List<InstalledExtension> _enabled(ExtensionCapability capability) => installed
      .where((e) => e.enabled && e.manifest.provides(capability))
      .toList();

  /// Metadata-only rows for the library grid; full lyrics load on selection.
  ///
  /// [excludeLibrary] carries the keys of songs the app already has (see
  /// [ExtensionCache.lyricKey]). Lyrics that match one of those are that
  /// song's text, not a second copy. Lyrics with no song row of their own are
  /// only returned after the operator accepted the extension's offer — a bulk
  /// lyrics pack must not flood the library unasked.
  Future<List<SongItem>> librarySongs({
    Set<String> excludeLibrary = const {},
  }) async {
    final songs = await ExtensionCache.instance.songSummaries(
      _enabled(ExtensionCapability.songProvider),
    );
    final lyricExtensions = _enabled(ExtensionCapability.lyricsProvider);
    if (lyricExtensions.isEmpty) return songs;
    final candidates = await _lyricSongCandidates(
      lyricExtensions,
      excludeLibrary: excludeLibrary,
      songRows: songs,
    );
    _recordLyricSongKeys(lyricExtensions, candidates);
    return [
      ...songs,
      for (final song in candidates)
        if (_isLyricSongIncluded(song)) song,
    ];
  }

  /// Searches extension caches. Only matching rows are materialized.
  Future<List<SongItem>> searchSongs(
    String query, {
    int limit = 40,
    Set<String> excludeLibrary = const {},
  }) async {
    final songs = await ExtensionCache.instance.search(
      _enabled(ExtensionCapability.songProvider),
      query,
      limit: limit,
    );
    final lyricExtensions = _enabled(ExtensionCapability.lyricsProvider);
    if (lyricExtensions.isEmpty) return songs;
    final exclude = <String>{
      ...excludeLibrary,
      for (final song in songs)
        ExtensionCache.lyricKey(song.title, song.artist),
    };
    final lyricSongs = await ExtensionCache.instance.searchLyricSongs(
      lyricExtensions,
      query,
      exclude: exclude,
      limit: limit,
    );
    final visible = [
      for (final song in lyricSongs)
        if (_isLyricSongIncluded(song)) song,
    ];
    if (visible.isEmpty) return songs;
    return [...songs, ...visible];
  }

  /// Lyric text matches from every enabled lyrics provider. Used for phrases
  /// that the bundled catalog cannot search because it stores metadata only.
  Future<List<({String title, String artist, String text})>> searchLyricText(
    String query, {
    int limit = 40,
  }) => ExtensionCache.instance.searchLyricText(
    _enabled(ExtensionCapability.lyricsProvider),
    query,
    limit: limit,
  );

  // --- Lyric-only songs: offer, accept, dismiss -----------------------------

  /// Accepted lyric-only song keys, per extension id.
  final Map<String, Set<String>> _includedLyricSongs = {};

  /// Content revision (`<version>:<checksum>`) the operator was last offered,
  /// per extension id. A new revision asks again; the same one never nags.
  final Map<String, String> _promptedLyricRevision = {};

  /// Lyric-only keys seen in the last library scan, per extension id. Kept so
  /// accepting an offer does not have to re-read every cache.
  final Map<String, Set<String>> _lyricSongKeys = {};

  String _revisionOf(InstalledExtension extension) =>
      '${extension.source.version}:${extension.source.checksum}';

  String _lyricKeyOf(SongItem song) =>
      ExtensionCache.lyricKey(song.title, song.artist);

  String? _extensionIdOf(SongItem song) {
    final separator = song.id.indexOf(':');
    if (separator <= 0) return null;
    return song.id.substring(0, separator);
  }

  bool _isLyricSongIncluded(SongItem song) {
    final extensionId = _extensionIdOf(song);
    if (extensionId == null) return false;
    return _includedLyricSongs[extensionId]?.contains(_lyricKeyOf(song)) ??
        false;
  }

  Future<List<SongItem>> _lyricSongCandidates(
    Iterable<InstalledExtension> extensions, {
    required Set<String> excludeLibrary,
    List<SongItem> songRows = const [],
  }) {
    final exclude = <String>{
      ...excludeLibrary,
      for (final song in songRows)
        ExtensionCache.lyricKey(song.title, song.artist),
    };
    return ExtensionCache.instance.lyricSongSummaries(
      extensions,
      exclude: exclude,
    );
  }

  void _recordLyricSongKeys(
    Iterable<InstalledExtension> extensions,
    List<SongItem> candidates,
  ) {
    final grouped = <String, Set<String>>{};
    for (final song in candidates) {
      final extensionId = _extensionIdOf(song);
      if (extensionId == null) continue;
      grouped.putIfAbsent(extensionId, () => <String>{}).add(_lyricKeyOf(song));
    }
    for (final extension in extensions) {
      _lyricSongKeys[extension.id] = grouped[extension.id] ?? <String>{};
    }
  }

  /// Extensions whose lyrics contain new songs the operator has not added.
  /// Counts exclude anything already included, so a second content revision
  /// only offers what actually changed.
  ///
  /// [includePrompted] keeps offers the operator already declined for this
  /// revision. Settings uses it so "Not now" is never a dead end; the Songs
  /// banner filters those out via [ExtensionLibraryOffer.prompted].
  Future<List<ExtensionLibraryOffer>> pendingLyricSongOffers({
    Set<String> excludeLibrary = const {},
    bool includePrompted = false,
  }) async {
    final lyricExtensions = _enabled(ExtensionCapability.lyricsProvider);
    if (lyricExtensions.isEmpty) return const [];
    final songRows = await ExtensionCache.instance.songSummaries(
      _enabled(ExtensionCapability.songProvider),
    );
    final candidates = await _lyricSongCandidates(
      lyricExtensions,
      excludeLibrary: excludeLibrary,
      songRows: songRows,
    );
    _recordLyricSongKeys(lyricExtensions, candidates);
    final grouped = <String, List<SongItem>>{};
    for (final song in candidates) {
      final extensionId = _extensionIdOf(song);
      if (extensionId == null) continue;
      grouped.putIfAbsent(extensionId, () => <SongItem>[]).add(song);
    }
    final offers = <ExtensionLibraryOffer>[];
    for (final extension in lyricExtensions) {
      final prompted =
          _promptedLyricRevision[extension.id] == _revisionOf(extension);
      if (prompted && !includePrompted) continue;
      final included = _includedLyricSongs[extension.id] ?? const <String>{};
      final count = (grouped[extension.id] ?? const <SongItem>[])
          .where((song) => !included.contains(_lyricKeyOf(song)))
          .length;
      if (count == 0) continue;
      offers.add(
        ExtensionLibraryOffer(
          extensionId: extension.id,
          extensionName: extension.manifest.name,
          count: count,
          prompted: prompted,
        ),
      );
    }
    return offers;
  }

  /// Adds every lyric-only song the extension currently supplies. Returns how
  /// many were new.
  Future<int> includeLyricSongs(
    String id, {
    Set<String> excludeLibrary = const {},
  }) async {
    final matches = _installed.where((e) => e.id == id).toList();
    if (matches.isEmpty) return 0;
    final extension = matches.first;
    final cached = _lyricSongKeys[id];
    final keys = cached != null && cached.isNotEmpty
        ? cached
        : {
            for (final song in await _lyricSongCandidates(
              [extension],
              excludeLibrary: excludeLibrary,
              songRows: await ExtensionCache.instance.songSummaries(
                _enabled(ExtensionCapability.songProvider),
              ),
            ))
              _lyricKeyOf(song),
          };
    final included = _includedLyricSongs.putIfAbsent(id, () => <String>{});
    var added = 0;
    for (final key in keys) {
      if (included.add(key)) added++;
    }
    _promptedLyricRevision[id] = _revisionOf(extension);
    await _persistLibrary();
    notifyListeners();
    return added;
  }

  /// Remembers that this content revision was offered and declined, so the
  /// prompt does not return until the extension ships something new.
  Future<void> dismissLyricSongOffer(String id) async {
    final matches = _installed.where((e) => e.id == id).toList();
    if (matches.isEmpty) return;
    _promptedLyricRevision[id] = _revisionOf(matches.first);
    await _persistLibrary();
    notifyListeners();
  }

  Future<void> _loadLibraryDecisions() async {
    final dir = await AppStorage.getExtensionsDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}$_libraryFileName');
    if (!file.existsSync()) return;
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map) return;
      _includedLyricSongs.clear();
      _promptedLyricRevision.clear();
      for (final entry in decoded.entries) {
        final value = entry.value;
        if (value is! Map) continue;
        final id = entry.key.toString();
        final included = (value['included'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toSet();
        if (included.isNotEmpty) _includedLyricSongs[id] = included;
        final prompted = value['prompted']?.toString();
        if (prompted != null && prompted.isNotEmpty) {
          _promptedLyricRevision[id] = prompted;
        }
      }
    } catch (e) {
      Logger.warning('Could not read extension library decisions: $e');
    }
  }

  Future<void>? _libraryPersistChain;

  Future<void> _persistLibrary() {
    final previous = _libraryPersistChain ?? Future.value();
    final next = previous.then((_) => _writeLibraryDecisions());
    _libraryPersistChain = next;
    return next.whenComplete(() {
      if (identical(_libraryPersistChain, next)) _libraryPersistChain = null;
    });
  }

  Future<void> _writeLibraryDecisions() async {
    final dir = await AppStorage.getExtensionsDirectory();
    final target = File(
      '${dir.path}${Platform.pathSeparator}$_libraryFileName',
    );
    final tmp = File('${target.path}.tmp');
    final ids = <String>{
      ..._includedLyricSongs.keys,
      ..._promptedLyricRevision.keys,
    };
    final payload = json.encode({
      for (final id in ids)
        id: {
          'included': (_includedLyricSongs[id] ?? const <String>{}).toList(),
          if (_promptedLyricRevision[id] != null)
            'prompted': _promptedLyricRevision[id],
        },
    });
    try {
      await tmp.writeAsString(payload, flush: true);
      try {
        await tmp.rename(target.path);
      } catch (_) {
        if (target.existsSync()) await target.delete();
        await tmp.rename(target.path);
      }
    } catch (e) {
      Logger.error('Could not save extension library decisions: $e');
    }
  }

  /// Loads one full song from its extension cache on demand.
  Future<SongItem?> getSong(String extensionId, String localId) async {
    for (final extension in _installed) {
      if (extension.id == extensionId) {
        return ExtensionCache.instance.getSong(extension, localId);
      }
    }
    return null;
  }

  /// Translation names for pickers; verse text is loaded on demand via
  /// [versesOf], so this never materializes whole translations.
  Future<List<ExtensionTranslation>> translations() => ExtensionCache.instance
      .translationSummaries(_enabled(ExtensionCapability.scriptureProvider));

  /// Extension-only translation IDs carry a trailing `X` so they never
  /// collide with bundled codes or an online API lookup. The suffix is
  /// internal; every display and remote surface uses the public short code.
  static String _publicCodeFor(String id) {
    final upper = id.toUpperCase();
    if (upper.length > 1 && upper.endsWith('X')) {
      final base = upper.substring(0, upper.length - 1);
      if (!BibleEngine.offlineTranslations.contains(base) &&
          !BibleEngine.translationNames.containsKey(base)) {
        return base;
      }
    }
    return upper;
  }

  /// Public short code for display and cross-surface requests
  /// (e.g. `NIVX` -> `NIV`, and an installed `NIV` resolves the same way).
  String displayTranslationCode(String code) {
    final resolved = _resolveTranslationCode(code);
    return _publicCodeFor(resolved);
  }

  /// Internal extension lookup code (`NIV` -> `NIVX` when installed).
  String canonicalTranslationCode(String code) => _resolveTranslationCode(code);

  /// Translation codes supplied by extensions, for pickers.
  Future<List<String>> translationCodes() async {
    final result = <String>{};
    for (final owner in _translationOwners.keys) {
      result.add(displayTranslationCode(owner));
    }
    return result.toList()..sort();
  }

  String _resolveTranslationCode(String code) {
    final upper = code.trim().toUpperCase();
    return _translationAliases[upper] ?? upper;
  }

  bool hasTranslation(String code) =>
      _translationOwners.containsKey(_resolveTranslationCode(code));

  /// Cached translation IDs for UI pickers — safe to read during build.
  List<String> get cachedTranslationCodes {
    final codes = <String>{};
    for (final owner in _translationOwners.keys) {
      codes.add(displayTranslationCode(owner));
    }
    return codes.toList()..sort();
  }

  String? translationLabel(String code) =>
      _translationLabels[_resolveTranslationCode(code)];

  /// Verses for a reference, routed to the extension that owns [code].
  Future<List<({int book, int chapter, int verse, String text})>>
  versesForReference(
    String code, {
    required int book,
    required int chapter,
    int? verseStart,
    int? verseEnd,
  }) async {
    final resolved = _resolveTranslationCode(code);
    final owner = _translationOwners[resolved];
    if (owner == null) return const [];
    var verses = await ExtensionCache.instance.versesOf(
      owner,
      resolved,
      book: book,
      chapter: chapter,
    );
    if (verseStart != null) {
      final end = verseEnd ?? verseStart;
      verses = verses
          .where((v) => v.verse >= verseStart && v.verse <= end)
          .toList();
    }
    return verses;
  }

  Future<void> refreshTranslationIndex() async {
    _translationOwners.clear();
    _translationLabels.clear();
    _translationAliases.clear();
    BibleEngine.clearTranslationCaches();
    final providers = _enabled(ExtensionCapability.scriptureProvider);
    for (final extension in providers) {
      for (final summary in await ExtensionCache.instance.translationSummaries([
        extension,
      ])) {
        final id = summary.id.toUpperCase();
        // Never let an extension hijack a built-in translation code.
        if (BibleEngine.offlineTranslations.contains(id) ||
            BibleEngine.translationNames.containsKey(id) ||
            BibleEngine.offlineTranslations.contains(
              summary.name.toUpperCase(),
            )) {
          continue;
        }
        // putIfAbsent keeps the highest-priority provider (first in the list).
        _translationOwners.putIfAbsent(id, () => extension);
        _translationLabels.putIfAbsent(id, () => summary.name);
        _translationAliases.putIfAbsent(summary.name.toUpperCase(), () => id);
        final publicCode = _publicCodeFor(id);
        if (publicCode != id) {
          _translationAliases.putIfAbsent(publicCode, () => id);
        }
        _translationLabels[summary.name.toUpperCase()] = summary.name;
      }
    }
    notifyListeners();
  }

  Future<List<({int book, int chapter, int verse, String text})>> versesOf(
    String extensionId,
    String translationId, {
    int? book,
    int? chapter,
  }) async {
    for (final extension in _installed) {
      if (extension.id == extensionId) {
        return ExtensionCache.instance.versesOf(
          extension,
          translationId,
          book: book,
          chapter: chapter,
        );
      }
    }
    return const [];
  }

  Future<String?> lyricsFor(String title, String artist) => ExtensionCache
      .instance
      .lyricsFor(_enabled(ExtensionCapability.lyricsProvider), title, artist);

  /// Re-attempts a failed content download. Returns null on success.
  Future<String?> retrySync(String id) async {
    final matches = _installed.where((e) => e.id == id).toList();
    if (matches.isEmpty) return 'Extension is not installed';
    final extension = matches.first;
    try {
      await ExtensionCache.instance.ensureSynced(extension);
      await refreshTranslationIndex();
      return null;
    } catch (e) {
      return 'Could not download content: $e';
    }
  }
}
