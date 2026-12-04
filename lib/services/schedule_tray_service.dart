import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'logger.dart';
import 'service_order_service.dart';

/// Single source of truth for the dedicated, persistent Sidebar Schedule Tray.
///
/// This is independent of the full Order of Service workspaces/plans.
class ScheduleTrayService extends ChangeNotifier {
  static final ScheduleTrayService instance = ScheduleTrayService._();

  static const String _storageKey = 'chancel_sidebar_schedule_tray_items';
  static const int _maxUndoDepth = 20;

  List<ServiceCueItem> _items = [];
  bool _isLoaded = false;
  final List<List<ServiceCueItem>> _undoStack = [];

  // Persistence coalesces through a debounce (#76): rapid tray mutations used
  // to re-encode the whole list and rewrite the prefs file per mutation.
  // Mirrors DisplaySyncService's pattern (debounced write, flushed on window
  // close via [flushPendingSave]).
  static const Duration _persistDelay = Duration(milliseconds: 500);
  Timer? _persistTimer;

  ScheduleTrayService._() {
    _loadItems();
  }

  bool get isLoaded => _isLoaded;
  bool get canUndo => _undoStack.isNotEmpty;

  // Cached defensive view (#75): List.unmodifiable allocated a fresh wrapper
  // on every read, and the getter runs inside builds. Rebuilt only when the
  // list may have changed (every mutation path calls notifyListeners).
  List<ServiceCueItem>? _itemsView;

  @override
  void notifyListeners() {
    _itemsView = null;
    super.notifyListeners();
  }

  List<ServiceCueItem> get items => _itemsView ??= List.unmodifiable(_items);

  void _pushUndo() {
    _undoStack.add(List.of(_items));
    if (_undoStack.length > _maxUndoDepth) {
      _undoStack.removeAt(0);
    }
  }

  Future<void> init() async {
    if (!_isLoaded) {
      await _loadItems();
    }
  }

  Future<void> _loadItems() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final List decoded = jsonDecode(raw);
        _items = decoded
            .map(
              (item) => ServiceCueItem.fromJson(item as Map<String, dynamic>),
            )
            .toList();
      }
    } catch (e) {
      Logger.error('Error loading Schedule Tray items: $e');
    } finally {
      _isLoaded = true;
      notifyListeners();
    }
  }

  Future<void> _save() async {
    _persistTimer?.cancel();
    _persistTimer = Timer(_persistDelay, _persistNow);
  }

  /// Writes any pending debounced save to disk immediately. Called on app
  /// exit so the last mutation inside the debounce window is not lost.
  void flushPendingSave() {
    _persistTimer?.cancel();
    _persistTimer = null;
    _persistNow();
  }

  Future<void> _persistNow() async {
    _persistTimer = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = jsonEncode(_items.map((i) => i.toJson()).toList());
      await prefs.setString(_storageKey, raw);
    } catch (e) {
      Logger.error('Error saving Schedule Tray items: $e');
    }
  }

  Future<void> addCue(ServiceCueItem cue) async {
    _items.add(cue);
    notifyListeners();
    await _save();
  }

  Future<void> insertCue(int index, ServiceCueItem cue) async {
    if (index >= 0 && index <= _items.length) {
      _items.insert(index, cue);
    } else {
      _items.add(cue);
    }
    notifyListeners();
    await _save();
  }

  Future<void> removeCue(String id) async {
    _pushUndo();
    _items.removeWhere((i) => i.id == id);
    notifyListeners();
    await _save();
  }

  /// Moves the cue at [from] to [to].
  ///
  /// Both indices are **post-removal** — exactly what
  /// `ReorderableListView.onReorderItem` reports. That callback already
  /// discounts the item being lifted, so do NOT pre-adjust [to] here: doing
  /// so decremented it a second time and dropped every forward drag one slot
  /// short of where it was released.
  Future<void> moveCue(int from, int to) async {
    if (from < 0 || from >= _items.length) return;
    final clamped = to.clamp(0, _items.length - 1);
    if (from == clamped) return;
    _pushUndo();
    final item = _items.removeAt(from);
    _items.insert(clamped, item);
    notifyListeners();
    await _save();
  }

  Future<void> clear() async {
    if (_items.isEmpty) return;
    _pushUndo();
    _items.clear();
    notifyListeners();
    await _save();
  }

  Future<void> undo() async {
    if (_undoStack.isEmpty) return;
    _items = _undoStack.removeLast();
    notifyListeners();
    await _save();
  }

  Future<void> fireCue(ServiceCueItem cue) async {
    await ServiceOrderService.instance.fireCue(cue);
  }
}
