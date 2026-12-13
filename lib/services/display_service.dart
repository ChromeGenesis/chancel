import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';

import '../widgets/glass/glass_snackbar.dart';
import 'logger.dart';

/// Stable identity for a [Display] on every platform.
///
/// `screen_retriever_linux` reports an EMPTY `id` for every monitor:
/// `monitor_to_flvalue()` in screen_retriever_linux_plugin.cc does
/// `fl_value_set_string_take(value, "id", fl_value_new_string(""))`. Every
/// id-based comparison therefore collapses all monitors into one on Linux —
/// the UI labels each screen "Console" and the projector thinks the selected
/// screen IS the primary, so it silently refuses to open on the second
/// screen. Windows/macOS report real ids and are unaffected.
///
/// Fall back to desktop geometry (position + size), which is unique per
/// physical output. Mirrored monitors share geometry and so share an
/// identity — correct, they cover the same pixels.
String displayIdentity(Display display) {
  if (display.id.isNotEmpty) return display.id;
  final pos = display.visiblePosition;
  return 'geom:${pos?.dx.toInt() ?? 0},${pos?.dy.toInt() ?? 0}'
      '|${display.size.width.toInt()}x${display.size.height.toInt()}';
}

/// Returns all multi-window engines except the caller's own window (i.e. the
/// projector sub-windows when called from the operator, or the operator window
/// when called from a projector). Shared by [DisplayService] and
/// DisplaySyncService so the operator↔projector window plumbing — the most
/// concurrency-sensitive code in the app — lives in exactly one place.
///
/// Results are cached for a short TTL because this runs on every sync
/// broadcast/commit and each uncached call costs two platform-channel round
/// trips. The cache is invalidated explicitly on window create/close in
/// [DisplayService]; the TTL bounds staleness for close events that are not
/// observable from this layer (e.g. the projector closing itself).
List<WindowController>? _cachedOtherWindows;
DateTime? _cachedOtherWindowsAt;
String? _cachedSelfWindowId;
const Duration _kOtherWindowsCacheTtl = Duration(milliseconds: 1500);

void invalidateOtherWindowsCache() {
  _cachedOtherWindows = null;
  _cachedOtherWindowsAt = null;
}

Future<List<WindowController>> otherWindows() async {
  final now = DateTime.now();
  final cached = _cachedOtherWindows;
  final cachedAt = _cachedOtherWindowsAt;
  if (cached != null &&
      cachedAt != null &&
      now.difference(cachedAt) < _kOtherWindowsCacheTtl) {
    return cached;
  }
  // The caller's own window id is stable for the lifetime of the isolate.
  _cachedSelfWindowId ??= (await WindowController.fromCurrentEngine()).windowId;
  final selfId = _cachedSelfWindowId!;
  final windows = await WindowController.getAll();
  final result = windows.where((wc) => wc.windowId != selfId).toList();
  _cachedOtherWindows = result;
  _cachedOtherWindowsAt = now;
  return result;
}

/// Single Source of Truth (SSOT) service for dynamic display detection,
/// hardware monitor topology tracking, and projector window lifecycle.
class DisplayService extends ChangeNotifier with ScreenListener {
  static final DisplayService instance = DisplayService._internal();
  DisplayService._internal();

  List<Display> _displays = [];
  Display? _primaryDisplay;
  Display? _selectedDisplay;
  Rect? _customCoordinates;
  bool _isProjectorOpen = false;
  bool _isLaunching = false;
  bool _isInitialized = false;

  /// X11 hot-plug mitigation: the first projection attempt after plugging
  /// in a monitor can race the X server's monitor re-probe (xrandr sees the
  /// output a beat before GTK/screen_retriever's geometry updates). One
  /// re-scan a beat later recovers without the operator retrying.
  Timer? _rescanDebounce;
  static const int _linuxRefreshAttempts = 3;
  static const Duration _linuxRefreshSettle = Duration(milliseconds: 400);

  List<Display> get displays => List.unmodifiable(_displays);
  Display? get primaryDisplay => _primaryDisplay;
  Display? get selectedDisplay => _selectedDisplay;
  Rect? get customCoordinates => _customCoordinates;
  bool get hasCustomCoordinates => _customCoordinates != null;
  bool get isMultiScreen => _displays.length > 1;
  bool get isProjectorActive => _isProjectorOpen;

