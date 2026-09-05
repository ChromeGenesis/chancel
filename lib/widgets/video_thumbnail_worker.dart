import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import '../services/logger.dart';
import '../services/video_thumbnail_manager.dart';

/// Width thumbnails are persisted at. Cards render ≤ ~300 px; 640 px covers
/// high-DPI without keeping 1080p/4K captures (8–33 MB decoded) on disk.
const int _thumbCaptureWidth = 640;

/// Background worker widget that extracts video thumbnails via media_kit.
///
/// Creates NO [VideoController] and registers no Flutter GPU texture —
/// [Player.screenshot()] works headlessly, so the widget exists only to own
/// the [Player] lifecycle. (An earlier revision built a `Video` child behind
/// `Offstage` to "hold a surface", but Offstage children still build, which
/// allocated a native D3D/ANGLE VideoOutput texture for a screenshot-only
/// worker — and its cleanup callback crashed during hot-restart.)
class VideoThumbnailWorker extends StatefulWidget {
  const VideoThumbnailWorker({super.key});

  @override
  State<VideoThumbnailWorker> createState() => _VideoThumbnailWorkerState();
}

class _VideoThumbnailWorkerState extends State<VideoThumbnailWorker> {
  late final Player _player = Player(
    configuration: const PlayerConfiguration(
      pitch: false,
      logLevel: MPVLogLevel.warn,
    ),
  );
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _player.setVolume(0.0);
    VideoThumbnailManager.instance.registerWorker(_captureFrame);
  }

  Future<Uint8List?> _captureFrame(String videoPath) async {
    if (_disposed) return null;
    if (!File(videoPath).existsSync()) return null;
    try {
      await _player.open(Media(videoPath), play: true);
      // Wait for player to start decoding stream
      await Future.any([
        _player.stream.position.firstWhere((p) => p.inMilliseconds >= 250),
        _player.stream.buffer.firstWhere((b) => b.inMilliseconds > 0),
        Future.delayed(const Duration(milliseconds: 1000)),
      ]);

      if (_disposed) return null;
      // Seek slightly past initial black intro frames
      try {
        await _player.seek(const Duration(milliseconds: 800));
        await Future.delayed(const Duration(milliseconds: 150));
      } catch (_) {}

      if (_disposed) return null;
      await _player.pause();
      await Future.delayed(const Duration(milliseconds: 100));

      if (_disposed) return null;
      Uint8List? bytes = await _player.screenshot(format: 'image/jpeg');
      bytes ??= await _player.screenshot(format: 'image/png');
      bytes ??= await _player.screenshot();
      if (bytes == null) return null;
      return await _downscale(bytes);
    } catch (e) {
      Logger.warning('Worker captureFrame failed for $videoPath: $e');
      return null;
    }
  }

  /// Captures land at the video's native decode size; re-decode downscaled
  /// before persisting so the cache holds ~640 px files, not 4K frames.
  Future<Uint8List?> _downscale(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: _thumbCaptureWidth,
      );
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();
      return data?.buffer.asUint8List();
    } catch (e) {
      Logger.warning('Thumbnail downscale failed: $e');
      return bytes; // fall back to the native-res capture
    }
  }

  @override
  void reassemble() {
    super.reassemble();
    VideoThumbnailManager.instance.registerWorker(null);
    try {
      _player.stop();
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    VideoThumbnailManager.instance.registerWorker(null);
    try {
      _player.stop();
      _player.dispose();
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Headless: the player never renders to a texture, so nothing to show.
    return const SizedBox.shrink();
  }
}
