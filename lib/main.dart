import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:media_kit/media_kit.dart';
import 'package:window_manager/window_manager.dart';
import 'screens/app_init_screen.dart';
import 'screens/operator_screen.dart';
import 'screens/tv/tv_display_screen.dart';
import 'services/backup_service.dart';
import 'services/display_sync.dart';
import 'services/logger.dart';
import 'services/settings_service.dart';
import 'services/single_instance_guard.dart';
import 'services/theme_service.dart';

Map<String, dynamic> _decodeWindowArgs(String raw) {
  try {
    return json.decode(raw) as Map<String, dynamic>;
  } catch (e) {
    Logger.warning('Malformed multi-window arguments: $e');
    return {};
  }
}

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  // All six brand font families ship as bundled assets (assets/google_fonts/,
  // see pubspec) — resolve them from the asset manifest and never over HTTP.
  // Deterministic startup, and an offline church still gets the real fonts.
  GoogleFonts.config.allowRuntimeFetching = false;

  // 1. Multi-window detection via desktop_multi_window
  WindowController? windowController;
  try {
    windowController = await WindowController.fromCurrentEngine();
  } catch (_) {}

  Map<String, dynamic> windowArguments = {};
  if (windowController != null && windowController.arguments.isNotEmpty) {
    windowArguments = _decodeWindowArgs(windowController.arguments);
  }

  // Support CLI / legacy multi_window args
  if (windowArguments.isEmpty && args.isNotEmpty && args[0] == 'multi_window') {
    if (args.length > 2 && args[2].isNotEmpty) {
      windowArguments = _decodeWindowArgs(args[2]);
    }
  }

  // A window is a sub-window ONLY if it is spawned with multi_window args, or has isTv / /tv arguments
  final isSubWindow =
      (args.isNotEmpty && args[0] == 'multi_window') ||
      windowArguments['isTv'] == true ||
      windowArguments['route'] == '/tv';

  if (isSubWindow) {
    runApp(
      ChancelTvApp(
        windowController: windowController,
        arguments: windowArguments,
      ),
    );
    return;
  }

  // Single-instance guard (main window only): two processes sharing one
  // app-data dir corrupt worship_songs.db via stamp ping-pong + concurrent
  // startup writes. Runs before any engine touches SQLite.
  if (!await SingleInstanceGuard.acquire()) {
    runApp(const _AlreadyRunningApp());
    return;
  }

  // 2. Initialize WindowManager for Main Window ONLY
  // (Calling this in subwindow engines corrupts window_manager's native HWND hook)
  //
  // This must run BEFORE AppThemeService is constructed. window_manager's
  // macOS implementation captures the NSWindow in ensureInitialized() and
  // then force-unwraps it on every access; AppThemeService's constructor
  // calls _loadTheme(), which syncs the window appearance. Calling
  // setBrightness while that window is still nil traps natively with
  // EXC_BAD_INSTRUCTION — it is not a Dart exception, so the surrounding
  // try/catch cannot contain it and the app dies before the first frame.
  try {
    await windowManager.ensureInitialized();
  } catch (e) {
    Logger.error('windowManager init error: $e');
  }

  // Main window services initialization. Only the fast, UI-shaping services
  // (theme + settings) block here — heavy engines (AppDatabase, DisplayService)
  // initialize inside AppInitScreen so the branded loading screen renders
  // instead of a blank white first frame.
  //
  // A staged restore MUST land before SharedPreferences and the databases
  // open; otherwise the current session would read the old data and then
  // overwrite the restored files on exit.
  await BackupService.instance.applyPendingRestore();
  await Future.wait([
    AppThemeService.instance.init(),
    SettingsService.instance.init(),
  ]);

  // 3. Main window serves the current display state to sub-windows. The TV
  // window polls this over the multi-window IPC channel as its reliable sync
  // path (its engine doesn't register app plugins, so it can't read
  // SharedPreferences, and this also recovers any broadcast that raced the
  // TV handler's registration).
  if (windowController != null) {
    try {
      await windowController.setWindowMethodHandler((call) async {
        switch (call.method) {
          case 'get_display_generation':
            // Cheap integer probe so sub-windows can skip the full-state
            // JSON round-trip entirely when nothing changed.
            return DisplaySyncService.instance.stateGeneration;
          case 'get_display_state':
            // liveState — never the rehearsal preview.
            // Return generation counter alongside state so sub-windows can
            // skip expensive JSON comparison when nothing changed.
            // Reuses the envelope encoded for the broadcast — no third
            // serialization of the full interlinear payload on this isolate.
            return DisplaySyncService.instance.stateEnvelope;
          // The projector window routes its Ctrl+/Ctrl− zoom commands here;
          // the main window owns the state and broadcasts it back, so every
          // window (monitor included) stays in lockstep.
          case 'set_image_zoom':
            final args = call.arguments as Map<dynamic, dynamic>? ?? const {};
            final delta = (args['delta'] as num?)?.toDouble() ?? 0.0;
            DisplaySyncService.instance.zoomImage(delta);
            return null;
          case 'reset_image_zoom':
            DisplaySyncService.instance.resetImageZoom();
            return null;
          // Projector reports playback progress back to operator console
          case 'report_video_status':
            final args = call.arguments as Map<dynamic, dynamic>? ?? const {};
            final pos = (args['positionMs'] as num?)?.toInt() ?? 0;
            final dur = (args['durationMs'] as num?)?.toInt() ?? 0;
            final isPlaying = args['isPlaying'] as bool?;
            DisplaySyncService.instance.updateVideoProgress(
              pos,
              dur,
              isPlaying: isPlaying,
            );
            return null;
          // Projector keyboard shortcuts (Space, Left/Right, R) routed here
          case 'projector_video_toggle':
            DisplaySyncService.instance.toggleVideoPlay();
            return null;
          case 'projector_video_seek_relative':
            final args = call.arguments as Map<dynamic, dynamic>? ?? const {};
            final deltaMs = (args['deltaMs'] as num?)?.toInt() ?? 0;
            // Read from the progress notifier — DisplayState.videoPositionMs
            // only moves on explicit seeks now, not on 4 Hz ticks.
            final progress = DisplaySyncService.instance.videoProgress.value;
            final target = (progress.positionMs + deltaMs).clamp(
              0,
              progress.durationMs > 0 ? progress.durationMs : 9999999,
            );
            DisplaySyncService.instance.seekVideo(
              Duration(milliseconds: target),
            );
            return null;
          case 'projector_video_restart':
            DisplaySyncService.instance.restartVideo();
            return null;
          case 'dismiss_alert':
            DisplaySyncService.instance.dismissAlert();
            return null;
        }
        return null;
      });
    } catch (e) {
      Logger.error('Main window state handler setup error: $e');
    }
  }

  // 4. Primary Operator Window Setup (Main window engine only)
  try {
    const windowOptions = WindowOptions(
      size: Size(1380, 860),
      minimumSize: Size(1040, 680),
      center: true,
      backgroundColor: Colors.transparent,
      skipTaskbar: false,
      title: 'Chancel Live',
    );

    windowManager.waitUntilReadyToShow(windowOptions, () async {
      try {
        await windowManager.setBrightness(
          AppThemeService.instance.resolvedBrightness,
        );
      } catch (_) {}
      await windowManager.show();
      // Intercept the close event so onWindowClose() runs DisplayService teardown before exit
      await windowManager.setPreventClose(true);
      // Fill the screen on startup instead of floating centered.
      // In release builds, invoke maximize and ensure it is executed once frame stabilizes.
      await windowManager.maximize();
      await windowManager.focus();
    });
  } catch (e) {
    Logger.error('windowManager options error: $e');
  }

  runApp(const ChancelApp());
}

