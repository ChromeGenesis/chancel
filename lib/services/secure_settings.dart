import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'logger.dart';

/// Stores API keys in the platform's secure storage
/// (Keychain on macOS/iOS, Credential Manager/Keystore on Android, DPAPI on
/// Windows, libsecret on Linux) instead of plaintext SharedPreferences.
///
/// On first run after upgrading, any keys that were previously written to
/// SharedPreferences are migrated into secure storage and removed from prefs.
class SecureSettings {
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  /// False when the platform keyring is unavailable, so callers can warn that
  /// credentials are being kept in plaintext preferences instead.
  static bool secureStorageAvailable = true;

  static const String deepgramKey = 'chancel_deepgram_key';
  static const String correctionKey = 'chancel_correction_key';

  static Future<({String deepgramKey, String correctionKey})> load() async {
    final prefs = await SharedPreferences.getInstance();
    final legacyDeepgram = prefs.getString(deepgramKey);
    final legacyCorrection = prefs.getString(correctionKey);

    // The two DPAPI reads are independent — run them concurrently instead of
    // paying two serial round-trips on the pre-first-frame path (#70).
    final (secureDeepgram, secureCorrection) = await (
      _read(deepgramKey),
      _read(correctionKey),
    ).wait;

    // Prefer secure storage; fall back to any legacy plaintext value and
    // migrate it into secure storage on the first run after upgrading.
    final deepgram = await _resolve(
      prefs,
      deepgramKey,
      secureDeepgram,
      legacyDeepgram,
    );
    final correction = await _resolve(
      prefs,
      correctionKey,
      secureCorrection,
      legacyCorrection,
    );

    return (deepgramKey: deepgram, correctionKey: correction);
  }

  /// Writes both API keys. Empty values are written too so clearing a key
  /// in settings actually clears the stored secret.
  static Future<void> save({
    required String deepgramApiKey,
    required String correctionApiKey,
  }) async {
    await _write(deepgramKey, deepgramApiKey);
    await _write(correctionKey, correctionApiKey);
  }

  static Future<String?> _read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (e) {
      Logger.error('SecureSettings read failed for $key: $e');
      return null;
    }
  }

  /// Resolves a key to its value, migrating the legacy plaintext copy into
  /// secure storage when possible. The legacy prefs entry is only removed
  /// once the secure write succeeds, so a platform without working secure
  /// storage (e.g. Linux with no keyring) still keeps its value.
  static Future<String> _resolve(
    SharedPreferences prefs,
    String key,
    String? secure,
    String? legacy,
  ) async {
    if (secure != null) {
      // Already in secure storage; drop the stale plaintext copy if any.
      if (legacy != null) await prefs.remove(key);
      return secure;
    }
    final value = (legacy != null && legacy.isNotEmpty) ? legacy : '';
    final wrote = await _write(key, value);
    if (wrote && legacy != null) await prefs.remove(key);
    return value;
  }

  static Future<bool> _write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
      return true;
    } catch (e) {
      secureStorageAvailable = false;
      Logger.error('SecureSettings write failed for $key: $e');
      return false;
    }
  }
}
