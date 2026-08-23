import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';

import 'logger.dart';

/// Opens the OS file dialog for choosing an image and copies it to
/// the application support folder so the path persists across sessions.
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

    final ext = sourcePath.contains('.') ? sourcePath.substring(sourcePath.lastIndexOf('.')) : '.png';
    final fileName = 'splash_${DateTime.now().millisecondsSinceEpoch}$ext';
    final targetPath = '${mediaDir.path}${Platform.pathSeparator}$fileName';
    await File(sourcePath).copy(targetPath);
    return targetPath;
  } catch (e) {
    Logger.error('Failed to pick splash photo: $e');
    return null;
  }
}

Future<String?> pickAndStoreLogoPhoto() => pickAndStoreSplashPhoto();
