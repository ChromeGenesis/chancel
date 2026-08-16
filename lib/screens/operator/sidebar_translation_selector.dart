import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/theme_service.dart';

class SidebarTranslationSelector extends StatelessWidget {
  final String activeTranslation;
  final ValueChanged<String>? onSelectTranslation;

  const SidebarTranslationSelector({
    super.key,
    required this.activeTranslation,
    this.onSelectTranslation,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;

    return Theme(
      data: Theme.of(context).copyWith(
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
      ),
      child: PopupMenuButton<String>(
        tooltip: 'Switch Bible Translation',
        offset: const Offset(0, -220),
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: isDark
                ? Colors.white.withAlpha(25)
                : Colors.black.withAlpha(15),
          ),
        ),
        onSelected: onSelectTranslation,
        itemBuilder: (ctx) => [
          _buildTranslationItem(
            ctx,
            'KJV',
            'King James Version',
            'Offline',
            isDark,
          ),
          _buildTranslationItem(
            ctx,
            'NIV',
            'New International Version',
            'Online',
            isDark,
          ),
          _buildTranslationItem(
            ctx,
            'ESV',
            'English Standard Version',
            'Online',
            isDark,
          ),
          _buildTranslationItem(
            ctx,
            'NKJV',
            'New King James Version',
            'Online',
            isDark,
          ),
          _buildTranslationItem(
            ctx,
            'NLT',
            'New Living Translation',
            'Online',
            isDark,
          ),
          _buildTranslationItem(
            ctx,
            'WEB',
            'World English Bible',
            'Online',
            isDark,
          ),
        ],
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF020617).withAlpha(100)
                  : Colors.black.withAlpha(8),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark
                    ? const Color(0xFFF59E0B).withAlpha(70)
                    : const Color(0xFFF59E0B).withAlpha(110),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.bolt, size: 13, color: Color(0xFFF59E0B)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Bible: $activeTranslation',
                    style: GoogleFonts.outfit(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFFF59E0B),
                    ),
                  ),
                ),
                Icon(
                  Icons.unfold_more,
                  size: 13,
                  color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  PopupMenuItem<String> _buildTranslationItem(
    BuildContext context,
    String code,
    String label,
    String badge,
    bool isDark,
  ) {
    final isSelected = activeTranslation == code;
    return PopupMenuItem<String>(
      value: code,
      height: 36,
      child: Row(
        children: [
          Icon(
            isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 13,
            color: isSelected
                ? const Color(0xFFF59E0B)
                : (isDark ? Colors.white30 : Colors.black26),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              code,
              style: GoogleFonts.outfit(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                color: isSelected
                    ? const Color(0xFFF59E0B)
                    : (isDark ? Colors.white : const Color(0xFF0F172A)),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
            decoration: BoxDecoration(
              color: badge == 'Offline'
                  ? const Color(0xFF10B981).withAlpha(30)
                  : (isDark
                        ? Colors.white.withAlpha(15)
                        : Colors.black.withAlpha(10)),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              badge,
              style: GoogleFonts.outfit(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: badge == 'Offline'
                    ? const Color(0xFF10B981)
                    : (isDark ? Colors.white60 : const Color(0xFF64748B)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
