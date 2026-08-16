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
    final isDark = context.isDark;

    return Container(
      width: 175,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0F172A).withAlpha(120)
            : Colors.white.withAlpha(180),
        border: Border(
          right: BorderSide(
            color: isDark
                ? Colors.white.withAlpha(20)
                : Colors.black.withAlpha(15),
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
                color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
              ),
            ),
          ),
          const SizedBox(height: 6),

          // Nav Buttons
          _buildNavButton(context, 'scriptures', 'Scriptures', Icons.menu_book),
          const SizedBox(height: 4),
          _buildNavButton(context, 'ai', 'AI Speech', Icons.graphic_eq),
          const SizedBox(height: 4),
          _buildNavButton(context, 'songs', 'Song Lyrics', Icons.library_music),
          const SizedBox(height: 4),
          _buildNavButton(context, 'media', 'Media Deck', Icons.slideshow),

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
    final isDark = context.isDark;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => onSelectTab(id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: isActive
                ? const Color(0xFFF59E0B)
                : (isDark
                      ? Colors.white.withAlpha(0)
                      : Colors.black.withAlpha(0)),
            borderRadius: BorderRadius.circular(10),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: const Color(0xFFF59E0B).withAlpha(80),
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
                    ? const Color(0xFF0F172A)
                    : (isDark ? Colors.white70 : const Color(0xFF475569)),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  color: isActive
                      ? const Color(0xFF0F172A)
                      : (isDark ? Colors.white : const Color(0xFF0F172A)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
