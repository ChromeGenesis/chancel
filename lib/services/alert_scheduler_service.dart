import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'display_sync.dart';
import 'logger.dart';

/// One "put this alert on the ticker at this time" instruction.
class ScheduledAlert {
  final String id;

  /// Alert payload as it will be fired (text, category, icon, style, speed,
  /// loop count). Stored whole rather than as a preset id, so editing or
  /// deleting the preset afterwards cannot silently change what goes live.
  final AlertItem alert;
  final int fireAtEpochMs;

  const ScheduledAlert({
    required this.id,
    required this.alert,
    required this.fireAtEpochMs,
  });

  DateTime get fireAt => DateTime.fromMillisecondsSinceEpoch(fireAtEpochMs);

  Map<String, dynamic> toJson() => {
    'id': id,
    'fireAtEpochMs': fireAtEpochMs,
    'alert': alert.toJson(),
  };

  factory ScheduledAlert.fromJson(Map<String, dynamic> json) => ScheduledAlert(
    id: json['id'] as String? ?? '',
    fireAtEpochMs: (json['fireAtEpochMs'] as num?)?.toInt() ?? 0,
    alert: AlertItem.fromJson(
      Map<String, dynamic>.from(
        (json['alert'] as Map?) ?? const <String, dynamic>{},
      ),
    ),
  );
}

/// Fires alerts at a chosen time.
///
/// The operator-facing reason this exists: notices that must appear at a
/// moment nobody is standing at the console for — "service starts in five
/// minutes", "kids ministry now", the offering line at 11:20 — are exactly the
/// ones that get forgotten while the band is playing.
///
/// A schedule whose time passed while the app was closed is dropped rather
/// than fired on launch: a stale notice appearing under the opening prayer is
/// worse than the notice never appearing, and the strip says so.
class AlertSchedulerService extends ChangeNotifier {
  static final AlertSchedulerService instance = AlertSchedulerService._();

  static const String _storageKey = 'chancel_scheduled_alerts';

  /// Offered as one-tap offsets in the schedule sheet, in minutes.
  static const List<int> quickOffsets = [5, 10, 15, 30, 60];

  final List<ScheduledAlert> _pending = [];
  Timer? _timer;
  bool _loaded = false;
  late final Future<void> _initFuture;

  AlertSchedulerService._() {
    _initFuture = _load();
  }

  /// Pending alerts, soonest first.
  List<ScheduledAlert> get pending => List.unmodifiable(_pending);
  bool get isLoaded => _loaded;

  Future<void> init() => _initFuture;

  /// How long until [schedule] fires (negative when already due).
  Duration timeUntil(ScheduledAlert schedule, {DateTime? now}) =>
      schedule.fireAt.difference(now ?? DateTime.now());

  /// Schedules [alert] for [when]. Replaces any schedule with the same id.
  Future<ScheduledAlert> schedule(AlertItem alert, DateTime when) async {
    await _initFuture;
    final scheduled = ScheduledAlert(
      id: 'sched_${DateTime.now().microsecondsSinceEpoch}',
      alert: alert.copyWith(isLive: false),
      fireAtEpochMs: when.millisecondsSinceEpoch,
    );
    _pending.add(scheduled);
    _sortAndArm();
    await _persist();
    notifyListeners();
    return scheduled;
  }

  Future<void> cancel(String id) async {
    await _initFuture;
    _pending.removeWhere((s) => s.id == id);
    _sortAndArm();
    await _persist();
    notifyListeners();
  }

  Future<void> cancelAll() async {
    await _initFuture;
    _pending.clear();
    _sortAndArm();
    await _persist();
    notifyListeners();
  }

  void _sortAndArm() {
    _pending.sort((a, b) => a.fireAtEpochMs.compareTo(b.fireAtEpochMs));
    _timer?.cancel();
    _timer = null;
    if (_pending.isEmpty) return;

    final delay = timeUntil(_pending.first);
    _timer = Timer(delay.isNegative ? Duration.zero : delay, _fireNext);
  }

  void _fireNext() {
    _timer = null;
    final now = DateTime.now();
    final due = _pending.where((s) => !s.fireAt.isAfter(now)).toList();
    if (due.isEmpty) {
      _sortAndArm();
      return;
    }

    _pending.removeWhere(due.contains);
    for (final scheduled in due) {
      try {
        // setLiveAlert is rehearsal-aware: a schedule fired while the console
        // is in preview goes to the preview, not the congregation.
        DisplaySyncService.instance.setLiveAlert(scheduled.alert);
        Logger.info('Scheduled alert fired: ${scheduled.alert.text}');
      } catch (e) {
        Logger.error('Scheduled alert failed: $e');
      }
    }
    unawaited(_persist());
    notifyListeners();
    _sortAndArm();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final now = DateTime.now();
          for (final entry in decoded) {
            if (entry is! Map) continue;
            final scheduled = ScheduledAlert.fromJson(
              Map<String, dynamic>.from(entry),
            );
            if (scheduled.id.isEmpty || scheduled.fireAtEpochMs <= 0) continue;
            // Missed while the app was closed: drop it, do not fire late.
            if (scheduled.fireAt.isBefore(
              now.subtract(const Duration(seconds: 30)),
            )) {
              Logger.info(
                'Dropping missed scheduled alert: ${scheduled.alert.text}',
              );
              continue;
            }
            _pending.add(scheduled);
          }
        }
      }
    } catch (e) {
      Logger.error('Error loading scheduled alerts: $e');
    } finally {
      _loaded = true;
      _sortAndArm();
      notifyListeners();
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey,
        jsonEncode([for (final s in _pending) s.toJson()]),
      );
    } catch (e) {
      Logger.error('Error saving scheduled alerts: $e');
    }
  }
}
