import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:screen_retriever/screen_retriever.dart';

import '../../services/theme_service.dart';
import 'sidebar_display_selector.dart';
import 'sidebar_translation_selector.dart';

class OperatorSidebar extends StatelessWidget {
  final String activeTab;
  final ValueChanged<String> onSelectTab;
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Text(
              'WORKSPACES',
              style: GoogleFonts.outfit(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: colors.textMuted,
              ),
            ),
          ),
          const SizedBox(height: 6),

          // Nav Buttons
          _buildNavButton(context, 'scriptures', 'Scriptures', Icons.menu_book),
          const SizedBox(height: 4),
          _buildNavButton(context, 'songs', 'Song Lyrics', Icons.library_music),
          const SizedBox(height: 4),
          _buildNavButton(
            context,
            'service_deck',
            'Service Deck',
            Icons.dashboard_customize_outlined,
          ),
          const SizedBox(height: 4),
          _buildNavButton(
            context,
            'media',
            'Media Library',
            Icons.perm_media_outlined,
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
    String id,
    String label,
    IconData icon,
  ) {
    final isActive = activeTab == id;
    final colors = context.colors;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => onSelectTab(id),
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
                  style: GoogleFonts.outfit(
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
