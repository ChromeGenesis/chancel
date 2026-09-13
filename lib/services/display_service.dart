import 'dart:convert';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';

import '../widgets/glass/glass_snackbar.dart';
import 'logger.dart';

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
    await refreshDisplays();
  }

  @override
  void dispose() {
    try {
      screenRetriever.removeListener(this);
    } catch (_) {}
    super.dispose();
  }

  @override
  void onScreenEvent(String eventName) {
    Logger.info('DisplayService: Hardware display event received: $eventName');
    refreshDisplays();
  }

  /// Scans active displays and reconciles the target selection and projector state.
  Future<void> refreshDisplays() async {
    try {
      final all = await screenRetriever.getAllDisplays();
      Display? primary;
      try {
        primary = await screenRetriever.getPrimaryDisplay();
      } catch (_) {
        if (all.isNotEmpty) primary = all.first;
      }

      _displays = all;
      _primaryDisplay = primary;

      // Auto-reconcile selected display
      if (_displays.isEmpty) {
        _selectedDisplay = null;
      } else {
        final previousSelectedId = _selectedDisplay?.id;
        final currentSelectionMatches = _displays.any(
          (d) => d.id == previousSelectedId,
        );

        if (!currentSelectionMatches) {
          // If the previous target monitor was disconnected, auto-select the secondary
          // external monitor if present, or fallback to the only screen.
          final secondary = _displays.firstWhere(
            (d) => d.id != _primaryDisplay?.id,
            orElse: () => _displays.first,
          );
          _selectedDisplay = secondary;

          // If projector was actively running on the disconnected display, close it
          if (_isProjectorOpen &&
              _displays.length <= 1 &&
              !hasCustomCoordinates) {
            await closeProjector();
          }
        }
      }

      await checkProjectorActive();
      notifyListeners();
    } catch (e) {
      Logger.error('DisplayService: Error scanning displays: $e');
    }
  }

  void selectDisplay(Display display) {
    _selectedDisplay = display;
    _customCoordinates = null;
    notifyListeners();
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
      _selectedDisplay!.id != _primaryDisplay!.id;

  /// Queries the platform window manager for projector subwindow visibility.
  Future<bool> checkProjectorActive() async {
    try {
      final others = await otherWindows();
      if (others.isNotEmpty) {
        final isVisible = await others.first.isVisible();
        _isProjectorOpen = isVisible;
        return isVisible;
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
      await Future.delayed(const Duration(milliseconds: 400));
      if (_isExternalTarget) {
        await wc.setFullScreen(true);
      }
    } catch (_) {}
  }

  Future<void> closeProjector() async {
    if (!_isProjectorOpen) return;
    try {
      for (final wc in await otherWindows()) {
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
