import 'dart:convert';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';

import '../../services/logger.dart';
import '../../widgets/glass_snackbar.dart';

/// Helper for managing and launching projector / TV display windows.
class OperatorWindowHelper {
  static Future<void> launchProjectorWindow({
    required BuildContext context,
    required Display? selectedDisplay,
    required List<Display> availableDisplays,
  }) async {
    try {
      final targetDisplay =
          selectedDisplay ??
          (availableDisplays.length > 1
              ? availableDisplays[1]
              : (availableDisplays.isNotEmpty
                    ? availableDisplays.first
                    : null));

      final window = await WindowController.create(
        WindowConfiguration(
          arguments: json.encode({
            'route': '/tv',
            'isTv': true,
            'targetDisplayId': targetDisplay?.id,
            'targetX': targetDisplay?.visiblePosition?.dx ?? 0.0,
            'targetY': targetDisplay?.visiblePosition?.dy ?? 0.0,
            'targetWidth': targetDisplay?.size.width ?? 1920.0,
            'targetHeight': targetDisplay?.size.height ?? 1080.0,
          }),
        ),
      );

      await window.show();
      if (context.mounted) {
        GlassSnackbar.show(
          context,
          type: SnackType.success,
          title: 'Projector Window Launched',
          message:
              'TV display window opened on ${targetDisplay?.name ?? "external display"}.',
        );
      }
    } catch (e) {
      Logger.error('Error launching projector window: $e');
      if (context.mounted) {
        GlassSnackbar.show(
          context,
          type: SnackType.error,
          title: 'Projector Window Error',
          message: 'Failed to launch display window: $e',
        );
      }
    }
  }
}
