import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';
import '../../../services/video_thumbnail_manager.dart';

/// Studio-grade live video preview rendered directly inside the Live Monitor pane.
class LiveMonitorVideoPreview extends StatefulWidget {
  final DisplayState state;

  const LiveMonitorVideoPreview({super.key, required this.state});

  @override
  State<LiveMonitorVideoPreview> createState() =>
      _LiveMonitorVideoPreviewState();
}

class _LiveMonitorVideoPreviewState extends State<LiveMonitorVideoPreview> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  late final Player _player = Player(
    configuration: const PlayerConfiguration(pitch: false),
  );
  late final VideoController _videoController = VideoController(_player);

  String _loadedPath = '';
  StreamSubscription? _posSub;
  StreamSubscription? _durSub;
  StreamSubscription? _playSub;
  int _lastReportedPosMs = -1;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _player.setVolume(0.0);
    _player.setPlaylistMode(PlaylistMode.loop);
    _syncPlayerWithState();
    _listenToStreams();
  }

  void _listenToStreams() {
    _posSub = _player.stream.position.listen((pos) {
      final posMs = pos.inMilliseconds;
      if ((posMs - _lastReportedPosMs).abs() >= 250) {
        _lastReportedPosMs = posMs;
        _displaySync.updateVideoProgress(
          posMs,
          _player.state.duration.inMilliseconds,
          isPlaying: _player.state.playing,
        );
      }
    });

    _durSub = _player.stream.duration.listen((dur) {
      _displaySync.updateVideoProgress(
        _player.state.position.inMilliseconds,
        dur.inMilliseconds,
        isPlaying: _player.state.playing,
      );
      if (_loadedPath.isNotEmpty &&
          VideoThumbnailManager.instance.getCachedThumbnail(_loadedPath) == null) {
        _captureAndSaveLiveThumbnail(_loadedPath);
      }
    });

    _playSub = _player.stream.playing.listen((playing) {
      _displaySync.updateVideoProgress(
        _player.state.position.inMilliseconds,
        _player.state.duration.inMilliseconds,
        isPlaying: playing,
      );
    });
  }

  Future<void> _captureAndSaveLiveThumbnail(String path) async {
    try {
      await Future.delayed(const Duration(milliseconds: 600));
      if (_disposed || _loadedPath != path) return;
      final bytes = await _player.screenshot(format: 'image/jpeg');
      if (bytes != null && bytes.isNotEmpty) {
        await VideoThumbnailManager.instance.saveThumbnailBytes(path, bytes);
      }
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant LiveMonitorVideoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPlayerWithState();
  }

  Future<void> _syncPlayerWithState() async {
    if (_disposed) return;
    final path = widget.state.activeVideoPath;
    if (path.isEmpty || !File(path).existsSync()) return;

    if (_loadedPath != path) {
      _loadedPath = path;
      await _player.open(Media(path), play: widget.state.isVideoPlaying);
    }

    if (widget.state.isVideoPlaying && !_player.state.playing) {
      await _player.play();
    } else if (!widget.state.isVideoPlaying && _player.state.playing) {
      await _player.pause();
    }

    final targetLoop = widget.state.isVideoLooping
        ? PlaylistMode.loop
        : PlaylistMode.single;
    if (_player.state.playlistMode != targetLoop) {
      await _player.setPlaylistMode(targetLoop);
    }

    // Seek synchronization if position drift is significant
    final stateMs = widget.state.videoPositionMs;
    final curPlayerMs = _player.state.position.inMilliseconds;
    if ((stateMs - curPlayerMs).abs() > 2000) {
      await _player.seek(Duration(milliseconds: stateMs));
    }
  }

  @override
  void reassemble() {
    super.reassemble();
    // Cancel subscriptions first so no callbacks fire during stop
    _posSub?.cancel();
    _durSub?.cancel();
    _playSub?.cancel();
    _posSub = null;
    _durSub = null;
    _playSub = null;
    try {
      _player.stop();
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    // Cancel subscriptions before any player interaction to prevent
    // callbacks firing into a disposed object.
    _posSub?.cancel();
    _durSub?.cancel();
    _playSub?.cancel();
    try {
      _player.stop();
      _player.dispose();
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fileName = widget.state.activeVideoPath
        .split(Platform.pathSeparator)
        .last;
    final posMs = widget.state.videoPositionMs;
    final durMs = widget.state.videoDurationMs;

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Live Video Canvas
            Center(
              child: Video(
                controller: _videoController,
                fit: BoxFit.contain,
                controls: NoVideoControls,
                subtitleViewConfiguration: const SubtitleViewConfiguration(
                  visible: false,
                ),
              ),
            ),

            // 2. Gradient overlays for crisp readability
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 44,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black.withAlpha(180), Colors.transparent],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: 48,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black.withAlpha(210), Colors.transparent],
                  ),
                ),
              ),
            ),

            // 3. Top Banner: LIVE Indicator & State
            Positioned(
              top: 6,
              left: 8,
              right: 8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: widget.state.isVideoPlaying
                          ? colors.roseDanger.withAlpha(220)
                          : Colors.amber.withAlpha(220),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 5,
                          height: 5,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          widget.state.isVideoPlaying ? 'LIVE VIDEO' : 'PAUSED',
                          style: GoogleFonts.outfit(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.state.isVideoLooping)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withAlpha(150),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: colors.primary.withAlpha(80),
                          width: 0.5,
                        ),
                      ),
                      child: Text(
                        'LOOP',
                        style: GoogleFonts.outfit(
                          fontSize: 7.5,
                          fontWeight: FontWeight.bold,
                          color: colors.primary,
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // 4. Bottom Info: Filename & Live Duration
            Positioned(
              bottom: 6,
              left: 8,
              right: 8,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      fileName,
                      style: GoogleFonts.outfit(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withAlpha(230),
                        shadows: const [
                          Shadow(color: Colors.black, blurRadius: 4),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${formatDurationMs(posMs)} / ${formatDurationMs(durMs)}',
                    style: GoogleFonts.firaCode(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      shadows: const [
                        Shadow(color: Colors.black, blurRadius: 4),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
