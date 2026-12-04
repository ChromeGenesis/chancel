import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'display_sync.dart';
import 'logger.dart';

/// Optional auto-return of the projector to the splash screen.
///
/// The failure this exists for: a verse, song or photo is left on air when
/// nobody is watching the screen any more — an unsupervised projection, and on
/// an LED wall an image parked on the same pixels for the rest of the service.
/// After [minutes] without the operator changing what is on air, the splash
/// comes back on its own.
///
/// Deliberately not "reset on every mouse move": the timer is armed on a
/// *content* change, so the operator standing at the console while a verse
/// stays up is exactly the case that gets covered. Playing video, a live
/// countdown and an on-air alert all count as work in progress and keep the
/// timer disarmed.
class IdleReturnService extends ChangeNotifier {
  static final IdleReturnService instance = IdleReturnService._();

  static const String _keyEnabled = 'chancel_idle_return_enabled';
  static const String _keyMinutes = 'chancel_idle_return_minutes';

  /// Idle periods offered in settings, in minutes. Off is the separate
  /// [isEnabled] switch, never a 0-minute choice — "never" and "immediately"
  /// must not be one tap apart.
  static const List<int> minuteChoices = [1, 2, 5, 10, 15, 20, 30, 45, 60];

  static const int defaultMinutes = 10;

  bool _enabled = false;
  int _minutes = defaultMinutes;
  bool _loaded = false;
  bool _attached = false;

  Timer? _timer;

  /// Content identity the timer is currently armed against.
  String _armedFor = '';

  late final Future<void> _initFuture;

  IdleReturnService._() {
    _initFuture = _load();
  }

  bool get isEnabled => _enabled;
  int get minutes => _minutes;
  bool get isLoaded => _loaded;

  /// True while the countdown is running, for the settings copy and tests.
  bool get isArmed => _timer?.isActive ?? false;

  Future<void> init() => _initFuture;

  Future<void> setEnabled(bool value) async {
    await _initFuture;
    if (_enabled == value) return;
    _enabled = value;
    notifyListeners();
    _rearm();
    await _persist();
  }

  Future<void> setMinutes(int value) async {
    await _initFuture;
    final clamped = value.clamp(minuteChoices.first, minuteChoices.last);
    if (_minutes == clamped) return;
    _minutes = clamped;
    notifyListeners();
    _rearm();
    await _persist();
  }

  /// Starts watching the display state. Idempotent; the operator console calls
  /// it once the display service is up.
  void attach() {
    if (_attached) return;
    _attached = true;
    DisplaySyncService.instance.addListener(_rearm);
    _rearm();
  }

  @visibleForTesting
  void detach() {
    _attached = false;
    _timer?.cancel();
    _timer = null;
    DisplaySyncService.instance.removeListener(_rearm);
  }

  /// Arms (or disarms) the countdown for what is on air right now.
  ///
  /// Safe to call as often as the display state notifies: it only restarts the
  /// timer when the *content* it is guarding actually changed, so the 4 Hz
  /// video-progress notifications do not keep pushing the deadline away.
  void _rearm() {
    final state = DisplaySyncService.instance.state;
    final key = _idleKeyFor(state);

    if (key == null) {
      // Already idle-safe (splash), or the screen is deliberately blacked /
      // cleared — returning to splash would undo the operator's own choice.
      _cancelTimer();
      _armedFor = '';
      return;
    }

    if (key == _armedFor && _timer != null) return;

    _armedFor = key;
    _timer?.cancel();
    if (!_enabled) {
      _timer = null;
      return;
    }
    _timer = Timer(Duration(minutes: _minutes), _onExpired);
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  /// The content key idle protection applies to, or null when the projector is
  /// already showing something safe (or something we must not interrupt).
  String? _idleKeyFor(DisplayState state) {
    if (!state.isLive || state.isBlack || state.isClear) return null;
    switch (state.contentType) {
      case ContentType.splash:
        return null;
      case ContentType.countdown:
        // A running service countdown is doing its job.
        return null;
      case ContentType.video:
        // A playing video is not idle; a paused one is (nothing is moving on
        // screen, which is the burn-in case).
        return state.isVideoPlaying ? null : 'video:${state.contentKey}';
      case ContentType.scripture:
      case ContentType.song:
      case ContentType.media:
      case ContentType.photo:
        // An alert or a running overlay countdown sitting on top is operator
        // intent too — the timer must not wipe a notice mid-display.
        if (state.isAlertOnAir) return null;
        final overlay = state.overlayTimer;
        if (overlay != null && overlay.isRunning) return null;
        return state.contentKey.isEmpty
            ? '${state.contentType}:blank'
            : state.contentKey;
    }
  }

  void _onExpired() {
    _timer = null;
    final sync = DisplaySyncService.instance;
    final state = sync.state;
    final key = _idleKeyFor(state);
    // Nothing changed since arming and it is still the content we were asked
    // to clear — put the splash back.
    if (key == null || key != _armedFor) return;
    _armedFor = '';
    Logger.info(
      'Idle return: no operator activity for $_minutes min — showing splash',
    );
    sync.showSplash();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(_keyEnabled) ?? false;
      final saved = prefs.getInt(_keyMinutes);
      if (saved != null && saved > 0) {
        _minutes = saved.clamp(minuteChoices.first, minuteChoices.last);
      }
    } catch (e) {
      Logger.error('Error loading idle return settings: $e');
    } finally {
      _loaded = true;
      notifyListeners();
      _rearm();
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyEnabled, _enabled);
      await prefs.setInt(_keyMinutes, _minutes);
    } catch (e) {
      Logger.error('Error saving idle return settings: $e');
    }
  }
}
