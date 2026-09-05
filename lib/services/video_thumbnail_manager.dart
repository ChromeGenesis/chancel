import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';

import 'app_storage.dart';
import 'logger.dart';

typedef ThumbnailWorkerCallback = Future<Uint8List?> Function(String videoPath);

/// Pure media_kit video thumbnail manager.
/// Uses the app's bundled media_kit engine (mpv-2.dll) to extract HD thumbnails with zero external dependencies.
/// Persists thumbnails to disk alongside saved videos across restarts.
class VideoThumbnailManager extends ChangeNotifier {
  static final VideoThumbnailManager instance = VideoThumbnailManager._();
  VideoThumbnailManager._();

  final Map<String, String> _cache = {};
  final List<String> _queue = [];
  // Thumbnail paths already stat-verified on disk this session. Card builds
  // consult this set instead of a fresh existsSync per rebuild — N cards ×
  // rebuilds × 4 Hz was hammering the disk with synchronous stats.
  final Set<String> _verifiedPaths = {};
  ThumbnailWorkerCallback? _worker;
  bool _isProcessing = false;

  /// True when [thumbPath] is known to exist on disk (verified at init,
  /// write, or queue time). A stale true is safe: Image.file's errorBuilder
  /// covers a file that vanished mid-session.
  bool isThumbnailVerified(String? thumbPath) =>
      thumbPath != null && _verifiedPaths.contains(thumbPath);

  void _markVerified(String? thumbPath) {
    if (thumbPath != null) _verifiedPaths.add(thumbPath);
  }

  void registerWorker(ThumbnailWorkerCallback? worker) {
    _worker = worker;
    if (_worker != null && _queue.isNotEmpty && !_isProcessing) {
      _processQueue();
    }
  }

  /// Preloads cached thumbnails from disk for all saved videos so they are immediately available on start.
  Future<void> initCache(List<String> videoPaths) async {
    if (videoPaths.isEmpty) return;
    try {
      bool changed = false;
      for (final videoPath in videoPaths) {
        if (videoPath.isEmpty) continue;
        final thumbFile = await AppStorage.getVideoThumbnailFile(videoPath);
        // Async stat forms: this loop runs at startup for the whole library,
        // and sync existsSync/lengthSync per video blocked the UI isolate.
        if (await thumbFile.exists() && await thumbFile.length() > 0) {
          _markVerified(thumbFile.path);
          if (_cache[videoPath] != thumbFile.path) {
            _cache[videoPath] = thumbFile.path;
            changed = true;
          }
        } else if (!_queue.contains(videoPath)) {
          _queue.add(videoPath);
        }
      }
      if (changed) {
        notifyListeners();
      }
      if (_queue.isNotEmpty && _worker != null && !_isProcessing) {
        _processQueue();
      }
    } catch (e) {
      Logger.warning('Error preloading thumbnail cache: $e');
    }
  }

  String? getCachedThumbnail(String videoPath) {
    return _cache[videoPath];
  }

  Future<void> saveThumbnailBytes(String videoPath, Uint8List bytes) async {
    if (bytes.isEmpty) return;
    try {
      final thumbFile = await AppStorage.getVideoThumbnailFile(videoPath);
      await thumbFile.writeAsBytes(bytes);
      _cache[videoPath] = thumbFile.path;
      _markVerified(thumbFile.path);
      notifyListeners();
    } catch (e) {
      Logger.warning('Error saving thumbnail bytes: $e');
    }
  }

  Future<String?> getOrGenerateThumbnail(String videoPath) async {
    if (videoPath.isEmpty) return null;
    if (_cache.containsKey(videoPath)) {
      final path = _cache[videoPath]!;
      if (await File(path).exists() && await File(path).length() > 0) {
        return path;
      }
    }

    final thumbFile = await AppStorage.getVideoThumbnailFile(videoPath);

    if (await thumbFile.exists() && await thumbFile.length() > 0) {
      _cache[videoPath] = thumbFile.path;
      _markVerified(thumbFile.path);
      notifyListeners();
      return thumbFile.path;
    }

    if (!_queue.contains(videoPath)) {
      _queue.add(videoPath);
      if (_worker != null && !_isProcessing) {
        _processQueue();
      }
    }

    return null;
  }

  Future<void> deleteThumbnail(String videoPath) async {
    final removed = _cache.remove(videoPath);
    if (removed != null) _verifiedPaths.remove(removed);
    _queue.remove(videoPath);
    try {
      final thumbFile = await AppStorage.getVideoThumbnailFile(videoPath);
      if (await thumbFile.exists()) {
        await thumbFile.delete();
      }
    } catch (_) {}
    notifyListeners();
  }

  void _processQueue() async {
    if (_isProcessing || _queue.isEmpty || _worker == null) return;
    _isProcessing = true;

    while (_queue.isNotEmpty && _worker != null) {
      final videoPath = _queue.first;
      try {
        final thumbFile = await AppStorage.getVideoThumbnailFile(videoPath);

        if (await thumbFile.exists() && await thumbFile.length() > 0) {
          _cache[videoPath] = thumbFile.path;
          _markVerified(thumbFile.path);
          _queue.removeAt(0);
          notifyListeners();
          continue;
        }

        final bytes = await _worker!(videoPath);
        if (bytes != null && bytes.isNotEmpty) {
          await thumbFile.writeAsBytes(bytes);
          _cache[videoPath] = thumbFile.path;
          _markVerified(thumbFile.path);
          notifyListeners();
        }
      } catch (e) {
        Logger.warning('Thumbnail queue item error: $e');
      } finally {
        if (_queue.isNotEmpty && _queue.first == videoPath) {
          _queue.removeAt(0);
        }
      }
      await Future.delayed(const Duration(milliseconds: 60));
    }

    _isProcessing = false;
  }
}
