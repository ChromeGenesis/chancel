import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'logger.dart';
import 'secure_settings.dart';
import 'transcript_corrector.dart';

/// Single source of truth for all user preferences and API credentials.
///
/// Preloads synchronously in memory upon app startup via [init], exposes
/// immediate typed getters/setters, notifies UI listeners on change, and
/// handles asynchronous persistence in the background.
class SettingsService extends ChangeNotifier {
  static final SettingsService instance = SettingsService._();

  static const String _keyAutoPush = 'rhema_auto_push';
  static const String _keyDefaultTranslation = 'rhema_default_translation';
  static const String _keySearchTranslation = 'rhema_search_translation';
  static const String _keyCorrectionBaseUrl = 'rhema_correction_base_url';
  static const String _keyCorrectionModel = 'rhema_correction_model';
  static const String _keyCorrectionEnabled = 'rhema_correction_enabled';

  bool _isLoaded = false;
  bool get isLoaded => _isLoaded;

  // In-memory state
  String _deepgramApiKey = '';
  String _correctionApiKey = '';
  bool _autoPush = false;
  String _defaultTranslation = 'KJV';
  String _searchTranslation = 'KJV';
  String _correctionBaseUrl = TranscriptCorrector.defaultBaseUrl;
  String _correctionModel = TranscriptCorrector.defaultModel;
  bool _correctionEnabled = false;

  SettingsService._();

  // Getters
  String get deepgramApiKey => _deepgramApiKey;
  String get correctionApiKey => _correctionApiKey;
  bool get autoPush => _autoPush;
  String get defaultTranslation => _defaultTranslation;
  String get searchTranslation => _searchTranslation;
  String get correctionBaseUrl => _correctionBaseUrl;
  String get correctionModel => _correctionModel;
  bool get correctionEnabled => _correctionEnabled;

  /// Loads all settings and secure credentials from storage.
  Future<void> init() async {
    if (_isLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final secrets = await SecureSettings.load();

      _deepgramApiKey = secrets.deepgramKey;
      _correctionApiKey = secrets.correctionKey;
      _autoPush = prefs.getBool(_keyAutoPush) ?? false;
      _defaultTranslation = prefs.getString(_keyDefaultTranslation) ?? 'KJV';
      _searchTranslation = prefs.getString(_keySearchTranslation) ?? 'KJV';
      _correctionBaseUrl =
          prefs.getString(_keyCorrectionBaseUrl) ??
          TranscriptCorrector.defaultBaseUrl;
      _correctionModel =
          prefs.getString(_keyCorrectionModel) ??
          TranscriptCorrector.defaultModel;
      _correctionEnabled = prefs.getBool(_keyCorrectionEnabled) ?? false;

      // Synchronize runtime corrector state
      _syncTranscriptCorrector();
      _isLoaded = true;
      notifyListeners();
    } catch (e) {
      Logger.error('SettingsService init error: $e');
    }
  }

  void _syncTranscriptCorrector() {
    TranscriptCorrector.apiKey = _correctionApiKey;
    TranscriptCorrector.baseUrl = _correctionBaseUrl.isNotEmpty
        ? _correctionBaseUrl
        : TranscriptCorrector.defaultBaseUrl;
    TranscriptCorrector.model = _correctionModel.isNotEmpty
        ? _correctionModel
        : TranscriptCorrector.defaultModel;
    TranscriptCorrector.enabled = _correctionEnabled;
  }

  /// Updates Auto-Push and persists immediately.
  set autoPush(bool value) {
    if (_autoPush == value) return;
    _autoPush = value;
    notifyListeners();
    unawaited(_saveBool(_keyAutoPush, value));
  }

  /// Updates Transcript Correction enabled status and persists immediately.
  set correctionEnabled(bool value) {
    if (_correctionEnabled == value) return;
    _correctionEnabled = value;
    _syncTranscriptCorrector();
    notifyListeners();
    unawaited(_saveBool(_keyCorrectionEnabled, value));
  }

  /// Updates default Bible translation and persists immediately.
  set defaultTranslation(String value) {
    if (_defaultTranslation == value) return;
    _defaultTranslation = value;
    notifyListeners();
    unawaited(_saveString(_keyDefaultTranslation, value));
  }

  /// Updates Bible search translation and persists immediately.
  set searchTranslation(String value) {
    if (_searchTranslation == value) return;
    _searchTranslation = value;
    notifyListeners();
    unawaited(_saveString(_keySearchTranslation, value));
  }

  /// Atomically saves all settings from the settings modal.
  Future<void> saveAll({
    required String deepgramKey,
    required String correctionKey,
    required bool autoPush,
    required String translation,
    String? searchTranslation,
    required String correctionBaseUrl,
    required String correctionModel,
    required bool correctionEnabled,
  }) async {
    _deepgramApiKey = deepgramKey;
    _correctionApiKey = correctionKey;
    _autoPush = autoPush;
    _defaultTranslation = translation;
    if (searchTranslation != null) {
      _searchTranslation = searchTranslation;
    }
    _correctionBaseUrl = correctionBaseUrl.isNotEmpty
        ? correctionBaseUrl
        : TranscriptCorrector.defaultBaseUrl;
    _correctionModel = correctionModel.isNotEmpty
        ? correctionModel
        : TranscriptCorrector.defaultModel;
    _correctionEnabled = correctionEnabled;

    _syncTranscriptCorrector();
    notifyListeners();

    await SecureSettings.save(
      deepgramApiKey: deepgramKey,
      correctionApiKey: correctionKey,
    );

    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setBool(_keyAutoPush, _autoPush),
      prefs.setString(_keyDefaultTranslation, _defaultTranslation),
      prefs.setString(_keySearchTranslation, _searchTranslation),
      prefs.setString(_keyCorrectionBaseUrl, _correctionBaseUrl),
      prefs.setString(_keyCorrectionModel, _correctionModel),
      prefs.setBool(_keyCorrectionEnabled, _correctionEnabled),
    ]);
  }

  Future<void> _saveBool(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (e) {
      Logger.error('SettingsService save error ($key): $e');
    }
  }

  Future<void> _saveString(String key, String value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
    } catch (e) {
      Logger.error('SettingsService save error ($key): $e');
    }
  }
}
