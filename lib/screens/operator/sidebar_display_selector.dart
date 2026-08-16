import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:screen_retriever/screen_retriever.dart';
import '../../services/theme_service.dart';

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
    final isDark = context.isDark;

    return Theme(
      data: Theme.of(context).copyWith(
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
      ),
      child: PopupMenuButton<dynamic>(
        tooltip: 'Select Output Display / Projector',
        offset: const Offset(0, -180),
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: isDark
                ? Colors.white.withAlpha(25)
                : Colors.black.withAlpha(15),
          ),
        ),
        onSelected: (val) {
          if (val == '__rescan__') {
            onRescanDisplays?.call();
          } else if (val is Display) {
            onSelectDisplay?.call(val);
          }
        },
        itemBuilder: (ctx) => _buildMenuItems(ctx, isDark),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF020617).withAlpha(100)
                  : Colors.black.withAlpha(8),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isMultiScreen
                    ? const Color(0xFF10B981).withAlpha(80)
                    : (isDark
                          ? Colors.white.withAlpha(20)
                          : Colors.black.withAlpha(15)),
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
                      color: isMultiScreen
                          ? const Color(0xFF10B981)
                          : Colors.amber,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        isMultiScreen
                            ? '${availableDisplays.length} Screens Active'
                            : 'Single Monitor',
                        style: GoogleFonts.outfit(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? Colors.white70
                              : const Color(0xFF334155),
                        ),
                      ),
                    ),
                    Icon(
                      Icons.unfold_more,
                      size: 12,
                      color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  selectedDisplay != null
                      ? 'Target: ${selectedDisplay!.size.width.toInt()}x${selectedDisplay!.size.height.toInt()}'
                      : (isMultiScreen
                            ? 'Projector connected'
                            : 'TV sub-window ready'),
                  style: GoogleFonts.outfit(
                    fontSize: 9,
                    color: isMultiScreen
                        ? const Color(0xFF10B981)
                        : (isDark ? Colors.white38 : const Color(0xFF64748B)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<PopupMenuEntry<dynamic>> _buildMenuItems(
    BuildContext context,
    bool isDark,
  ) {
    final items = <PopupMenuEntry<dynamic>>[];
    if (availableDisplays.isEmpty) {
      items.add(
        PopupMenuItem<dynamic>(
          enabled: false,
          child: Text(
            '1 Screen Detected',
            style: GoogleFonts.outfit(
              fontSize: 11,
              color: isDark ? Colors.white60 : const Color(0xFF64748B),
            ),
          ),
        ),
      );
    } else {
      for (int i = 0; i < availableDisplays.length; i++) {
        final d = availableDisplays[i];
        final isSelected = selectedDisplay?.id == d.id;
        final isSecondary = i > 0;
        final label = i == 0
            ? 'Display 1 (Primary)'
            : 'Display ${i + 1} (Projector/TV)';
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
                      ? const Color(0xFF10B981)
                      : (isDark ? Colors.white30 : Colors.black26),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: GoogleFonts.outfit(
                          fontSize: 11,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.w600,
                          color: isSelected
                              ? const Color(0xFF10B981)
                              : (isDark
                                    ? Colors.white
                                    : const Color(0xFF0F172A)),
                        ),
                      ),
                      Text(
                        res,
                        style: GoogleFonts.outfit(
                          fontSize: 9,
                          color: isDark
                              ? Colors.white38
                              : const Color(0xFF94A3B8),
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
                      color: const Color(0xFF10B981).withAlpha(25),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Auto',
                      style: GoogleFonts.outfit(
                        fontSize: 8,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF10B981),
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
            Icon(
              Icons.refresh,
              size: 12,
              color: isDark ? Colors.white60 : const Color(0xFF64748B),
            ),
            const SizedBox(width: 8),
            Text(
              'Rescan Displays',
              style: GoogleFonts.outfit(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : const Color(0xFF475569),
              ),
            ),
          ],
        ),
      ),
    );

    return items;
  }
}
