import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';

import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';
import 'display_selector.dart';
import 'schedule_tray.dart';

enum OperatorWorkspace {
  scriptures,
  songs,
  serviceDeck,
  media,
  orderOfService,
}

class OperatorSidebar extends StatelessWidget {
  final OperatorWorkspace activeTab;
  final ValueChanged<OperatorWorkspace> onSelectTab;

  /// Optional "open what's on air in its own workspace" action, forwarded to
  /// the schedule tray's live cue. Null hides the affordance.
  final VoidCallback? onRevealLiveItem;
  final bool isMultiScreen;
  final List<Display> availableDisplays;
  final Display? selectedDisplay;
  final ValueChanged<Display>? onSelectDisplay;
  final VoidCallback? onRescanDisplays;

  const OperatorSidebar({
    super.key,
    required this.activeTab,
    required this.onSelectTab,
    this.onRevealLiveItem,
    required this.isMultiScreen,
    this.availableDisplays = const [],
    this.selectedDisplay,
    this.onSelectDisplay,
    this.onRescanDisplays,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      width: 196,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: colors.surface.withAlpha(context.isDark ? 120 : 180),
        border: Border(
          right: BorderSide(
            color: colors.border.withAlpha(context.isDark ? 20 : 15),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Heading
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: SectionLabel('WORKSPACES'),
          ),
          const SizedBox(height: 6),

          // Nav Buttons
          _SidebarNavButton(
            workspace: OperatorWorkspace.scriptures,
            label: 'Scriptures',
            icon: Icons.menu_book,
            activeTab: activeTab,
            onSelectTab: onSelectTab,
          ),
          const SizedBox(height: 4),
          _SidebarNavButton(
            workspace: OperatorWorkspace.songs,
            label: 'Song Lyrics',
            icon: Icons.library_music,
            activeTab: activeTab,
            onSelectTab: onSelectTab,
          ),
          const SizedBox(height: 4),
          _SidebarNavButton(
            workspace: OperatorWorkspace.serviceDeck,
            label: 'Service Deck',
            icon: Icons.dashboard_customize_outlined,
            activeTab: activeTab,
            onSelectTab: onSelectTab,
          ),
          const SizedBox(height: 4),
          _SidebarNavButton(
            workspace: OperatorWorkspace.media,
            label: 'Media Library',
            icon: Icons.perm_media_outlined,
            activeTab: activeTab,
            onSelectTab: onSelectTab,
          ),
          const SizedBox(height: 4),
          _SidebarNavButton(
            workspace: OperatorWorkspace.orderOfService,
            label: 'Order of Service',
            icon: Icons.format_list_numbered_rounded,
            activeTab: activeTab,
            onSelectTab: onSelectTab,
          ),
          const SizedBox(height: 16),

          // Divider between Workspaces and Schedule
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Container(
              height: 1,
              color: colors.border.withAlpha(context.isDark ? 25 : 18),
            ),
          ),
          const SizedBox(height: 12),

          // Schedule Tray (Drag & Drop Target)
          Expanded(
            child: SidebarScheduleTray(onRevealLiveItem: onRevealLiveItem),
          ),
          const SizedBox(height: 12),

          // Divider between Schedule and Displays
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Container(
              height: 1,
              color: colors.border.withAlpha(context.isDark ? 25 : 18),
            ),
          ),
          const SizedBox(height: 10),

          // Multi-Screen Status & Target Display Selector
          SidebarDisplaySelector(
            isMultiScreen: isMultiScreen,
            availableDisplays: availableDisplays,
            selectedDisplay: selectedDisplay,
            onSelectDisplay: onSelectDisplay,
            onRescanDisplays: onRescanDisplays,
          ),
        ],
      ),
    );
  }
}

class _SidebarNavButton extends StatelessWidget {
  final OperatorWorkspace workspace;
  final OperatorWorkspace activeTab;
  final String label;
  final IconData icon;
  final ValueChanged<OperatorWorkspace> onSelectTab;

  const _SidebarNavButton({
    required this.workspace,
    required this.activeTab,
    required this.label,
    required this.icon,
    required this.onSelectTab,
  });

  @override
  Widget build(BuildContext context) {
    final isActive = activeTab == workspace;
    final colors = context.colors;
    final isDark = context.isDark;

    return HoverBuilder(
      builder: (context, isHovered) {
        return GestureDetector(
          onTap: () => onSelectTab(workspace),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: isActive
                  ? colors.primary
                  : isHovered
                      ? colors.border.withAlpha(isDark ? 25 : 18)
                      : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              boxShadow: isActive
                  ? [
                      BoxShadow(
                        color: colors.primary.withAlpha(80),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: isActive
                      ? colors.scaffoldBackground
                      : isHovered
                          ? colors.textPrimary
                          : colors.textSecondary,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OutfitStyle.get(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: isActive
                          ? colors.scaffoldBackground
                          : isHovered
                              ? colors.textPrimary
                              : colors.foreground,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