  Future<void> init() async {
    if (_isInitialized) return;
    _isInitialized = true;
    try {
      screenRetriever.addListener(this);
    } catch (e) {
      Logger.error(
        'DisplayService: Failed to add screenRetriever listener: $e',
      );
    }
    // Startup is not a hot-plug: nothing was just attached, so the stable
    // topology scan would add its fixed 400 ms settle wait to the splash for
    // no benefit. Hot-plug paths keep the stable scan.
    await refreshDisplays(waitForStable: false);
  }

  @override
  void dispose() {
    _rescanDebounce?.cancel();
    try {
      screenRetriever.removeListener(this);
    } catch (_) {}
    super.dispose();
  }

  @override
  void onScreenEvent(String eventName) {
    Logger.info('DisplayService: Hardware display event received: $eventName');
    refreshDisplays();
    // X11/GNOME fires the hot-plug event BEFORE the monitor geometry has
    // settled (and often twice — connect + mode-set). Debounced re-scan so
    // the UI list reflects the final state, not the in-flight one.
    _rescanDebounce?.cancel();
    _rescanDebounce = Timer(const Duration(milliseconds: 600), () {
      refreshDisplays();
    });
  }

  /// Scans active displays and reconciles the target selection and projector state.
  ///
  /// On Linux/X11 this runs up to [_linuxRefreshAttempts] scans until the
  /// display count stabilizes (see [_waitForStableDisplays]): a monitor
  /// plugged in moments earlier is often still being re-probed by the X
  /// server, so a single scan can miss it — the #1 "my projector screen
  /// disappeared" report on Ubuntu.
  Future<void> refreshDisplays({bool waitForStable = true}) async {
    try {
      final all = Platform.isLinux && waitForStable
          ? await _waitForStableDisplays()
          : await screenRetriever.getAllDisplays();
      Display? primary;
      try {
        primary = await screenRetriever.getPrimaryDisplay();
      } catch (_) {
        if (all.isNotEmpty) primary = all.first;
      }

      _displays = all;
      _primaryDisplay = primary;

      // Auto-reconcile selected display (identity, not raw id — Linux
      // reports an empty id for every monitor; see displayIdentity).
      if (_displays.isEmpty) {
        _selectedDisplay = null;
      } else {
        final previousSelectedKey = _selectedDisplay == null
            ? null
            : displayIdentity(_selectedDisplay!);
        Display? matchingSelection;
        if (previousSelectedKey != null) {
          for (final d in _displays) {
            if (displayIdentity(d) == previousSelectedKey) {
              matchingSelection = d;
              break;
            }
          }
        }

        if (matchingSelection == null) {
          // If the previous target monitor was disconnected, auto-select the secondary
          // external monitor if present, or fallback to the only screen.
          final primaryKey = _primaryDisplay == null
              ? null
              : displayIdentity(_primaryDisplay!);
          final secondary = _displays.firstWhere(
            (d) => primaryKey == null || displayIdentity(d) != primaryKey,
            orElse: () => _displays.first,
          );
          _selectedDisplay = secondary;

          // If projector was actively running on the disconnected display, close it
          if (_isProjectorOpen &&
              _displays.length <= 1 &&
              !hasCustomCoordinates) {
            await closeProjector();
          }
        } else {
          // Re-point at the freshly scanned instance so its geometry is current.
          _selectedDisplay = matchingSelection;
        }
      }

      await checkProjectorActive();
      notifyListeners();
    } catch (e) {
      Logger.error('DisplayService: Error scanning displays: $e');
    }
  }

  /// X11 monitor re-probe recovery: scan up to [_linuxRefreshAttempts]
  /// times with a short settle gap until the display count is stable across
  /// two consecutive scans. Bounded (~1s worst case), so the projector
  /// toggle never hangs; stops immediately when stable.
  Future<List<Display>> _waitForStableDisplays() async {
    var previous = await screenRetriever.getAllDisplays();
    for (var attempt = 1; attempt < _linuxRefreshAttempts; attempt++) {
      await Future.delayed(_linuxRefreshSettle);
      final next = await screenRetriever.getAllDisplays();
      if (next.length == previous.length && _sameTopology(previous, next)) {
        return next;
      }
      previous = next;
    }
    return previous;
  }

