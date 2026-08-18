import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../models/models.dart';
import '../services/display_sync.dart';
import '../services/display_theme_renderer.dart';
import '../services/logger.dart';
import '../widgets/church_logo_view.dart';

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
    _syncPollTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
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

  Future<void> _sendVideoProgress(int posMs, int durMs, bool playing) async {
    try {
      final current = await WindowController.fromCurrentEngine();
      final windows = await WindowController.getAll();
      for (final wc in windows) {
        if (wc.windowId == current.windowId) continue;
        try {
          await wc.invokeMethod('report_video_status', {
            'positionMs': posMs,
            'durationMs': durMs,
            'isPlaying': playing,
          });
          break;
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// Pulls the current display state from the main operator window over the
  /// multi-window IPC channel. This is the reliable sync path: the sub-window
  /// engine doesn't register app plugins, so the SharedPreferences-based
  /// fallback can't work here, and the push broadcast can race this window's
  /// handler registration at startup.
  Future<void> _pollMainWindowState() async {
    try {
      final current = await WindowController.fromCurrentEngine();
      final windows = await WindowController.getAll();
      for (final wc in windows) {
        if (wc.windowId == current.windowId) continue;
        try {
          final stateJson = await wc.invokeMethod<String>('get_display_state');
          if (stateJson == null || stateJson.isEmpty) continue;
          final parsed = DisplayState.fromJson(json.decode(stateJson));
          if (json.encode(_displaySync.state.toJson()) != stateJson) {
            _displaySync.updateFromBroadcast(parsed);
            if (mounted) setState(() {});
          }
          // First window that answered is the main operator app.
          break;
        } catch (e) {
          // A stale/ghost window entry (e.g. a closed projector relaunched)
          // must not block sync — try the next window.
          continue;
        }
      }
    } catch (e) {
      // Main window handler may not be registered yet — retry next tick.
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
      if (widget.arguments != null && widget.arguments!['targetX'] != null) {
        final x = (widget.arguments!['targetX'] as num).toDouble();
        final y = (widget.arguments!['targetY'] as num).toDouble();
        final w =
            (widget.arguments!['targetWidth'] as num?)?.toDouble() ?? 1920;
        final h =
            (widget.arguments!['targetHeight'] as num?)?.toDouble() ?? 1080;
        await current.setBounds(Rect.fromLTWH(x, y, w, h));
      }
      await current.setFullScreen(true);
      if (mounted) setState(() => _isFullscreen = true);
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
            _displaySync.updateFromBroadcast(newState);
            if (mounted) setState(() {});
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
  void dispose() {
    _syncPollTimer?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _playSub?.cancel();
    _displaySync.removeListener(_onStateChange);
    _player.dispose();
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
    _playVideo(path);
    return Video(
      controller: _videoController,
      fit: BoxFit.cover,
      controls: NoVideoControls,
    );
  }

  void _onStateChange() {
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

  // ── Zoom via main window IPC ─────────────────────────────────────────────
  // The projector never changes zoom locally — it sends the command to the
  // main window, which owns the state and broadcasts it back to every window
  // so the operator console and projector stay in lockstep.

  Future<void> _sendZoomCommand(
    String method, {
    Map<String, dynamic>? args,
  }) async {
    try {
      final current = await WindowController.fromCurrentEngine();
      final windows = await WindowController.getAll();
      for (final wc in windows) {
        if (wc.windowId == current.windowId) continue;
        try {
          await wc.invokeMethod(method, args);
          break; // First non-self window is the main operator window
        } catch (_) {
          continue;
        }
      }
    } catch (e) {
      Logger.error('Zoom IPC error: $e');
    }
  }

  void _zoomIn() => _sendZoomCommand('set_image_zoom', args: {'delta': 0.1});
  void _zoomOut() => _sendZoomCommand('set_image_zoom', args: {'delta': -0.1});
  void _resetZoom() => _sendZoomCommand('reset_image_zoom');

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
            _sendZoomCommand('projector_video_toggle');
          }
        },
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
          if (_displaySync.state.contentType == ContentType.video) {
            _sendZoomCommand(
              'projector_video_seek_relative',
              args: {'deltaMs': -5000},
            );
          }
        },
        const SingleActivator(LogicalKeyboardKey.arrowRight): () {
          if (_displaySync.state.contentType == ContentType.video) {
            _sendZoomCommand(
              'projector_video_seek_relative',
              args: {'deltaMs': 5000},
            );
          }
        },
        const SingleActivator(LogicalKeyboardKey.keyR): () {
          if (_displaySync.state.contentType == ContentType.video) {
            _sendZoomCommand('projector_video_restart');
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
                        state.contentType == ContentType.logo &&
                        (state.churchLogo.template == 'photo' ||
                            state.churchLogo.template == 'blank') &&
                        state.churchLogo.hasPhoto)
                      Positioned.fill(
                        child: ChurchLogoView(
                          logo: state.churchLogo,
                          fontFamily: theme.fontFamily,
                          nameFontSize: calculatedHeaderSize,
                          taglineFontSize: calculatedSubSize,
                          fullscreenPhoto: true,
                          zoom: state.imageZoom,
                        ),
                      ),

                    // Fullscreen Floating Control Button
                    Positioned(
                      top: 8,
                      right: 8,
                      child: AnimatedOpacity(
                        opacity: _showControls ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          clipBehavior: Clip.antiAlias,
                          child: IconButton(
                            tooltip: _isFullscreen
                                ? 'Exit Fullscreen (Esc / F11)'
                                : 'Fullscreen (F11)',
                            onPressed: _toggleFullscreen,
                            icon: Icon(
                              _isFullscreen
                                  ? Icons.fullscreen_exit
                                  : Icons.fullscreen,
                              color: Colors.white70,
                            ),
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.black54,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: const BorderSide(color: Colors.white12),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Standby Subtle Watermark
                    if (!state.isLive || state.isClear)
                      Center(
                        child: Opacity(
                          opacity: 0.12,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.auto_awesome,
                                size: 72,
                                color: Colors.amber,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'RHEMA SANCTUARY',
                                style: GoogleFonts.outfit(
                                  fontSize: 20,
                                  letterSpacing: 6,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    // Full-bleed photo display (ContentType.photo)
                    if (state.isLive &&
                        !state.isClear &&
                        state.contentType == ContentType.photo &&
                        state.activePhotoPath.isNotEmpty)
                      Positioned.fill(
                        child: Transform.scale(
                          scale: state.imageZoom,
                          child: Image.file(
                            File(state.activePhotoPath),
                            fit: BoxFit.cover,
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

                    // Full-bleed video display (ContentType.video)
                    if (state.isLive &&
                        !state.isClear &&
                        state.contentType == ContentType.video &&
                        state.activeVideoPath.isNotEmpty)
                      Positioned.fill(
                        child: _buildVideoPlayer(state.activeVideoPath),
                      ),

                    // Live Content Render (text-based content only)
                    if (state.isLive &&
                        !state.isClear &&
                        state.contentType != ContentType.photo &&
                        state.contentType != ContentType.video)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 64,
                          vertical: 48,
                        ),
                        child: Center(
                          // FittedBox(scaleDown) shrinks the content as a unit
                          // when the window is too small for it (e.g. a
                          // windowed debug run), instead of overflowing. It
                          // never upscales, so the designed sizing on a real
                          // 1080p display is untouched.
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1400),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  // 1. Scripture Render
                                  if (state.contentType ==
                                          ContentType.scripture &&
                                      state.activeScripture != null) ...[
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.baseline,
                                      textBaseline: TextBaseline.alphabetic,
                                      children: [
                                        Text(
                                          state.activeScripture!.reference,
                                          textAlign: TextAlign.center,
                                          style: DisplayThemeRenderer.getTextStyle(
                                            fontSize: calculatedHeaderSize,
                                            fontWeight: FontWeight.bold,
                                            color:
                                                DisplayThemeRenderer.getHeaderColor(
                                                  state,
                                                ),
                                            fontFamily: theme.fontFamily,
                                            lineHeight: 1.1,
                                          ),
                                        ),
                                        if (theme.showTranslation) ...[
                                          const SizedBox(width: 14),
                                          Text(
                                            state.activeScripture!.translation
                                                .toUpperCase(),
                                            style: DisplayThemeRenderer.getTextStyle(
                                              fontSize: calculatedSubSize,
                                              fontWeight: FontWeight.bold,
                                              color:
                                                  DisplayThemeRenderer.getHeaderColor(
                                                    state,
                                                  ).withAlpha(200),
                                              fontFamily: theme.fontFamily,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 28),
                                    Text(
                                      state.activeScripture!.text,
                                      textAlign: TextAlign.center,
                                      style: DisplayThemeRenderer.getTextStyle(
                                        fontSize: calculatedBodySize,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                        fontFamily: theme.fontFamily,
                                        lineHeight: 1.38,
                                      ),
                                    ),
                                  ],

                                  // 2. Song Lyrics Render
                                  if (state.contentType == ContentType.song &&
                                      state.activeSongSlide != null) ...[
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.music_note,
                                          color:
                                              DisplayThemeRenderer.getHeaderColor(
                                                state,
                                              ),
                                          size: 24,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          state.activeSongSlide!.sectionName
                                              .toUpperCase(),
                                          style: DisplayThemeRenderer.getTextStyle(
                                            fontSize: calculatedSubSize,
                                            fontWeight: FontWeight.w800,
                                            color:
                                                DisplayThemeRenderer.getHeaderColor(
                                                  state,
                                                ),
                                            fontFamily: theme.fontFamily,
                                          ),
                                        ),
                                        if (state.activeSongSlide!.totalSlides >
                                            1) ...[
                                          const SizedBox(width: 10),
                                          Text(
                                            '${state.activeSongSlide!.slideIndex + 1}/${state.activeSongSlide!.totalSlides}',
                                            style: GoogleFonts.firaCode(
                                              fontSize: calculatedSubSize * 0.8,
                                              color:
                                                  DisplayThemeRenderer.getHeaderColor(
                                                    state,
                                                  ).withAlpha(153),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 24),
                                    ...state.activeSongSlide!.lines.map(
                                      (line) => Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 4.0,
                                        ),
                                        child: Text(
                                          line,
                                          textAlign: TextAlign.center,
                                          style:
                                              DisplayThemeRenderer.getTextStyle(
                                                fontSize: calculatedBodySize,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.white,
                                                fontFamily: theme.fontFamily,
                                                lineHeight: 1.3,
                                              ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      '${state.activeSongSlide!.songTitle} • ${state.activeSongSlide!.songArtist}',
                                      style: GoogleFonts.outfit(
                                        fontSize: 15,
                                        letterSpacing: 2,
                                        color: Colors.white38,
                                      ),
                                    ),
                                  ],

                                  // 3. Media / Announcements Render
                                  if (state.contentType == ContentType.media &&
                                      state.activeMedia != null) ...[
                                    if (state.activeMedia!.titleText != null &&
                                        state
                                            .activeMedia!
                                            .titleText!
                                            .isNotEmpty)
                                      Text(
                                        state.activeMedia!.titleText!,
                                        textAlign: TextAlign.center,
                                        style: DisplayThemeRenderer.getTextStyle(
                                          fontSize: calculatedHeaderSize * 1.1,
                                          fontWeight: FontWeight.w900,
                                          color:
                                              DisplayThemeRenderer.getHeaderColor(
                                                state,
                                              ),
                                          fontFamily: theme.fontFamily,
                                        ),
                                      ),
                                    if (state.activeMedia!.subtitleText !=
                                            null &&
                                        state
                                            .activeMedia!
                                            .subtitleText!
                                            .isNotEmpty) ...[
                                      const SizedBox(height: 20),
                                      Text(
                                        state.activeMedia!.subtitleText!,
                                        textAlign: TextAlign.center,
                                        style:
                                            DisplayThemeRenderer.getTextStyle(
                                              fontSize:
                                                  calculatedBodySize * 0.9,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.white,
                                              fontFamily: theme.fontFamily,
                                            ),
                                      ),
                                    ],
                                  ],

                                  // 4. Church Logo Render (photo templates
                                  // render full-bleed above; the rest stay
                                  // centered in the capped column)
                                  if (state.contentType == ContentType.logo &&
                                      !((state.churchLogo.template == 'photo' ||
                                              state.churchLogo.template ==
                                                  'blank') &&
                                          state.churchLogo.hasPhoto)) ...[
                                    ChurchLogoView(
                                      logo: state.churchLogo,
                                      fontFamily: theme.fontFamily,
                                      nameFontSize: calculatedHeaderSize,
                                      taglineFontSize: calculatedSubSize,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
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
}
