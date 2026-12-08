import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';
import '../../../services/display_service.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/shared/text_style_cache.dart';
import '../choose_screen_dialog.dart';

class SidebarDisplaySelector extends StatelessWidget {
  final bool isMultiScreen;
  final List<Display> availableDisplays;
  final Display? selectedDisplay;
  final ValueChanged<Display>? onSelectDisplay;
  final VoidCallback? onRescanDisplays;

  const SidebarDisplaySelector({
    super.key,
    required this.isMultiScreen,
    this.availableDisplays = const [],
    this.selectedDisplay,
    this.onSelectDisplay,
    this.onRescanDisplays,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final displayService = DisplayService.instance;

    return Theme(
      data: Theme.of(context).copyWith(
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
      ),
      child: PopupMenuButton<dynamic>(
        tooltip: '',
        offset: const Offset(0, -220),
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: colors.border.withAlpha(context.isDark ? 25 : 15),
          ),
        ),
        onSelected: (val) {
          if (val == '__choose_screen__') {
            ChooseScreenDialog.show(context);
          } else if (val == '__rescan__') {
            onRescanDisplays?.call();
          } else if (val is Display) {
            onSelectDisplay?.call(val);
          }
        },
        itemBuilder: (ctx) => _buildMenuItems(ctx),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.scaffoldBackground.withAlpha(
                context.isDark ? 100 : 20,
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: displayService.isProjectorActive
                    ? colors.emeraldLive.withAlpha(120)
                    : (isMultiScreen
                          ? colors.primary.withAlpha(80)
                          : colors.border.withAlpha(context.isDark ? 20 : 15)),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.desktop_windows,
                      size: 13,
                      color: displayService.isProjectorActive
                          ? colors.emeraldLive
                          : (isMultiScreen ? colors.primary : colors.textMuted),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        displayService.isProjectorActive
                            ? 'Projector On-Air'
                            : (isMultiScreen
                                  ? '${availableDisplays.length} Screens Active'
                                  : 'Single Monitor'),
                        style: OutfitStyle.get(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: displayService.isProjectorActive
                              ? colors.emeraldLive
                              : colors.textSecondary,
                        ),
                      ),
                    ),
                    Icon(Icons.unfold_more, size: 12, color: colors.textMuted),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  selectedDisplay != null
                      ? 'Target: ${selectedDisplay!.size.width.toInt()}x${selectedDisplay!.size.height.toInt()}'
                      : (isMultiScreen
                            ? 'Projector connected'
                            : 'Choose output screen...'),
                  style: OutfitStyle.get(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: displayService.isProjectorActive
                        ? colors.emeraldLive
                        : (isMultiScreen
                              ? colors.primary
                              : colors.textSecondary),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<PopupMenuEntry<dynamic>> _buildMenuItems(BuildContext context) {
    final colors = context.colors;
    final items = <PopupMenuEntry<dynamic>>[];

    items.add(
      PopupMenuItem<dynamic>(
        value: '__choose_screen__',
        height: 34,
        child: Row(
          children: [
            Icon(
              Icons.display_settings_rounded,
              size: 14,
              color: colors.goldPrimary,
            ),
            const SizedBox(width: 8),
            Text(
              'Choose Screen (Layout)...',
              style: OutfitStyle.get(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: colors.foreground,
              ),
            ),
          ],
        ),
      ),
    );
    items.add(const PopupMenuDivider());

    if (availableDisplays.isEmpty) {
      items.add(
        PopupMenuItem<dynamic>(
          enabled: false,
          child: Text(
            '1 Screen Detected',
            style: OutfitStyle.get(fontSize: 11, color: colors.textSecondary),
          ),
        ),
      );
    } else {
      for (int i = 0; i < availableDisplays.length; i++) {
        final d = availableDisplays[i];
        final isSelected =
            selectedDisplay != null &&
            displayIdentity(selectedDisplay!) == displayIdentity(d);
        final isSecondary = i > 0;
        final label = i == 0
            ? 'Display 1 (Primary Console)'
            : 'Display ${i + 1} (External Output)';
        final res = '${d.size.width.toInt()}x${d.size.height.toInt()}';

        items.add(
          PopupMenuItem<dynamic>(
            value: d,
            height: 38,
            child: Row(
              children: [
                Icon(
                  isSelected
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  size: 13,
                  color: isSelected
                      ? colors.emeraldLive
                      : colors.border.withAlpha(context.isDark ? 30 : 26),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: OutfitStyle.get(
                          fontSize: 11,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.w600,
                          color: isSelected
                              ? colors.emeraldLive
                              : colors.foreground,
                        ),
                      ),
                      Text(
                        res,
                        style: OutfitStyle.get(
                          fontSize: 9,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isSecondary)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: colors.emeraldLive.withAlpha(25),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Auto',
                      style: OutfitStyle.get(
                        fontSize: 8,
                        fontWeight: FontWeight.bold,
                        color: colors.emeraldLive,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      }
    }

    items.add(const PopupMenuDivider());
    items.add(
      PopupMenuItem<dynamic>(
        value: '__rescan__',
        height: 32,
        child: Row(
          children: [
            Icon(Icons.refresh, size: 12, color: colors.textSecondary),
            const SizedBox(width: 8),
            Text(
              'Rescan Displays',
              style: OutfitStyle.get(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );

    return items;
  }
}