  /// Order-independent display-set comparison (ids + geometry), used to
  /// decide whether two consecutive X11 scans agree.
  bool _sameTopology(List<Display> a, List<Display> b) {
    if (a.length != b.length) return false;
    String key(Display d) =>
        '${displayIdentity(d)}'
        '|${d.size.width}x${d.size.height}'
        '|${d.visiblePosition?.dx ?? 0},${d.visiblePosition?.dy ?? 0}';
    final aKeys = a.map(key).toSet();
    return b.every((d) => aKeys.contains(key(d)));
  }

  void selectDisplay(Display display) {
    _selectedDisplay = display;
    _customCoordinates = null;
    notifyListeners();
    unawaited(repositionProjector());
  }

  void setCustomCoordinates(Rect bounds) {
    _customCoordinates = bounds;
    notifyListeners();
  }

  void clearCustomCoordinates() {
    _customCoordinates = null;
    notifyListeners();
  }

  /// X/Y/W/H the projector window should occupy: custom operator-drawn
  /// coordinates when set, else the target display's visible geometry
  /// (1920×1080 fallback when no display is known).
  ({double x, double y, double w, double h}) get _targetBounds {
    final target =
        _selectedDisplay ?? (_displays.isNotEmpty ? _displays.first : null);
    return (
      x: _customCoordinates?.left ?? (target?.visiblePosition?.dx ?? 0.0),
      y: _customCoordinates?.top ?? (target?.visiblePosition?.dy ?? 0.0),
      w: _customCoordinates?.width ?? (target?.size.width ?? 1920.0),
      h: _customCoordinates?.height ?? (target?.size.height ?? 1080.0),
    );
  }

  bool get _isExternalTarget =>
      _selectedDisplay != null &&
      _primaryDisplay != null &&
      displayIdentity(_selectedDisplay!) != displayIdentity(_primaryDisplay!);

  /// Queries the platform window manager for projector subwindow visibility.
  Future<bool> checkProjectorActive() async {
    try {
      final others = await otherWindows();
      if (others.isNotEmpty) {
        for (final wc in others) {
          if (await wc.isVisible()) {
            _isProjectorOpen = true;
            return true;
          }
        }
      }
    } catch (_) {}
    _isProjectorOpen = false;
    return false;
  }

  /// Toggles the projector output window.
  /// If [showChooseDialogOnSingleScreen] is true and only 1 screen is detected,
  /// returns false so the caller can present the Choose Screen dialog.
  Future<bool> toggleProjector({BuildContext? context}) async {
    if (_isLaunching) return _isProjectorOpen;
    _isLaunching = true;

    try {
      await refreshDisplays();

      // Check if subwindow already exists
      for (final wc in await otherWindows()) {
        final isCurrentlyVisible = await wc.isVisible();
        if (isCurrentlyVisible) {
          await wc.hide();
          _isProjectorOpen = false;
          notifyListeners();
          if (context != null && context.mounted) {
            GlassSnackbar.show(
              context,
              type: SnackType.info,
              title: 'Projector Window Hidden',
              message: 'Hidden external projection output.',
            );
          }
          return false;
        } else {
          // Relocate to current target display before showing
          await _positionSubWindow(wc);
          await wc.show();
          _isProjectorOpen = true;
          notifyListeners();
          if (context != null && context.mounted) {
            GlassSnackbar.show(
              context,
              type: SnackType.success,
              title: 'Projector Window Restored',
              message:
                  'Live output active on ${_selectedDisplay?.name ?? "external display"}.',
            );
          }
          return true;
        }
      }

      // Check target display validity
      if (!_isExternalTarget && !hasCustomCoordinates) {
        // Single display / same display as operator: Caller will show ChooseScreenDialog
        return false;
      }

      final target =
          _selectedDisplay ?? (_displays.isNotEmpty ? _displays.first : null);
      final bounds = _targetBounds;

      final window = await WindowController.create(
        WindowConfiguration(
          // The sub-window gets its own Flutter engine and FlOpenGLManager.
          // On Linux its platform GL context frequently fails to become
          // current (Mesa/X11; also NVIDIA/Wayland), leaving the projector
          // black — see the Linux plugin's multi_window_manager.cc. Projector
          // output runs on the software renderer there instead; the operator
          // window keeps the GPU renderer.
          renderer: Platform.isLinux ? 'software' : null,
          arguments: json.encode({
            'route': '/tv',
            'isTv': true,
            'autoFullscreen': _isExternalTarget,
            'targetDisplayId': target?.id,
            'targetX': bounds.x,
            'targetY': bounds.y,
            'targetWidth': bounds.w,
            'targetHeight': bounds.h,
          }),
        ),
      );

      await window.show();
      invalidateOtherWindowsCache(); // window topology changed
      _isProjectorOpen = true;
      notifyListeners();

      if (context != null && context.mounted) {
        GlassSnackbar.show(
          context,
          type: SnackType.success,
          title: 'Projector Window Active',
          message: 'Output projected to ${target?.name ?? "external display"}.',
        );
      }
      return true;
    } catch (e) {
      Logger.error('DisplayService: Error launching projector: $e');
      if (context != null && context.mounted) {
        GlassSnackbar.show(
          context,
          type: SnackType.error,
          title: 'Projection Error',
          message: 'Failed to launch display window: $e',
        );
      }
      return false;
    } finally {
      _isLaunching = false;
    }
  }

