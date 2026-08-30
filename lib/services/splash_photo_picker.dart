import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';

import 'logger.dart';

/// Opens the OS file dialog for choosing an image and copies it to
/// the application support folder so the path persists across sessions.
/// Preserves the original filename; appends a numeric suffix on conflict.
Future<String?> pickAndStoreSplashPhoto() async {
  try {
    final typeGroup = const XTypeGroup(
      label: 'Images',
      extensions: ['png', 'jpg', 'jpeg', 'webp', 'bmp'],
    );
    final file = await openFile(acceptedTypeGroups: [typeGroup]);
    if (file == null) return null;

    final sourcePath = file.path;
    final docDir = await getApplicationSupportDirectory();
    final mediaDir = Directory('${docDir.path}${Platform.pathSeparator}splash');
    if (!mediaDir.existsSync()) {
      mediaDir.createSync(recursive: true);
    }

    final sourceName = file.name.isNotEmpty ? file.name : 'photo';
    final baseName = sourceName.contains('.')
        ? sourceName.substring(0, sourceName.lastIndexOf('.'))
        : sourceName;
    final ext = sourceName.contains('.')
        ? sourceName.substring(sourceName.lastIndexOf('.'))
        : '.png';

    var targetName = '$baseName$ext';
    var targetPath = '${mediaDir.path}${Platform.pathSeparator}$targetName';
    var counter = 1;
    while (File(targetPath).existsSync()) {
      targetName = '${baseName}_$counter$ext';
      targetPath = '${mediaDir.path}${Platform.pathSeparator}$targetName';
      counter++;
    }

    await File(sourcePath).copy(targetPath);
    return targetPath;
  } catch (e) {
    Logger.error('Failed to pick splash photo: $e');
    return null;
  }
}

Future<String?> pickAndStoreLogoPhoto() => pickAndStoreSplashPhoto();
