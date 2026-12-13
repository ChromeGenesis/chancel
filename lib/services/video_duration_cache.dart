import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'logger.dart';

/// Probes and caches video durations using media_kit without playback.
///
/// On init, loads persisted durations from SharedPreferences.
/// When a new video path is encountered, opens a throwaway [Player] to read
/// [stream.duration], then disposes it and persists the result.
class VideoDurationCache extends ChangeNotifier {
  static final VideoDurationCache instance = VideoDurationCache._();
  VideoDurationCache._();

  static const String _storageKey = 'chancel_video_durations';

  /// video path → duration in milliseconds
  final Map<String, int> _cache = {};
  final Set<String> _probing = {};

  // Startup probes at most [_maxConcurrentProbes] mpv players at once; one
  // full Player per video, all simultaneously, spiked CPU/RAM at launch.
  static const int _maxConcurrentProbes = 2;
  final List<String> _probeQueue = [];
  int _activeProbes = 0;
  Timer? _persistDebounce;

  Map<String, int> get cache => Map.unmodifiable(_cache);

  bool _loaded = false;

  Future<void> init(List<String> videoPaths) async {
    if (!_loaded) {
      await _loadPersisted();
      _loaded = true;
    }
    pruneToPaths(videoPaths);
    // No bulk probing here: the grid enqueues a probe only for the cards it
    // actually builds. Probing every saved video opened a throwaway mpv per
    // file as soon as the deck appeared.
  }

  /// Drops persisted durations for files no longer in the library.
  ///
  /// The map was append-only: removed or relinked videos left an entry in
  /// memory and in prefs forever, so the JSON blob grew across seasons.
  void pruneToPaths(Iterable<String> videoPaths) {
    final keep = videoPaths.toSet();
    final before = _cache.length;
    _cache.removeWhere((path, _) => !keep.contains(path));
    if (_cache.length != before) {
      notifyListeners();
      _persistSoon();
    }
  }

  void removePath(String path) {
    if (_cache.remove(path) == null) return;
    notifyListeners();
    _persistSoon();
  }

  int? getDurationMs(String videoPath) => _cache[videoPath];

  /// Enqueues a probe; at most [_maxConcurrentProbes] run concurrently.
  Future<void> probeDuration(String videoPath) async {
    if (videoPath.isEmpty ||
        _cache.containsKey(videoPath) ||
        _probing.contains(videoPath)) {
      return;
    }
    _probing.add(videoPath);
    _probeQueue.add(videoPath);
    _pumpQueue();
  }

  void _pumpQueue() {
    while (_activeProbes < _maxConcurrentProbes && _probeQueue.isNotEmpty) {
      final path = _probeQueue.removeAt(0);
      _activeProbes++;
      _probe(path).whenComplete(() {
        _activeProbes--;
        _pumpQueue();
      });
    }
  }

  Future<void> _probe(String videoPath) async {
    Player? player;
    try {
      player = Player(
        configuration: const PlayerConfiguration(
          pitch: false,
          logLevel: MPVLogLevel.error,
        ),
      );

      final completer = Completer<int?>();
      final sub = player.stream.duration.listen((d) {
        if (!completer.isCompleted && d.inMilliseconds > 0) {
          completer.complete(d.inMilliseconds);
        }
      });

      await player.open(Media(videoPath), play: false);

      final duration = await completer.future.timeout(
        const Duration(seconds: 4),
        onTimeout: () => null,
      );

      await sub.cancel();

      if (duration != null && duration > 0) {
        _cache[videoPath] = duration;
        notifyListeners();
        _persistSoon();
      }
    } catch (e) {
      Logger.warning('Duration probe failed for $videoPath: $e');
    } finally {
      _probing.remove(videoPath);
      try {
        await player?.dispose();
      } catch (_) {}
    }
  }

  Future<void> _loadPersisted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final Map<String, dynamic> decoded = Map<String, dynamic>.from(
          _decode(raw),
        );
        for (final e in decoded.entries) {
          final val = e.value;
          if (val is int && val > 0) {
            _cache[e.key] = val;
          }
        }
      }
    } catch (e) {
      Logger.warning('Error loading video duration cache: $e');
    }
  }

  Map<String, dynamic> _decode(String raw) {
    return Map<String, dynamic>.from(jsonDecode(raw) as Map);
  }

  /// Persists are debounced so a batch of fresh probes writes prefs once,
  /// not once per probe.
  void _persistSoon() {
    _persistDebounce?.cancel();
    _persistDebounce = Timer(const Duration(seconds: 2), _persist);
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // json.encode (SSOT for JSON emission) — the old hand-rolled encoder
      // emitted raw backslashes in Windows paths ("C:\\Users\\..." written
      // as literal backslashes), producing invalid JSON whose decode threw
      // on the next launch, silently discarding the whole duration cache.
      final raw = json.encode(_cache);
      await prefs.setString(_storageKey, raw);
    } catch (e) {
      Logger.warning('Error persisting video durations: $e');
    }
  }
}
