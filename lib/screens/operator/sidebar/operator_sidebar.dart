import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';

import '../../../services/sidebar_layout_service.dart';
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

/// One workspace destination, declared once so the expanded column and the
/// collapsed rail can never drift apart (they used to be two hand-written
/// lists that had to be kept in sync by eye).
typedef _Destination = ({OperatorWorkspace workspace, String label, IconData icon});

const List<_Destination> _destinations = [
  (
    workspace: OperatorWorkspace.scriptures,
    label: 'Scriptures',
    icon: Icons.menu_book,
  ),
  (
    workspace: OperatorWorkspace.songs,
    label: 'Song Lyrics',
    icon: Icons.library_music,
  ),
  (
    workspace: OperatorWorkspace.serviceDeck,
    label: 'Service Deck',
    icon: Icons.dashboard_customize_outlined,
  ),
  (
    workspace: OperatorWorkspace.media,
    label: 'Media Library',
    icon: Icons.perm_media_outlined,
  ),
  (
    workspace: OperatorWorkspace.orderOfService,
    label: 'Order of Service',
    icon: Icons.format_list_numbered_rounded,
  ),
];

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
    final layout = SidebarLayoutService.instance;

    return AnimatedBuilder(
      animation: layout,
      builder: (context, _) {
        final isCollapsed = layout.isCollapsed;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: layout.width,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isCollapsed ? 6 : 10,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: colors.surface.withAlpha(context.isDark ? 120 : 180),
                  border: Border(
                    right: BorderSide(
                      color: colors.border.withAlpha(context.isDark ? 20 : 15),
                    ),
                  ),
                ),
                child: isCollapsed
                    ? _SidebarRail(
                        activeTab: activeTab,
                        onSelectTab: onSelectTab,
                        selectedDisplay: selectedDisplay,
                        onExpand: () => layout.setCollapsed(false),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Section Heading + collapse affordance
                          Row(
                            children: [
                              const Expanded(
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  child: SectionLabel('WORKSPACES'),
                                ),
                              ),
                              _CollapseButton(
                                icon: Icons.chevron_left_rounded,
                                tooltip: 'Collapse sidebar (Ctrl+B)',
                                onTap: () => layout.setCollapsed(true),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),

                          // Nav Buttons
                          for (final d in _destinations) ...[
                            _SidebarNavButton(
                              workspace: d.workspace,
                              label: d.label,
                              icon: d.icon,
                              activeTab: activeTab,
                              onSelectTab: onSelectTab,
                            ),
                            const SizedBox(height: 4),
                          ],
                          const SizedBox(height: 12),

                          // Divider between Workspaces and Schedule
                          _SidebarDivider(),
                          const SizedBox(height: 12),

                          // Schedule Tray (Drag & Drop Target)
                          Expanded(
                            child: SidebarScheduleTray(
                              onRevealLiveItem: onRevealLiveItem,
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Divider between Schedule and Displays
                          _SidebarDivider(),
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
              ),
            ),

            // Drag strip: the sidebar's right edge is draggable between
            // [SidebarLayoutService.minExpandedWidth] and [maxExpandedWidth].
            _SidebarResizeHandle(service: layout, enabled: !isCollapsed),
          ],
        );
      },
    );
  }
}

class _SidebarDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Container(
        height: 1,
        color: context.colors.border.withAlpha(context.isDark ? 25 : 18),
      ),
    );
  }
}

/// Icon-only sidebar: same destinations, no labels, tooltips on hover.
class _SidebarRail extends StatelessWidget {
  final OperatorWorkspace activeTab;
  final ValueChanged<OperatorWorkspace> onSelectTab;
  final Display? selectedDisplay;
  final VoidCallback onExpand;

  const _SidebarRail({
    required this.activeTab,
    required this.onSelectTab,
    required this.selectedDisplay,
    required this.onExpand,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      children: [
        const SizedBox(height: 2),
        _CollapseButton(
          icon: Icons.chevron_right_rounded,
          tooltip: 'Expand sidebar (Ctrl+B)',
          onTap: onExpand,
        ),
        const SizedBox(height: 12),
        for (final d in _destinations) ...[
          _RailNavButton(
            icon: d.icon,
            label: d.label,
            isActive: activeTab == d.workspace,
            onTap: () => onSelectTab(d.workspace),
          ),
          const SizedBox(height: 6),
        ],
        const Spacer(),
        // The run sheet itself does not fit in a rail; the monitor stays a
        // click away, which is the honest affordance rather than a squashed
        // tray nobody can fire from.
        Tooltip(
          message: selectedDisplay == null
              ? 'Expand for the run sheet'
              : 'Output: ${selectedDisplay!.name}\nExpand for the run sheet',
          child: HoverBuilder(
            builder: (context, isHovered) => GestureDetector(
              onTap: onExpand,
              child: Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isHovered
                      ? colors.border.withAlpha(context.isDark ? 25 : 18)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  Icons.desktop_windows_outlined,
                  size: 16,
                  color: colors.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Chevron that folds the sidebar. Shared by the expanded header and the rail
/// so both ends of the toggle look and behave the same.
class _CollapseButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _CollapseButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Tooltip(
      message: tooltip,
      child: HoverBuilder(
        builder: (context, isHovered) => GestureDetector(
          onTap: onTap,
          child: Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isHovered
                  ? colors.border.withAlpha(context.isDark ? 25 : 18)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              icon,
              size: 16,
              color: isHovered ? colors.textPrimary : colors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

class _RailNavButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _RailNavButton({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Tooltip(
      message: label,
      child: HoverBuilder(
        builder: (context, isHovered) => GestureDetector(
          onTap: onTap,
          child: Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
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
            child: Icon(
              icon,
              size: 16,
              color: isActive
                  ? colors.scaffoldBackground
                  : isHovered
                  ? colors.textPrimary
                  : colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Right-edge drag strip. 6 px of hit target with a 1 px hairline that lights
/// up on hover, so the affordance exists without adding a permanent border.
class _SidebarResizeHandle extends StatefulWidget {
  final SidebarLayoutService service;
  final bool enabled;

  const _SidebarResizeHandle({required this.service, required this.enabled});

  @override
  State<_SidebarResizeHandle> createState() => _SidebarResizeHandleState();
}

class _SidebarResizeHandleState extends State<_SidebarResizeHandle> {
  double _dragStartWidth = 0;
  double _dragDelta = 0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    if (!widget.enabled) return const SizedBox(width: 6);

    return MouseRegion(
      cursor: SystemMouseCursors.resizeLeftRight,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) {
          _dragStartWidth = widget.service.expandedWidth;
          _dragDelta = 0;
        },
        onHorizontalDragUpdate: (details) {
          _dragDelta += details.delta.dx;
          widget.service.setWidth(_dragStartWidth + _dragDelta);
        },
        onHorizontalDragEnd: (_) => widget.service.commit(),
        onHorizontalDragCancel: () => widget.service.commit(),
        onDoubleTap: widget.service.resetWidth,
        child: Tooltip(
          message:
              'Drag to resize · double-click to reset '
              '(${SidebarLayoutService.defaultExpandedWidth.toInt()} px)',
          child: HoverBuilder(
            builder: (context, isHovered) => SizedBox(
              width: 6,
              child: Center(
                child: Container(
                  width: 2,
                  decoration: BoxDecoration(
                    color: isHovered
                        ? colors.primary.withAlpha(160)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
        ),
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
