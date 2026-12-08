import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'logger.dart';

/// SSOT for copying a bundled asset database into app storage.
///
/// All three databases (Bible, Strong's, songs) used hand-copies of this
/// logic and had drifted: Strong's used `!=` while the others used an
/// upgrade-only `<` check. A newer on-disk copy could therefore be
/// overwritten by an older baked asset on downgrade / shared installs.
class AssetDbBootstrap {
  const AssetDbBootstrap._();

  /// True only when the local copy is missing, unreadable or older than the
  /// version baked into this build. Never downgrade a newer local copy.
  static bool needsCopy(File dbFile, File stampFile, int version) {
    if (!dbFile.existsSync()) return true;
    try {
      return int.parse(stampFile.readAsStringSync().trim()) < version;
    } catch (_) {
      return true;
    }
  }

  static Future<Uint8List> loadAsset(String assetKey) async {
    final data = await rootBundle.load(assetKey);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  static Future<Uint8List> copyAsset(String assetKey, File target) async {
    final bytes = await loadAsset(assetKey);
    await target.writeAsBytes(bytes, flush: true);
    return bytes;
  }

  static void writeStamp(File stampFile, int version) {
    try {
      stampFile.writeAsStringSync('$version', flush: true);
    } catch (e) {
      Logger.warning('Could not write asset DB stamp: $e');
    }
  }
}
