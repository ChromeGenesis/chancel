import 'dart:convert';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';

import '../widgets/glass_snackbar.dart';
import 'logger.dart';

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
      Logger.error('DisplayService: Failed to add screenRetriever listener: $e');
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
          if (_isProjectorOpen && _displays.length <= 1 && !hasCustomCoordinates) {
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

  /// Queries the platform window manager for projector subwindow visibility.
  Future<bool> checkProjectorActive() async {
    try {
      final current = await WindowController.fromCurrentEngine();
      final windows = await WindowController.getAll();
      for (final wc in windows) {
        if (wc.windowId != current.windowId) {
          final isVisible = await wc.isVisible();
          _isProjectorOpen = isVisible;
          return isVisible;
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
      final current = await WindowController.fromCurrentEngine();
      final windows = await WindowController.getAll();

      // Check if subwindow already exists
      for (final wc in windows) {
        if (wc.windowId != current.windowId) {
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
                message: 'Live output active on ${_selectedDisplay?.name ?? "external display"}.',
              );
            }
            return true;
          }
        }
      }

      // Check target display validity
      final isExternal = _selectedDisplay != null &&
          _primaryDisplay != null &&
          _selectedDisplay!.id != _primaryDisplay!.id;

      if (!isExternal && !hasCustomCoordinates) {
        // Single display / same display as operator: Caller will show ChooseScreenDialog
        return false;
      }

      final target = _selectedDisplay ?? (_displays.isNotEmpty ? _displays.first : null);
      final double targetX = _customCoordinates?.left ??
          (target?.visiblePosition?.dx ?? 0.0);
      final double targetY = _customCoordinates?.top ??
          (target?.visiblePosition?.dy ?? 0.0);
      final double targetW = _customCoordinates?.width ??
          (target?.size.width ?? 1920.0);
      final double targetH = _customCoordinates?.height ??
          (target?.size.height ?? 1080.0);

      final window = await WindowController.create(
        WindowConfiguration(
          arguments: json.encode({
            'route': '/tv',
            'isTv': true,
            'autoFullscreen': isExternal,
            'targetDisplayId': target?.id,
            'targetX': targetX,
            'targetY': targetY,
            'targetWidth': targetW,
            'targetHeight': targetH,
          }),
        ),
      );

      await window.show();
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
    final target = _selectedDisplay ?? (_displays.isNotEmpty ? _displays.first : null);
    final double targetX = _customCoordinates?.left ??
        (target?.visiblePosition?.dx ?? 0.0);
    final double targetY = _customCoordinates?.top ??
        (target?.visiblePosition?.dy ?? 0.0);
    final double targetW = _customCoordinates?.width ??
        (target?.size.width ?? 1920.0);
    final double targetH = _customCoordinates?.height ??
        (target?.size.height ?? 1080.0);

    try {
      await wc.setBounds(Rect.fromLTWH(targetX, targetY, targetW, targetH));
      final isExternal = _selectedDisplay != null &&
          _primaryDisplay != null &&
          _selectedDisplay!.id != _primaryDisplay!.id;
      if (isExternal) {
        await wc.setFullScreen(true);
      }
    } catch (_) {}
  }

  Future<void> closeProjector() async {
    if (!_isProjectorOpen) return;
    try {
      final current = await WindowController.fromCurrentEngine();
      final windows = await WindowController.getAll();
      for (final wc in windows) {
        if (wc.windowId != current.windowId) {
          await wc.hide();
        }
      }
      _isProjectorOpen = false;
      notifyListeners();
    } catch (e) {
      Logger.error('DisplayService: Error closing projector: $e');
    }
  }
}
