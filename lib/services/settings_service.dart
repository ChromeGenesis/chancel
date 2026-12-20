import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_enums.dart';
import '../models/giving_models.dart';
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

  static const String _keyAutoPush = 'chancel_auto_push';
  static const String _keyDefaultTranslation = 'chancel_default_translation';
  static const String _keySearchTranslation = 'chancel_search_translation';
  static const String _keyCorrectionBaseUrl = 'chancel_correction_base_url';
  static const String _keyCorrectionModel = 'chancel_correction_model';
  static const String _keyCorrectionEnabled = 'chancel_correction_enabled';
  static const String _keyHypothesisThreshold = 'chancel_hypothesis_threshold';
  static const String _keyMicDeviceId = 'chancel_mic_device_id';
  static const String _keyMicDeviceLabel = 'chancel_mic_device_label';
  static const String _keyMicGain = 'chancel_mic_gain';
  static const String _keyGivingDetails = 'chancel_giving_details';
  static const String _keySongSortOrder = 'chancel_song_sort_order';

  // Retired / migrated keys. Church giving now stores one JSON object so bank,
  // QR-link and crypto choices move together. The old giving URL and the old
  // bank fields are read once for migration; the developer support URL is
  // never carried into church giving and is deleted.
  static const String _keyLegacyGivingUrl = 'chancel_giving_url';
  static const String _keyLegacySupportUrl = 'chancel_support_url';
  static const String _keyLegacyGivingAccountNumber =
      'chancel_giving_account_number';
  static const String _keyLegacyGivingAccountName =
      'chancel_giving_account_name';
  static const String _keyLegacyGivingBankName = 'chancel_giving_bank_name';

  /// Recommended default — balances sensitivity vs. false-positive rate.
  static const double defaultHypothesisThreshold = 0.85;

  /// Software input gain (a multiplier on the captured PCM before it goes to
  /// Deepgram). 1.0 is untouched; the band stops well short of the point where
  /// a loud preacher would clip, because clipping costs more accuracy than a
  /// quiet desk mic.
  static const double defaultMicGain = 1.0;
  static const double minMicGain = 0.5;
  static const double maxMicGain = 4.0;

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
  double _hypothesisThreshold = defaultHypothesisThreshold;
  String _micDeviceId = '';
  String _micDeviceLabel = '';
  double _micGain = defaultMicGain;
  GivingDetails _giving = const GivingDetails();
  SongSortOrder _songSortOrder = SongSortOrder.title;

  /// Preference writes still in flight. Settings setters persist in the
  /// background (unawaited), so a choice made just before the window closes —
  /// notably the song sort order — could otherwise be cut off by the hard
  /// [exit] in onWindowClose before the platform channel writes it.
  final Set<Future<void>> _pendingWrites = {};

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

  /// Confidence threshold (0.0–1.0) above which HypothesisTracker auto-pushes
  /// a verse. Recommended value: [defaultHypothesisThreshold] (0.85).
  double get hypothesisThreshold => _hypothesisThreshold;

  /// Chosen microphone id ('' = system default).
  String get micDeviceId => _micDeviceId;

  /// Human label for [micDeviceId], kept so the picker can show the saved
  /// choice before the device list has been enumerated.
  String get micDeviceLabel => _micDeviceLabel;

  /// Software input gain, clamped to [minMicGain]–[maxMicGain].
  double get micGain => _micGain;

  /// The church's giving details: bank transfer, giving page QR, or crypto.
  /// The giving slide renders whichever method is selected; Chancel never
  /// handles a payment and never sends these details anywhere.
  GivingDetails get giving => _giving;

  /// Browse order for the song library on the All Songs and Custom shelves.
  /// The usage shelves and active searches keep their own order.
  SongSortOrder get songSortOrder => _songSortOrder;

  /// Loads all settings and secure credentials from storage.
  Future<void> init() async {
    if (_isLoaded) return;
    try {
      // Prefs load and the DPAPI secret reads are independent — run them
      // concurrently so the pre-first-frame path pays one latency instead of
      // two (#70).
      final (prefs, secrets) = await (
        SharedPreferences.getInstance(),
        SecureSettings.load(),
      ).wait;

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
      _hypothesisThreshold =
          prefs.getDouble(_keyHypothesisThreshold) ??
          defaultHypothesisThreshold;
      _micDeviceId = prefs.getString(_keyMicDeviceId) ?? '';
      _micDeviceLabel = prefs.getString(_keyMicDeviceLabel) ?? '';
      _micGain = normalizeMicGain(
        prefs.getDouble(_keyMicGain) ?? defaultMicGain,
      );
      _giving = await _loadGiving(prefs);
      _songSortOrder = SongSortOrder.fromString(
        prefs.getString(_keySongSortOrder),
      );
      // Synchronize runtime corrector state
      _syncTranscriptCorrector();
      _isLoaded = true;
      notifyListeners();
    } catch (e) {
      Logger.error('SettingsService init error: $e');
    }
  }

  Future<GivingDetails> _loadGiving(SharedPreferences prefs) async {
    final stored = prefs.getString(_keyGivingDetails);
    if (stored != null && stored.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(stored);
        if (decoded is Map) {
          final details = GivingDetails.fromJson(
            Map<String, dynamic>.from(decoded),
          );
          await _purgeRetiredGivingKeys(prefs);
          return details;
        }
      } catch (e) {
        Logger.warning('Could not read church giving details: $e');
      }
    }

    // One-time migration from the two earlier shapes: the brief bank form,
    // and the link-only form. Bank data wins because it is the more complete
    // record; a link alongside it is preserved for switching methods later.
    final legacyBank = prefs.getString(_keyLegacyGivingBankName)?.trim() ?? '';
    final legacyName =
        prefs.getString(_keyLegacyGivingAccountName)?.trim() ?? '';
    final legacyNumber =
        prefs.getString(_keyLegacyGivingAccountNumber)?.trim() ?? '';
    final legacyUrl = prefs.getString(_keyLegacyGivingUrl)?.trim() ?? '';

    GivingDetails migrated = const GivingDetails();
    if (legacyBank.isNotEmpty ||
        legacyName.isNotEmpty ||
        legacyNumber.isNotEmpty) {
      migrated = GivingDetails(
        method: GivingMethod.bank,
        bankName: legacyBank,
        accountName: legacyName,
        accountNumber: legacyNumber,
        link: legacyUrl,
      );
    } else if (legacyUrl.isNotEmpty) {
      migrated = GivingDetails(method: GivingMethod.link, link: legacyUrl);
    }

    if (migrated != const GivingDetails()) {
      try {
        final saved = await prefs.setString(
          _keyGivingDetails,
          jsonEncode(migrated.toJson()),
        );
        if (saved) await _purgeRetiredGivingKeys(prefs);
      } catch (e) {
        // Keep the old keys so the details survive another launch rather than
        // being dropped because one write failed.
        Logger.error('Could not migrate church giving details: $e');
        await prefs.remove(_keyLegacySupportUrl);
      }
    } else {
      await _purgeRetiredGivingKeys(prefs);
    }
    return migrated;
  }

  Future<void> _purgeRetiredGivingKeys(SharedPreferences prefs) async {
    await Future.wait([
      prefs.remove(_keyLegacySupportUrl),
      prefs.remove(_keyLegacyGivingAccountNumber),
      prefs.remove(_keyLegacyGivingAccountName),
      prefs.remove(_keyLegacyGivingBankName),
      prefs.remove(_keyLegacyGivingUrl),
    ]);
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

  /// Updates the hypothesis confidence threshold and persists immediately.
  set hypothesisThreshold(double value) {
    final clamped = value.clamp(0.0, 1.0);
    if (_hypothesisThreshold == clamped) return;
    _hypothesisThreshold = clamped;
    notifyListeners();
    unawaited(_saveDouble(_keyHypothesisThreshold, clamped));
  }

  /// Clamps an arbitrary value into the supported gain band.
  static double normalizeMicGain(double value) {
    if (value.isNaN) return defaultMicGain;
    return value.clamp(minMicGain, maxMicGain);
  }

  /// Updates the chosen microphone and persists immediately.
  void setMicDevice({required String id, required String label}) {
    if (_micDeviceId == id && _micDeviceLabel == label) return;
    _micDeviceId = id;
    _micDeviceLabel = label;
    notifyListeners();
    unawaited(_saveString(_keyMicDeviceId, id));
    unawaited(_saveString(_keyMicDeviceLabel, label));
  }

  /// Updates the input gain and persists immediately.
  set micGain(double value) {
    final clamped = normalizeMicGain(value);
    if (_micGain == clamped) return;
    _micGain = clamped;
    notifyListeners();
    unawaited(_saveDouble(_keyMicGain, clamped));
  }

  /// Saves the church's giving details. Empty details are allowed: the giving
  /// slide falls back to a simple thank-you rather than showing a half-filled
  /// bank card.
  set giving(GivingDetails value) {
    final normalized = value.normalized();
    if (_giving == normalized) return;
    _giving = normalized;
    notifyListeners();
    unawaited(_saveString(_keyGivingDetails, jsonEncode(normalized.toJson())));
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

  /// Updates the song library browse order and persists immediately.
  set songSortOrder(SongSortOrder value) {
    if (_songSortOrder == value) return;
    _songSortOrder = value;
    notifyListeners();
    unawaited(_saveString(_keySongSortOrder, value.id));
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
    double? hypothesisThreshold,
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
    if (hypothesisThreshold != null) {
      _hypothesisThreshold = hypothesisThreshold.clamp(0.0, 1.0);
    }

    _syncTranscriptCorrector();
    notifyListeners();

    await SecureSettings.save(
      deepgramApiKey: deepgramKey,
      correctionApiKey: correctionKey,
    );

    final prefs = await SharedPreferences.getInstance();
    // Each prefs write rewrites the whole backing file on Windows, so only
    // write the keys whose value actually changed (#77) — the common case is
    // saving after editing one field.
    final writes = <Future<void>>[
      if (prefs.getBool(_keyAutoPush) != _autoPush)
        prefs.setBool(_keyAutoPush, _autoPush),
      if (prefs.getString(_keyDefaultTranslation) != _defaultTranslation)
        prefs.setString(_keyDefaultTranslation, _defaultTranslation),
      if (prefs.getString(_keySearchTranslation) != _searchTranslation)
        prefs.setString(_keySearchTranslation, _searchTranslation),
      if (prefs.getString(_keyCorrectionBaseUrl) != _correctionBaseUrl)
        prefs.setString(_keyCorrectionBaseUrl, _correctionBaseUrl),
      if (prefs.getString(_keyCorrectionModel) != _correctionModel)
        prefs.setString(_keyCorrectionModel, _correctionModel),
      if (prefs.getBool(_keyCorrectionEnabled) != _correctionEnabled)
        prefs.setBool(_keyCorrectionEnabled, _correctionEnabled),
      if (prefs.getDouble(_keyHypothesisThreshold) != _hypothesisThreshold)
        prefs.setDouble(_keyHypothesisThreshold, _hypothesisThreshold),
    ];
    if (writes.isNotEmpty) {
      await Future.wait(writes);
    }
  }

  /// Awaits every background preference write started by this service. The
  /// window calls this before exiting so a setting changed right before close
  /// reaches disk; the loop also catches a write queued while waiting.
  Future<void> flushPendingWrites() async {
    while (_pendingWrites.isNotEmpty) {
      await Future.wait(List<Future<void>>.of(_pendingWrites));
    }
  }

  Future<void> _trackWrite(Future<void> write) {
    _pendingWrites.add(write);
    // The write helpers swallow their own errors, so this follow-up cannot
    // surface an unhandled error; it only clears the in-flight marker.
    unawaited(write.whenComplete(() => _pendingWrites.remove(write)));
    return write;
  }

  Future<void> _saveBool(String key, bool value) {
    return _trackWrite(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(key, value);
      } catch (e) {
        Logger.error('SettingsService save error ($key): $e');
      }
    }());
  }

  Future<void> _saveString(String key, String value) {
    return _trackWrite(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(key, value);
      } catch (e) {
        Logger.error('SettingsService save error ($key): $e');
      }
    }());
  }

  Future<void> _saveDouble(String key, double value) {
    return _trackWrite(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setDouble(key, value);
      } catch (e) {
        Logger.error('SettingsService save error ($key): $e');
      }
    }());
  }
}
