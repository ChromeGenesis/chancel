import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Opens a native file dialog for an image and copies the chosen file into
/// the app's support directory as `logo_photo<ext>`. Storing a copy — rather
/// than the original absolute path — means the logo keeps working even if the
/// user later moves or deletes the source image.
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
    final dir = await getApplicationSupportDirectory();
    final target = File('${dir.path}${Platform.pathSeparator}logo_photo$ext');
    await File(file.path).copy(target.path);
    return target.path;
  } catch (e) {
    debugPrint('Error storing logo photo: $e');
    return null;
  }
}
