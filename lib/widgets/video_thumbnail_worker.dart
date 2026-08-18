import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../services/logger.dart';
import '../services/video_thumbnail_manager.dart';

/// Invisible off-screen worker widget that enables media_kit to extract HD video thumbnails
/// in the background without needing the user to play the video.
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
  late final VideoController _controller = VideoController(_player);

  @override
  void initState() {
    super.initState();
    _player.setVolume(0.0);
    VideoThumbnailManager.instance.registerWorker(_captureFrame);
  }

  Future<Uint8List?> _captureFrame(String videoPath) async {
    if (!File(videoPath).existsSync()) return null;
    try {
      await _player.open(Media(videoPath), play: true);
      // Wait for the first frame to render into the texture
      await _player.stream.position
          .firstWhere((p) => p.inMilliseconds >= 30)
          .timeout(
            const Duration(milliseconds: 1500),
            onTimeout: () => Duration.zero,
          );

      await _player.pause();
      await Future.delayed(const Duration(milliseconds: 100));

      final bytes = await _player.screenshot(format: 'image/jpeg');
      return bytes;
    } catch (e) {
      Logger.warning('Worker captureFrame failed for $videoPath: $e');
      return null;
    }
  }

  @override
  void reassemble() {
    super.reassemble();
    try {
      _player.stop();
    } catch (_) {}
  }

  @override
  void dispose() {
    VideoThumbnailManager.instance.registerWorker(null);
    try {
      _player.stop();
      _player.dispose();
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 1x1 offscreen video canvas required by media_kit texture pipeline
    return SizedBox(
      width: 1,
      height: 1,
      child: Opacity(
        opacity: 0.01,
        child: Video(
          controller: _controller,
          controls: NoVideoControls,
          subtitleViewConfiguration: const SubtitleViewConfiguration(
            visible: false,
          ),
        ),
      ),
    );
  }
}
