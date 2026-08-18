import 'dart:convert';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';

import '../../services/logger.dart';
import '../../widgets/glass_snackbar.dart';

/// Helper for managing and launching projector / TV display windows.
class OperatorWindowHelper {
  static bool _isLaunching = false;

  static Future<void> launchProjectorWindow({
    required BuildContext context,
    required Display? selectedDisplay,
    required List<Display> availableDisplays,
  }) async {
    if (_isLaunching) return;
    _isLaunching = true;
    try {
      final current = await WindowController.fromCurrentEngine();
      final existingWindows = await WindowController.getAll();

      // Check if a projector window is already open
      for (final wc in existingWindows) {
        if (wc.windowId != current.windowId) {
          await wc.show();
          if (context.mounted) {
            GlassSnackbar.show(
              context,
              type: SnackType.info,
              title: 'Projector Window Active',
              message: 'Brought existing TV display window to front.',
            );
          }
          return;
        }
      }

      final bool isMultiDisplay = availableDisplays.length > 1;
      final targetDisplay =
          selectedDisplay ??
          (isMultiDisplay
              ? availableDisplays[1]
              : (availableDisplays.isNotEmpty
                    ? availableDisplays.first
                    : null));

      final bool isExternal =
          isMultiDisplay && (targetDisplay != availableDisplays.first);

      final double targetX = isExternal
          ? (targetDisplay?.visiblePosition?.dx ?? 0.0)
          : 60.0;
      final double targetY = isExternal
          ? (targetDisplay?.visiblePosition?.dy ?? 0.0)
          : 60.0;
      final double targetW = isExternal
          ? (targetDisplay?.size.width ?? 1920.0)
          : 960.0;
      final double targetH = isExternal
          ? (targetDisplay?.size.height ?? 1080.0)
          : 540.0;

      final window = await WindowController.create(
        WindowConfiguration(
          arguments: json.encode({
            'route': '/tv',
            'isTv': true,
            'autoFullscreen': isExternal,
            'targetDisplayId': targetDisplay?.id,
            'targetX': targetX,
            'targetY': targetY,
            'targetWidth': targetW,
            'targetHeight': targetH,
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
    } finally {
      _isLaunching = false;
    }
  }
}