class ChancelApp extends StatefulWidget {
  const ChancelApp({super.key});

  @override
  State<ChancelApp> createState() => _ChancelAppState();
}

class _ChancelAppState extends State<ChancelApp> {
  bool _isInitialized = false;

  void _onAppReady() {
    if (mounted) {
      setState(() => _isInitialized = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppThemeService.instance,
      builder: (context, _) {
        return MaterialApp(
          title: 'Chancel Live',
          debugShowCheckedModeBanner: false,
          scrollBehavior: const SmoothDesktopScrollBehavior(),
          themeMode: AppThemeService.instance.themeMode,
          theme: AppThemeService.lightTheme,
          darkTheme: AppThemeService.darkTheme,
          home: _isInitialized
              ? const OperatorScreen()
              : AppInitScreen(onReady: _onAppReady),
        );
      },
    );
  }
}

class SmoothDesktopScrollPhysics extends ScrollPhysics {
  const SmoothDesktopScrollPhysics({super.parent});

  @override
  SmoothDesktopScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return SmoothDesktopScrollPhysics(parent: buildParent(ancestor));
  }

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    return parent?.applyPhysicsToUserOffset(position, offset) ?? offset;
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final tolerance = toleranceFor(position);
    if (position.outOfRange) {
      return BouncingScrollSimulation(
        spring: spring,
        position: position.pixels,
        velocity: velocity.clamp(-600.0, 600.0),
        leadingExtent: position.minScrollExtent,
        trailingExtent: position.maxScrollExtent,
        tolerance: tolerance,
      );
    }
    if (velocity.abs() < tolerance.velocity) {
      return null;
    }
    // Clamp excessive Windows trackpad fling velocity to provide smooth deceleration without snapping to edges
    final clampedVelocity = velocity.clamp(-1400.0, 1400.0);
    return ClampingScrollSimulation(
      position: position.pixels,
      velocity: clampedVelocity,
      friction: 0.015,
      tolerance: tolerance,
    );
  }
}

class SmoothDesktopScrollBehavior extends MaterialScrollBehavior {
  const SmoothDesktopScrollBehavior();

  /// Const: the old getter allocated a fresh 4-element Set on every read —
  /// once per ScrollConfiguration resolution per scrollable per rebuild.
  static const Set<PointerDeviceKind> _dragDevices = {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };

  @override
  Set<PointerDeviceKind> get dragDevices => _dragDevices;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const SmoothDesktopScrollPhysics(parent: ClampingScrollPhysics());
  }
}

class ChancelTvApp extends StatelessWidget {
  final WindowController? windowController;
  final Map<String, dynamic> arguments;

  const ChancelTvApp({
    super.key,
    this.windowController,
    required this.arguments,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Chancel TV Display',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const SmoothDesktopScrollBehavior(),
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
      ),
      home: TvDisplayScreen(
        windowId: windowController?.windowId,
        arguments: arguments,
      ),
    );
  }
}

/// Shown when a second main-window instance launches while one is already
/// running. Quits instead of booting so two processes never share SQLite.
class _AlreadyRunningApp extends StatelessWidget {
  const _AlreadyRunningApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Chancel Live',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.info_outline, color: Colors.amber, size: 40),
              const SizedBox(height: 16),
              const Text(
                'Chancel Live is already running.',
                style: TextStyle(color: Colors.white, fontSize: 18),
              ),
              const SizedBox(height: 8),
              const Text(
                'Only one copy can run at a time. Check your taskbar.',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () => exit(0),
                child: const Text('Quit'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
