import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';

import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';
import 'sidebar_display_selector.dart';
import 'sidebar_translation_selector.dart';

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
  final bool isMultiScreen;
  final String activeTranslation;
  final ValueChanged<String>? onSelectTranslation;
  final List<Display> availableDisplays;
  final Display? selectedDisplay;
  final ValueChanged<Display>? onSelectDisplay;
  final VoidCallback? onRescanDisplays;

  const OperatorSidebar({
    super.key,
    required this.activeTab,
    required this.onSelectTab,
    required this.isMultiScreen,
    required this.activeTranslation,
    this.onSelectTranslation,
    this.availableDisplays = const [],
    this.selectedDisplay,
    this.onSelectDisplay,
    this.onRescanDisplays,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      width: 175,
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
          _buildNavButton(
            context,
            OperatorWorkspace.scriptures,
            'Scriptures',
            Icons.menu_book,
          ),
          const SizedBox(height: 4),
          _buildNavButton(
            context,
            OperatorWorkspace.songs,
            'Song Lyrics',
            Icons.library_music,
          ),
          const SizedBox(height: 4),
          _buildNavButton(
            context,
            OperatorWorkspace.serviceDeck,
            'Service Deck',
            Icons.dashboard_customize_outlined,
          ),
          const SizedBox(height: 4),
          _buildNavButton(
            context,
            OperatorWorkspace.media,
            'Media Library',
            Icons.perm_media_outlined,
          ),
          const SizedBox(height: 4),
          _buildNavButton(
            context,
            OperatorWorkspace.orderOfService,
            'Order of Service',
            Icons.format_list_numbered_rounded,
          ),

          const Spacer(),

          // Multi-Screen Status & Target Display Selector
          SidebarDisplaySelector(
            isMultiScreen: isMultiScreen,
            availableDisplays: availableDisplays,
            selectedDisplay: selectedDisplay,
            onSelectDisplay: onSelectDisplay,
            onRescanDisplays: onRescanDisplays,
          ),
          const SizedBox(height: 8),

          // Translation & Bible Status Switcher
          SidebarTranslationSelector(
            activeTranslation: activeTranslation,
            onSelectTranslation: onSelectTranslation,
          ),
        ],
      ),
    );
  }

  Widget _buildNavButton(
    BuildContext context,
    OperatorWorkspace workspace,
    String label,
    IconData icon,
  ) {
    final isActive = activeTab == workspace;
    final colors = context.colors;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => onSelectTab(workspace),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: isActive ? colors.primary : Colors.transparent,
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
                        : colors.foreground,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
