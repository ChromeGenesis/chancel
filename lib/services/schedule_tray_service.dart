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

  static const String _storageKey = 'rhema_sidebar_schedule_tray_items';
  static const int _maxUndoDepth = 20;

  List<ServiceCueItem> _items = [];
  bool _isLoaded = false;
  final List<List<ServiceCueItem>> _undoStack = [];

  ScheduleTrayService._() {
    _loadItems();
  }

  bool get isLoaded => _isLoaded;
  bool get canUndo => _undoStack.isNotEmpty;
  List<ServiceCueItem> get items => List.unmodifiable(_items);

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
            .map((item) => ServiceCueItem.fromJson(item as Map<String, dynamic>))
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

  Future<void> reorderCues(int oldIndex, int newIndex) async {
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }
    _pushUndo();
    final item = _items.removeAt(oldIndex);
    _items.insert(newIndex, item);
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
