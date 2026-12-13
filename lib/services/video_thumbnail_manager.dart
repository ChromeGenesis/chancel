import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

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
  final Set<String> _queued = {};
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

  /// Preloads cached thumbnails from disk for saved videos.
  ///
  /// Verification only: a missing thumbnail is NOT queued here. The queue is
  /// fed by [getOrGenerateThumbnail] from cards that actually reached the
  /// screen, so opening the deck no longer starts an mpv pass over the whole
  /// video library (minutes of decode on a CPU-only machine).
  Future<void> initCache(List<String> videoPaths) async {
    if (videoPaths.isEmpty) return;
    try {
      bool changed = false;
      for (final videoPath in videoPaths) {
        if (videoPath.isEmpty) continue;
        final thumbFile = await AppStorage.getVideoThumbnailFile(videoPath);
        // Async stat forms: this loop runs for the whole library, and sync
        // existsSync/lengthSync per video blocked the UI isolate.
        if (await thumbFile.exists() && await thumbFile.length() > 0) {
          _markVerified(thumbFile.path);
          if (_cache[videoPath] != thumbFile.path) {
            _cache[videoPath] = thumbFile.path;
            changed = true;
          }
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

  /// Screenshots land at the video's native decode size. Re-encode them
  /// downscaled here so every writer (queue worker, live preview) stores the
  /// same ~640 px file instead of a 4K JPEG that the grid then decodes.
  static const int thumbnailWidth = 640;

  Future<Uint8List> _prepareThumbnailBytes(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: thumbnailWidth,
      );
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();
      return data?.buffer.asUint8List() ?? bytes;
    } catch (e) {
      Logger.warning('Thumbnail downscale failed: $e');
      return bytes;
    }
  }

  Future<void> saveThumbnailBytes(String videoPath, Uint8List bytes) async {
    if (bytes.isEmpty) return;
    try {
      final prepared = await _prepareThumbnailBytes(bytes);
      final thumbFile = await AppStorage.getVideoThumbnailFile(videoPath);
      await thumbFile.writeAsBytes(prepared);
      _cache[videoPath] = thumbFile.path;
      _markVerified(thumbFile.path);
      notifyListeners();
    } catch (e) {
      Logger.warning('Error saving thumbnail bytes: $e');
    }
  }

  Future<String?> getOrGenerateThumbnail(String videoPath) async {
    if (videoPath.isEmpty) return null;
    final cached = _cache[videoPath];
    if (cached != null) {
      // Previously this stat ran twice per card per rebuild even after the
      // path had been verified in this session.
      if (_verifiedPaths.contains(cached)) return cached;
      if (await File(cached).exists() && await File(cached).length() > 0) {
        _markVerified(cached);
        return cached;
      }
    }

    final thumbFile = await AppStorage.getVideoThumbnailFile(videoPath);

    if (await thumbFile.exists() && await thumbFile.length() > 0) {
      _cache[videoPath] = thumbFile.path;
      _markVerified(thumbFile.path);
      notifyListeners();
      return thumbFile.path;
    }

    if (_queued.add(videoPath)) {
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
    _queued.remove(videoPath);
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
          _queued.remove(videoPath);
          notifyListeners();
          continue;
        }

        final raw = await _worker!(videoPath);
        if (raw != null && raw.isNotEmpty) {
          final bytes = await _prepareThumbnailBytes(raw);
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
        _queued.remove(videoPath);
      }
      await Future.delayed(const Duration(milliseconds: 60));
    }

    _isProcessing = false;
  }
}
