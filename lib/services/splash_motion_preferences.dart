import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'display_sync.dart';
import 'logger.dart';

/// Ceiling for [SplashMotionPreferences.intensity].
///
/// The splash renderer used to carry this bound privately as `2.5`; it is the
/// ceiling of every `clamp` on the way from the operator's dropdown to the
/// animated transform, so it lives with the value it constrains.
const double kSplashMaxIntensity = 2.5;

/// Floor for the intensity scale. `0` means "no animation at all" and is a
/// deliberate operator choice, not a default to fall back from.
const double kSplashMinIntensity = 0.0;

/// Default amplitude when nothing has been chosen yet: still, so thumbnails,
/// cue tiles and editor previews do not drift.
const double kSplashDefaultIntensity = 0.0;

/// Global operator preference for splash-screen motion.
///
/// Motion used to live only on each `ChurchSplashInfo` (and in the
/// `church_logo_templates` table), which meant every path that loaded a preset
/// — cue activation, template chevrons, the editor modal — silently reverted
/// it to whatever that preset happened to be saved with, usually `0` ("Off").
/// The operator's actual intent is global: "how much should the splash move?"
/// is one answer for the whole service, not per slide design.
///
/// This service owns that answer. [apply] stamps it onto any incoming splash
/// so the single [DisplaySyncService.updateChurchSplash] choke point enforces
/// it for every caller, and the two dropdowns on the monitor splash deck write
/// through [setStyle] / [setIntensity].
class SplashMotionPreferences extends ChangeNotifier {
  static final SplashMotionPreferences instance = SplashMotionPreferences._();

  static const String _storageKey = 'chancel_splash_motion_preferences';

  /// Style ids that no longer exist, mapped to the surviving style an install
  /// should keep using instead.
  ///
  /// The "Burn-in Saver" style was removed as a style. An install that saved
  /// it would otherwise keep stamping `burn_in` onto every splash, where the
  /// renderer's `fromId` fallback silently resets it to Emblem Pulse — a
  /// different look from what the operator chose, with no way to see why.
  static const Map<String, String> _retiredStyles = {'burn_in': 'breathe'};

  String _style = 'emblem_pulse';
  double _intensity = kSplashDefaultIntensity;
  bool _loaded = false;

  /// Single in-flight load, shared by every [init] caller. The constructor
  /// starts it; later callers await the same future instead of racing a
  /// second read of SharedPreferences.
  late final Future<void> _initFuture;

  SplashMotionPreferences._() {
    _initFuture = _load();
  }

  /// Builds a detached instance that is not shared with the rest of the app.
  ///
  /// The singleton reads SharedPreferences exactly once, so tests that need
  /// different saved values need their own instance rather than fighting the
  /// one the app already loaded.
  @visibleForTesting
  static SplashMotionPreferences createForTest() =>
      SplashMotionPreferences._();

  /// Motion style id (see `SplashMotionStyle`).
  String get style => _style;

  /// Amplitude multiplier: 0 = static, 1 = reference, up to
  /// [kSplashMaxIntensity].
  double get intensity => _intensity;

  bool get isLoaded => _loaded;

  /// Completes once the saved preference has been read and applied. Safe to
  /// call more than once; every caller awaits the same load.
  Future<void> init() => _initFuture;

  /// Clamps an arbitrary value into the supported intensity band.
  static double normalize(double value) {
    if (value.isNaN) return kSplashDefaultIntensity;
    return value.clamp(kSplashMinIntensity, kSplashMaxIntensity);
  }

  /// Stamps the operator's global motion choice onto a preset-loaded splash.
  ///
  /// No-ops until [init] has finished so an early caller cannot clobber a
  /// splash with default motion before the saved preference has been read.
  ChurchSplashInfo apply(ChurchSplashInfo splash) {
    if (!_loaded) return splash;
    if (splash.animation == _style &&
        splash.animationIntensity == _intensity) {
      return splash;
    }
    return splash.copyWith(
      animation: _style,
      animationIntensity: _intensity,
    );
  }

  /// Records the motion style and republishes it to the live splash.
  Future<void> setStyle(String style) async {
    // Wait for the load first: on a first run _load seeds from the live splash,
    // and finishing after the operator's choice would silently undo it.
    await _initFuture;
    if (style.isEmpty || style == _style) return;
    _style = style;
    await _commit();
  }

  /// Records the motion amount and republishes it to the live splash.
  Future<void> setIntensity(double value) async {
    await _initFuture;
    final normalized = normalize(value);
    if (normalized == _intensity) return;
    _intensity = normalized;
    await _commit();
  }

  Future<void> _commit() {
    notifyListeners();
    _republish();
    return _persist();
  }

  /// Pushes the new motion onto whatever splash is currently on screen.
  ///
  /// Goes back through [DisplaySyncService.updateChurchSplash] rather than
  /// mutating the display state directly, so the projector broadcast, the
  /// rehearsal preview and [apply] all stay consistent.
  void _republish() {
    try {
      DisplaySyncService.instance.updateChurchSplash(
        DisplaySyncService.instance.state.churchSplash,
      );
    } catch (e) {
      Logger.error('Error republishing splash motion: $e');
    }
  }

  /// Reads the saved preference, seeding from the live splash on first run.
  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final style = decoded['style'];
          if (style is String && style.isNotEmpty) {
            _style = _retiredStyles[style] ?? style;
          }
          final amount = decoded['intensity'];
          if (amount is num) _intensity = normalize(amount.toDouble());
        }
      } else {
        // First run: adopt whatever the splash was already doing so an
        // existing install does not snap back to "Off" on upgrade.
        final current = DisplaySyncService.instance.state.churchSplash;
        if (current.animation.isNotEmpty) _style = current.animation;
        _intensity = normalize(current.animationIntensity);
      }
    } catch (e) {
      Logger.error('Error loading splash motion preferences: $e');
    } finally {
      _loaded = true;
      // The saved splash may have loaded before this service did; re-stamp so
      // a preset's stale motion never survives the first paint.
      _republish();
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey,
        jsonEncode({'style': _style, 'intensity': _intensity}),
      );
    } catch (e) {
      Logger.error('Error saving splash motion preferences: $e');
    }
  }
}