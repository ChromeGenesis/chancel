import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';

import '../../services/display_service.dart';
import 'choose_screen_dialog.dart';

/// Helper for managing and launching projector / TV display windows.
/// Routes to [DisplayService] as the Single Source of Truth (SSOT).
class OperatorWindowHelper {
  static bool get isProjectorWindowOpen =>
      DisplayService.instance.isProjectorActive;

  static Future<bool> isProjectorActive() =>
      DisplayService.instance.checkProjectorActive();

  static Future<bool> launchProjectorWindow({
    required BuildContext context,
    Display? selectedDisplay,
    List<Display>? availableDisplays,
  }) async {
    if (selectedDisplay != null) {
      DisplayService.instance.selectDisplay(selectedDisplay);
    }
    final wasOpen = DisplayService.instance.isProjectorActive;
    final success = await DisplayService.instance.toggleProjector(
      context: context,
    );
    // Only show dialog if it wasn't already open and launch failed (e.g. single screen)
    if (!success && !wasOpen && !DisplayService.instance.isProjectorActive) {
      if (context.mounted) {
        ChooseScreenDialog.show(context);
      }
    }
    return DisplayService.instance.isProjectorActive;
  }
}