  Future<void> _positionSubWindow(WindowController wc) async {
    final bounds = _targetBounds;
    try {
      await wc.setBounds(Rect.fromLTWH(bounds.x, bounds.y, bounds.w, bounds.h));
      // Same Mutter race as TV init: move must commit before fullscreen.
      // On GNOME/X11 the 400 ms window can still lose the race under load
      // (fullscreen lands on the primary). Wait, fullscreen, then VERIFY
      // the window actually sits on the target display and re-assert once
      // if it drifted — self-healing instead of a blind fixed sleep.
      await Future.delayed(const Duration(milliseconds: 400));
      if (_isExternalTarget) {
        await wc.setFullScreen(true);
        if (Platform.isLinux) {
          // Self-heal the Mutter race: re-scan once and, if the target
          // display's resolved geometry no longer matches the bounds we
          // placed at (the compositor re-arranged monitors under us),
          // re-place and re-fullscreen with the fresh numbers.
          await Future.delayed(const Duration(milliseconds: 250));
          final recheck = _targetBounds;
          if ((recheck.x - bounds.x).abs() > 1 ||
              (recheck.y - bounds.y).abs() > 1 ||
              (recheck.w - bounds.w).abs() > 1 ||
              (recheck.h - bounds.h).abs() > 1) {
            Logger.warning(
              'DisplayService: Display geometry shifted after fullscreen '
              '(GNOME mode-set race) — re-asserting placement.',
            );
            await refreshDisplays();
            final fresh = _targetBounds;
            await wc.setBounds(
              Rect.fromLTWH(fresh.x, fresh.y, fresh.w, fresh.h),
            );
            await Future.delayed(const Duration(milliseconds: 400));
            await wc.setFullScreen(true);
          }
        }
      } else {
        // Internal/custom target: never leave the projector window fullscreen
        // over the operator console.
        await wc.setFullScreen(false);
      }
    } catch (e) {
      Logger.warning('DisplayService: projector placement failed: $e');
    }
  }

  /// Re-positions an already-open projector after the target display or custom
  /// bounds change, without hiding it mid-service.
  Future<void> repositionProjector() async {
    if (!_isProjectorOpen) return;
    try {
      for (final wc in await otherWindows()) {
        if (await wc.isVisible()) {
          await _positionSubWindow(wc);
          await wc.show();
        }
      }
    } catch (e) {
      Logger.error('DisplayService: could not reposition projector: $e');
    }
  }

  Future<void> closeProjector() async {
    if (!_isProjectorOpen) return;
    try {
      for (final wc in await otherWindows()) {
        try {
          await wc.invokeMethod('video_stop');
        } catch (_) {}
        await wc.hide();
      }
      invalidateOtherWindowsCache(); // window visibility changed
      _isProjectorOpen = false;
      notifyListeners();
    } catch (e) {
      Logger.error('DisplayService: Error closing projector: $e');
    }
  }
}
