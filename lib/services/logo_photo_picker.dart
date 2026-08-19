import 'dart:io';
import 'package:file_selector/file_selector.dart';

import 'app_storage.dart';
import 'logger.dart';

/// Opens a native file dialog for an image and copies the chosen file into
/// the app's support directory. Storing a copy — rather than the original
/// absolute path — means the photo keeps working even if the user later moves
/// or deletes the source image.
///
/// Returns the stored absolute path, or null if the user cancelled.
Future<String?> pickAndStoreLogoPhoto() async {
  const typeGroup = XTypeGroup(
    label: 'Images',
    extensions: ['png', 'jpg', 'jpeg', 'bmp', 'webp', 'gif', 'avif'],
  );
  final file = await openFile(acceptedTypeGroups: const [typeGroup]);
  if (file == null) return null;

  try {
    final ext = file.name.contains('.')
        ? file.name.substring(file.name.lastIndexOf('.'))
        : '.png';
    final dir = await AppStorage.getSupportDirectory();
    final photosDir = Directory('${dir.path}${Platform.pathSeparator}photos');
    if (!photosDir.existsSync()) {
      await photosDir.create(recursive: true);
    }
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final target = File('${photosDir.path}${Platform.pathSeparator}photo_$timestamp$ext');
    await File(file.path).copy(target.path);
    return target.path;
  } catch (e) {
    Logger.error('Error storing photo: $e');
    return null;
  }
}
