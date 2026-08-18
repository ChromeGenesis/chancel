import 'dart:io';
import 'package:path_provider/path_provider.dart';

/// Single source of truth (SSOT) for application filesystem directories and cache paths.
class AppStorage {
  AppStorage._();

  static Directory? _supportDir;
  static Directory? _videoThumbsDir;

  /// Returns the base application support directory.
  static Future<Directory> getSupportDirectory() async {
    if (_supportDir != null) return _supportDir!;
    try {
      _supportDir = await getApplicationSupportDirectory();
    } catch (_) {
      _supportDir = Directory(
        '${Directory.systemTemp.path}${Platform.pathSeparator}rhema_support',
      );
    }
    if (!_supportDir!.existsSync()) {
      await _supportDir!.create(recursive: true);
    }
    return _supportDir!;
  }

  /// Returns the directory used for caching video thumbnails.
  static Future<Directory> getVideoThumbsDirectory() async {
    if (_videoThumbsDir != null) return _videoThumbsDir!;
    final base = await getSupportDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}video_thumbs');
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    _videoThumbsDir = dir;
    return _videoThumbsDir!;
  }

  /// Returns the cached thumbnail target file for a given video path.
  static Future<File> getVideoThumbnailFile(String videoPath) async {
    final dir = await getVideoThumbsDirectory();
    final hash = videoPath.hashCode.abs().toString();
    return File('${dir.path}${Platform.pathSeparator}$hash.jpg');
  }
}
