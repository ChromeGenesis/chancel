import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../models/models.dart';
import '../services/display_sync.dart';
import '../services/display_theme_renderer.dart';
import '../services/logger.dart';
import '../widgets/church_splash_view.dart';
import 'tv/tv_alert_ticker.dart';
import 'tv/tv_countdown_render.dart';
import 'tv/tv_fullscreen_overlay.dart';
import 'tv/tv_media_render.dart';
import 'tv/tv_scripture_render.dart';
import 'tv/tv_song_render.dart';

class TvDisplayScreen extends StatefulWidget {
  final dynamic windowId;
  final Map<String, dynamic>? arguments;

  const TvDisplayScreen({super.key, this.windowId, this.arguments});

  @override
  State<TvDisplayScreen> createState() => _TvDisplayScreenState();
}

class _TvDisplayScreenState extends State<TvDisplayScreen> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  final FocusNode _focusNode = FocusNode();
  bool _isFullscreen = false;
  bool _showControls = false;
  Timer? _syncPollTimer;
  StreamSubscription? _posSub;
  StreamSubscription? _durSub;
  StreamSubscription? _playSub;
  late final Player _player = Player();
  late final VideoController _videoController = VideoController(_player);
  String _currentVideoPath = '';
  int _lastReportedPosMs = -1;
  bool _polling = false;
  bool _sendingVideoProgress = false;
  bool _disposed = false;
  int _lastKnownGeneration = -1;

  @override
  void initState() {
    super.initState();
    _player.setPlaylistMode(PlaylistMode.loop);
    _listenToPlayerStreams();
    _displaySync.addListener(_onStateChange);
    _setupIpcHandler();
    _initSubWindow();
    // Pull the current state immediately, then keep polling so the window
    // stays in sync even if a push broadcast is lost or raced startup.
    _pollMainWindowState();
    // 1 s is enough — push broadcasts (sync_display_state) handle real-time
    // sync; polling is only a safety-net for missed startup pushes.
    _syncPollTimer = Timer.periodic(const Duration(milliseconds: 1000), (_) {
      _pollMainWindowState();
    });
  }

  void _listenToPlayerStreams() {
    _posSub = _player.stream.position.listen((pos) {
      final posMs = pos.inMilliseconds;
      if ((posMs - _lastReportedPosMs).abs() >= 250) {
        _lastReportedPosMs = posMs;
        _sendVideoProgress(
          posMs,
          _player.state.duration.inMilliseconds,
          _player.state.playing,
        );
      }
    });
    _durSub = _player.stream.duration.listen((dur) {
      _sendVideoProgress(
        _player.state.position.inMilliseconds,
        dur.inMilliseconds,
        _player.state.playing,
      );
    });
    _playSub = _player.stream.playing.listen((playing) {
      _sendVideoProgress(
        _player.state.position.inMilliseconds,
        _player.state.duration.inMilliseconds,
        playing,
      );
    });
  }

  // ── IPC helpers ─────────────────────────────────────────────────────────
  /// Cached main-window handle. Window enumeration on the platform channel is
  /// too slow to repeat per video-progress report (every 250 ms), so it is
  /// resolved once and re-resolved only after a failed send.
  WindowController? _mainWindow;
  String? _selfWindowId;

  Future<WindowController?> _resolveMainWindow() async {
    try {
      _selfWindowId ??= (await WindowController.fromCurrentEngine()).windowId;
      if (_mainWindow == null) {
        final windows = await WindowController.getAll();
        for (final wc in windows) {
          if (wc.windowId != _selfWindowId) {
            _mainWindow = wc;
            break;
          }
        }
      }
    } catch (_) {}
    return _mainWindow;
  }

  /// Sends an IPC call to the main operator window. Returns the result cast
  /// to [T], or null on any error / timeout.
  Future<T?> _sendToMainWindow<T>(
    String method, [
    Map<String, dynamic>? args,
  ]) async {
    var target = await _resolveMainWindow();
    if (target == null) return null;
    try {
      return await target
          .invokeMethod<T>(method, args)
          .timeout(const Duration(milliseconds: 1500));
    } catch (_) {
      // Stale handle (e.g. main window recreated) — re-resolve once, retry.
      _mainWindow = null;
      target = await _resolveMainWindow();
      if (target == null) return null;
      try {
        return await target
            .invokeMethod<T>(method, args)
            .timeout(const Duration(milliseconds: 1500));
      } catch (_) {
        return null;
      }
    }
  }

  Future<void> _sendVideoProgress(int posMs, int durMs, bool playing) async {
    if (_disposed || _sendingVideoProgress) return;
    if (_displaySync.state.contentType != ContentType.video ||
        _currentVideoPath.isEmpty) {
      return;
    }
    _sendingVideoProgress = true;
    try {
      await _sendToMainWindow('report_video_status', {
        'positionMs': posMs,
        'durationMs': durMs,
        'isPlaying': playing,
      });
    } finally {
      _sendingVideoProgress = false;
    }
  }

  /// Pulls the current display state from the main operator window over the
  /// multi-window IPC channel. This is the reliable sync path: the sub-window
  /// engine doesn't register app plugins, so the SharedPreferences-based
  /// fallback can't work here, and the push broadcast can race this window's
  /// handler registration at startup.
  Future<void> _pollMainWindowState() async {
    // Skip if a poll is already in flight — prevents timer ticks from
    // stacking up IPC calls when the platform thread is slow.
    if (_polling) return;
    _polling = true;
    try {
      // Cheap integer probe first — only pay for the full-state JSON
      // round-trip (encode on the main window + decode here) when the state
      // actually changed. Idle seconds now cost an int IPC, not a full
      // DisplayState serialization.
      final generation = await _sendToMainWindow<int>('get_display_generation');
      if (generation != null) {
        if (generation == _lastKnownGeneration) return;
        _lastKnownGeneration = generation;
      }
      final responseJson = await _sendToMainWindow<String>('get_display_state');
      if (responseJson != null && responseJson.isNotEmpty) {
        final response = json.decode(responseJson) as Map<String, dynamic>;
        final fullGeneration =
            response['generation'] as int? ??
            generation ??
            _lastKnownGeneration;
        if (fullGeneration != _lastKnownGeneration) {
          _lastKnownGeneration = fullGeneration;
        }
        final stateJson = response['state'] as Map<String, dynamic>?;
        if (stateJson != null) {
          final parsed = DisplayState.fromJson(stateJson);
          // updateFromBroadcast notifies listeners; _onStateChange already
          // setState()s — an explicit one here doubled every rebuild.
          _displaySync.updateFromBroadcast(parsed);
        }
      }
    } catch (_) {
      // Main window handler may not be registered yet — retry next tick.
    } finally {
      _polling = false;
    }
  }

  /// Positions the projector window on its target monitor and enters
  /// fullscreen. Uses the vendored desktop_multi_window window controls:
  /// window_manager cannot run inside sub-window engines (its plugin is not
  /// registered there), which is what previously produced the
  /// MissingPluginException and left the window floating at default size.
  Future<void> _initSubWindow() async {
    try {
      final current = await WindowController.fromCurrentEngine();
      final autoFullscreen =
          widget.arguments != null &&
          widget.arguments!['autoFullscreen'] == true;
      if (widget.arguments != null && widget.arguments!['targetX'] != null) {
        final x = (widget.arguments!['targetX'] as num).toDouble();
        final y = (widget.arguments!['targetY'] as num).toDouble();
        final w =
            (widget.arguments!['targetWidth'] as num?)?.toDouble() ?? 1920;
        final h =
            (widget.arguments!['targetHeight'] as num?)?.toDouble() ?? 1080;
        await current.setBounds(Rect.fromLTWH(x, y, w, h));
      }
      if (autoFullscreen) {
        await current.setFullScreen(true);
        if (mounted) setState(() => _isFullscreen = true);
      }
    } catch (e) {
      Logger.warning('TV window init skipped/error: $e');
    }
  }

  void _setupIpcHandler() async {
    try {
      final current = await WindowController.fromCurrentEngine();
      await current.setWindowMethodHandler((call) async {
        switch (call.method) {
          case 'sync_display_state':
            final jsonMap =
                json.decode(call.arguments.toString()) as Map<String, dynamic>;
            final newState = DisplayState.fromJson(jsonMap);
            // Listener (_onStateChange) rebuilds via updateFromBroadcast's
            // notifyListeners — no second setState needed.
            _displaySync.updateFromBroadcast(newState);
            break;
          case 'video_play':
            await _player.play();
            break;
          case 'video_pause':
            await _player.pause();
            break;
          case 'video_toggle':
            await _player.playOrPause();
            break;
          case 'video_seek':
            final args = call.arguments as Map<dynamic, dynamic>? ?? const {};
            final ms = (args['positionMs'] as num?)?.toInt() ?? 0;
            await _player.seek(Duration(milliseconds: ms));
            break;
          case 'video_restart':
            await _player.seek(Duration.zero);
            await _player.play();
            break;
          case 'video_loop':
            final args = call.arguments as Map<dynamic, dynamic>? ?? const {};
            final loop = args['loop'] == true;
            await _player.setPlaylistMode(
              loop ? PlaylistMode.loop : PlaylistMode.single,
            );
            break;
          case 'video_volume':
            final args = call.arguments as Map<dynamic, dynamic>? ?? const {};
            final vol = (args['volume'] as num?)?.toDouble() ?? 100.0;
            await _player.setVolume(vol);
            break;
          case 'video_mute':
            final args = call.arguments as Map<dynamic, dynamic>? ?? const {};
            final muted = args['muted'] == true;
            await _player.setVolume(
              muted ? 0.0 : _displaySync.state.videoVolume,
            );
            break;
          case 'video_stop':
            await _player.pause();
            await _player.seek(Duration.zero);
            break;
        }
        return null;
      });
    } catch (e) {
      Logger.error('IPC handler setup error: $e');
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
    _syncPollTimer?.cancel();
    // Cancel subscriptions before any player interaction to prevent
    // callbacks firing into a disposed object.
    _posSub?.cancel();
    _durSub?.cancel();
    _playSub?.cancel();
    _displaySync.removeListener(_onStateChange);
    try {
      _player.stop();
      _player.dispose();
    } catch (_) {}
    _focusNode.dispose();
    super.dispose();
  }

  /// Initializes or switches the video player to the given path.
  void _playVideo(String path) {
    if (_currentVideoPath == path) return;
    _currentVideoPath = path;
    _player.open(Media(path));
  }

  Widget _buildVideoPlayer(String path) {
    // Pure render only — opening/switching the player is a side effect driven
    // from _onStateChange so build stays re-entrant.
    return Video(
      controller: _videoController,
      fit: BoxFit.contain,
      controls: NoVideoControls,
      subtitleViewConfiguration: const SubtitleViewConfiguration(
        visible: false,
      ),
    );
  }

  void _onStateChange() {
    final state = _displaySync.state;
    if (state.contentType == ContentType.video &&
        state.activeVideoPath.isNotEmpty) {
      _playVideo(state.activeVideoPath);
    } else if (_currentVideoPath.isNotEmpty) {
      _currentVideoPath = '';
      _player.stop();
    }
    if (mounted) setState(() {});
  }

  Future<void> _toggleFullscreen() async {
    try {
      final current = await WindowController.fromCurrentEngine();
      final currentlyFull = await current.isFullScreen();
      final target = !currentlyFull;
      await current.setFullScreen(target);
      if (mounted) setState(() => _isFullscreen = target);
    } catch (e) {
      Logger.error('Fullscreen toggle error: $e');
      if (mounted) setState(() => _isFullscreen = !_isFullscreen);
    }
  }

  Future<void> _exitFullscreen() async {
    try {
      final current = await WindowController.fromCurrentEngine();
      final currentlyFull = await current.isFullScreen();
      if (currentlyFull) {
        await current.setFullScreen(false);
        if (mounted) setState(() => _isFullscreen = false);
      }
    } catch (e) {
      Logger.error('Exit fullscreen error: $e');
    }
  }

  void _zoomIn() => _sendToMainWindow('set_image_zoom', {'delta': 0.1});
  void _zoomOut() => _sendToMainWindow('set_image_zoom', {'delta': -0.1});
  void _resetZoom() => _sendToMainWindow('reset_image_zoom');

  Future<void> _sendDismissAlert() => _sendToMainWindow('dismiss_alert');

  @override
  Widget build(BuildContext context) {
    final state = _displaySync.state;
    final theme = state.theme;

    if (state.isBlack) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: SizedBox.expand(),
      );
    }

    final baseFont = DisplayThemeRenderer.getBaseFontSize(theme.fontSize);
    final headerFont = DisplayThemeRenderer.getHeaderFontSize(
      theme.headerSize,
      baseFont,
    );

    double multiplier = 1.0;
    if (state.contentType == ContentType.scripture &&
        state.activeScripture != null) {
      multiplier = DisplayThemeRenderer.getScriptureScale(
        state.activeScripture!.text,
      );
    } else if (state.contentType == ContentType.song &&
        state.activeSongSlide != null) {
      multiplier = DisplayThemeRenderer.getSongScale(
        state.activeSongSlide!.lines,
      );
    }

    final calculatedBodySize = (baseFont * multiplier).roundToDouble();
    final calculatedHeaderSize = (headerFont * multiplier).roundToDouble();
    final calculatedSubSize = ((headerFont * 0.5) * multiplier).roundToDouble();

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f11): _toggleFullscreen,
        const SingleActivator(LogicalKeyboardKey.escape): _exitFullscreen,
        // Ctrl+/Ctrl− zoom the projected image; Ctrl+0 resets.
        const SingleActivator(LogicalKeyboardKey.equal, control: true): _zoomIn,
        const SingleActivator(LogicalKeyboardKey.numpadAdd, control: true):
            _zoomIn,
        const SingleActivator(LogicalKeyboardKey.minus, control: true):
            _zoomOut,
        const SingleActivator(LogicalKeyboardKey.numpadSubtract, control: true):
            _zoomOut,
        const SingleActivator(LogicalKeyboardKey.digit0, control: true):
            _resetZoom,
        const SingleActivator(LogicalKeyboardKey.numpad0, control: true):
            _resetZoom,
        // Video shortcuts on projector
        const SingleActivator(LogicalKeyboardKey.space): () {
          if (_displaySync.state.contentType == ContentType.video) {
            _sendToMainWindow('projector_video_toggle');
          }
        },
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
          if (_displaySync.state.contentType == ContentType.video) {
            _sendToMainWindow('projector_video_seek_relative', {
              'deltaMs': -5000,
            });
          }
        },
        const SingleActivator(LogicalKeyboardKey.arrowRight): () {
          if (_displaySync.state.contentType == ContentType.video) {
            _sendToMainWindow('projector_video_seek_relative', {
              'deltaMs': 5000,
            });
          }
        },
        const SingleActivator(LogicalKeyboardKey.keyR): () {
          if (_displaySync.state.contentType == ContentType.video) {
            _sendToMainWindow('projector_video_restart');
          }
        },
      },
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: GestureDetector(
            onDoubleTap: _toggleFullscreen,
            child: MouseRegion(
              onEnter: (_) => setState(() => _showControls = true),
              onExit: (_) => setState(() => _showControls = false),
              child: Container(
                width: double.infinity,
                height: double.infinity,
                decoration: DisplayThemeRenderer.getBackgroundDecoration(state),
                child: Stack(
                  children: [
                    // Full-bleed photo: the logo photo template (and Blank
                    // with a photo) fills the projected screen edge to edge.
                    // Rendered outside the capped content column below,
                    // which would otherwise leave black bars around the
                    // fixed-width card.
                    if (state.isLive &&
                        !state.isClear &&
                        state.contentType == ContentType.splash &&
                        (state.churchSplash.template == 'photo' ||
                            state.churchSplash.template == 'blank') &&
                        state.churchSplash.hasPhoto)
                      Positioned.fill(
                        child: ChurchSplashView(
                          logo: state.churchSplash,
                          fontFamily: theme.fontFamily,
                          nameFontSize: calculatedHeaderSize,
                          taglineFontSize: calculatedSubSize,
                          fullscreenPhoto: true,
                          zoom: state.imageZoom,
                        ),
                      ),

                    // Fullscreen Floating Control Button
                    TvFullscreenButton(
                      showControls: _showControls,
                      isFullscreen: _isFullscreen,
                      onToggleFullscreen: _toggleFullscreen,
                    ),

                    // Standby Subtle Watermark
                    if (!state.isLive || state.isClear)
                      const TvStandbyWatermark(),

                    // Full-bleed photo display (ContentType.photo)
                    if (state.isLive &&
                        !state.isClear &&
                        state.contentType == ContentType.photo &&
                        state.activePhotoPath.isNotEmpty)
                      Positioned.fill(
                        child: AnimatedSwitcher(
                          duration: DisplayThemeRenderer.getTransitionDuration(
                            theme,
                          ),
                          transitionBuilder: (child, animation) =>
                              DisplayThemeRenderer.buildTransition(
                                child: child,
                                animation: animation,
                                transitionType: theme.transitionType,
                              ),
                          child: SizedBox.expand(
                            key: ValueKey(state.activePhotoPath),
                            child: Transform.scale(
                              scale: state.imageZoom,
                              child: Image.file(
                                File(state.activePhotoPath),
                                fit: BoxFit.contain,
                                // Camera originals are 12–24 MP (48–96 MB
                                // decoded); cap the decode at 1080p-class
                                // output, and keep the previous frame alive
                                // during switches so cross-fades don't hitch.
                                cacheWidth: 1920,
                                gaplessPlayback: true,
                                errorBuilder: (_, e, s) => const Center(
                                  child: Icon(
                                    Icons.broken_image,
                                    color: Colors.white38,
                                    size: 72,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                    // Full-bleed video display (ContentType.video)
                    if (state.isLive &&
                        !state.isClear &&
                        state.contentType == ContentType.video &&
                        state.activeVideoPath.isNotEmpty)
                      Positioned.fill(
                        child: _buildVideoPlayer(state.activeVideoPath),
                      ),

                    // Live Content Render (Scriptures, Songs, Media, Countdowns, Logos)
                    if (state.isLive &&
                        !state.isClear &&
                        state.contentType != ContentType.photo &&
                        state.contentType != ContentType.video)
                      Positioned.fill(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 56,
                            vertical: 40,
                          ),
                          child: Center(
                            child: FittedBox(
                              fit: theme.fontScaleEnum == DisplayFontScale.max
                                  ? BoxFit.contain
                                  : BoxFit.scaleDown,
                              alignment: Alignment.center,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth:
                                      theme.fontScaleEnum ==
                                          DisplayFontScale.max
                                      ? 1680
                                      : 1480,
                                ),
                                child: AnimatedSwitcher(
                                  duration:
                                      DisplayThemeRenderer.getTransitionDuration(
                                        theme,
                                      ),
                                  transitionBuilder: (child, animation) =>
                                      DisplayThemeRenderer.buildTransition(
                                        child: child,
                                        animation: animation,
                                        transitionType: theme.transitionType,
                                      ),
                                  child: _buildActiveContent(
                                    state: state,
                                    theme: theme,
                                    calculatedHeaderSize: calculatedHeaderSize,
                                    calculatedSubSize: calculatedSubSize,
                                    calculatedBodySize: calculatedBodySize,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                    // 6. Live Alert Lower-Third Ticker Overlay (Marquee)
                    if (state.activeAlert != null &&
                        (state.isLive || state.activeAlert!.isLive))
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: TvAlertTicker(
                          key: ValueKey(
                            'alert_${state.activeAlert!.id}_${state.activeAlert!.createdAtEpochMs}',
                          ),
                          alert: state.activeAlert!,
                          onCompleted: _sendDismissAlert,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActiveContent({
    required DisplayState state,
    required DisplayThemeConfig theme,
    required double calculatedHeaderSize,
    required double calculatedSubSize,
    required double calculatedBodySize,
  }) {
    // 1. Scripture Render
    if (state.contentType == ContentType.scripture &&
        state.activeScripture != null) {
      return TvScriptureRender(
        key: ValueKey(
          'scripture_${state.activeScripture!.reference}_${state.activeScripture!.translation}',
        ),
        state: state,
        calculatedHeaderSize: calculatedHeaderSize,
        calculatedSubSize: calculatedSubSize,
        calculatedBodySize: calculatedBodySize,
      );
    }

    // 2. Song Lyrics Render
    if (state.contentType == ContentType.song &&
        state.activeSongSlide != null) {
      return TvSongRender(
        key: ValueKey(
          'song_${state.activeSongSlide!.songId}_${state.activeSongSlide!.slideIndex}',
        ),
        state: state,
        calculatedHeaderSize: calculatedHeaderSize,
        calculatedSubSize: calculatedSubSize,
        calculatedBodySize: calculatedBodySize,
      );
    }

    // 3. Media / Announcements Render
    if (state.contentType == ContentType.media && state.activeMedia != null) {
      return TvMediaRender(
        key: ValueKey('media_${state.activeMedia!.id}'),
        state: state,
        calculatedHeaderSize: calculatedHeaderSize,
        calculatedBodySize: calculatedBodySize,
      );
    }

    // 4. Live Countdown Render
    if (state.contentType == ContentType.countdown &&
        state.activeCountdown != null) {
      return TvCountdownRender(
        key: ValueKey(
          'countdown_${state.activeCountdown!.id}_${state.activeCountdown!.style}',
        ),
        state: state,
        calculatedHeaderSize: calculatedHeaderSize,
        calculatedBodySize: calculatedBodySize,
      );
    }

    // 5. Church Splash Render
    if (state.contentType == ContentType.splash &&
        !((state.churchSplash.template == 'photo' ||
                state.churchSplash.template == 'blank') &&
            state.churchSplash.hasPhoto)) {
      return KeyedSubtree(
        key: ValueKey(
          'splash_${state.churchSplash.id}_${state.churchSplash.template}',
        ),
        child: ChurchSplashView(
          logo: state.churchSplash,
          fontFamily: theme.fontFamily,
          nameFontSize: calculatedHeaderSize,
          taglineFontSize: calculatedSubSize,
        ),
      );
    }

    return const SizedBox.shrink(key: ValueKey('empty_content'));
  }
}
