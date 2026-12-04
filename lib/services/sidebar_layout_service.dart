import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'logger.dart';

/// Operator-shell layout state: how wide the workspace sidebar is and whether
/// it is folded down to the icon rail.
///
/// Both answers are the operator's ("I need room for the run sheet today"),
/// and both are persisted, so the console reopens the way it was left. The
/// clamp lives here rather than at the drag call sites: the resize handle,
/// the reset-on-double-click and the saved value all pass through
/// [normalizeWidth], so a stale pref can never open a sidebar that is too
/// narrow to read or wide enough to eat the workspace.
class SidebarLayoutService extends ChangeNotifier {
  static final SidebarLayoutService instance = SidebarLayoutService._();

  static const String _keyWidth = 'chancel_sidebar_expanded_width';
  static const String _keyCollapsed = 'chancel_sidebar_collapsed';

  /// Narrowest width that still shows "Order of Service" unclipped.
  static const double minExpandedWidth = 168;

  /// Past this the sidebar starts stealing room the run sheet needs.
  static const double maxExpandedWidth = 340;

  static const double defaultExpandedWidth = 196;

  /// Icon-only rail used while collapsed.
  static const double collapsedWidth = 62;

  double _expandedWidth = defaultExpandedWidth;
  bool _collapsed = false;
  bool _loaded = false;

  /// Single in-flight load, shared by the constructor's own read and every
  /// later [init] caller.
  late final Future<void> _initFuture;

  SidebarLayoutService._() {
    _initFuture = _load();
  }

  /// Width the sidebar occupies right now (rail width while collapsed).
  double get width => _collapsed ? collapsedWidth : _expandedWidth;

  /// Width to restore when the sidebar is expanded again.
  double get expandedWidth => _expandedWidth;

  bool get isCollapsed => _collapsed;
  bool get isLoaded => _loaded;

  /// Completes once the saved layout has been read. Safe to call repeatedly.
  Future<void> init() => _initFuture;

  /// Clamps an arbitrary value into the supported width band.
  static double normalizeWidth(double value) {
    if (value.isNaN) return defaultExpandedWidth;
    return value.clamp(minExpandedWidth, maxExpandedWidth);
  }

  /// Live resize. Call per drag frame and finish with [commit] so a drag does
  /// not write SharedPreferences on every pixel.
  void setWidth(double value) {
    final next = normalizeWidth(value);
    if (next == _expandedWidth) return;
    _expandedWidth = next;
    notifyListeners();
  }

  /// Restores the default width (double-click on the resize handle).
  void resetWidth() {
    setWidth(defaultExpandedWidth);
    unawaited(commit());
  }

  void toggleCollapsed() {
    _collapsed = !_collapsed;
    notifyListeners();
    unawaited(commit());
  }

  void setCollapsed(bool value) {
    if (_collapsed == value) return;
    _collapsed = value;
    notifyListeners();
    unawaited(commit());
  }

  /// Persists the current width + collapse pair.
  Future<void> commit() => _persist();

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedWidth = prefs.getDouble(_keyWidth);
      if (savedWidth != null) _expandedWidth = normalizeWidth(savedWidth);
      _collapsed = prefs.getBool(_keyCollapsed) ?? false;
    } catch (e) {
      Logger.error('Error loading sidebar layout: $e');
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyWidth, _expandedWidth);
      await prefs.setBool(_keyCollapsed, _collapsed);
    } catch (e) {
      Logger.error('Error saving sidebar layout: $e');
    }
  }
}
