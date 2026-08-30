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

  static const String _storageKey = 'rhema_video_durations';

  /// video path → duration in milliseconds
  final Map<String, int> _cache = {};
  final Set<String> _probing = {};

  Map<String, int> get cache => Map.unmodifiable(_cache);

  Future<void> init(List<String> videoPaths) async {
    await _loadPersisted();
    for (final path in videoPaths) {
      if (path.isNotEmpty && !_cache.containsKey(path)) {
        probeDuration(path);
      }
    }
  }

  int? getDurationMs(String videoPath) => _cache[videoPath];

  String formatDuration(String videoPath) {
    final ms = _cache[videoPath];
    if (ms == null || ms <= 0) return '';
    return _formatMs(ms);
  }

  Future<void> probeDuration(String videoPath) async {
    if (videoPath.isEmpty || _cache.containsKey(videoPath) || _probing.contains(videoPath)) return;
    _probing.add(videoPath);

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
        _persist();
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
        final Map<String, dynamic> decoded =
            Map<String, dynamic>.from(_decode(raw));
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

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = _encode(_cache);
      await prefs.setString(_storageKey, raw);
    } catch (e) {
      Logger.warning('Error persisting video durations: $e');
    }
  }

  String _encode(Map<String, int> map) {
    final sb = StringBuffer('{');
    var first = true;
    for (final e in map.entries) {
      if (!first) sb.write(',');
      sb.write('"${e.key}":${e.value}');
      first = false;
    }
    sb.write('}');
    return sb.toString();
  }

  static String _formatMs(int ms) {
    final totalSec = ms ~/ 1000;
    final min = totalSec ~/ 60;
    final sec = totalSec % 60;
    return min > 0 ? '${min}m ${sec.toString().padLeft(2, '0')}s' : '${sec}s';
  }
}
