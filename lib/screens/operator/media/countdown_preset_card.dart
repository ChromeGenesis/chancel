import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// Card showing countdown preset metadata with instant broadcast & edit actions.
class CountdownPresetCard extends StatelessWidget {
  final CountdownItem preset;
  final bool isCurrent;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  const CountdownPresetCard({
    super.key,
    required this.preset,
    required this.isCurrent,
    required this.onTap,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final durationStr =
        '${preset.totalSeconds ~/ 60}:${(preset.totalSeconds % 60).toString().padLeft(2, '0')}';

    return HoverBuilder(
      builder: (context, isHovered) {
        return GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isCurrent
                  ? colors.primary.withAlpha(isDark ? 40 : 50)
                  : colors.surface.withAlpha(isDark ? 120 : 160),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isCurrent
                    ? colors.primary
                    : isHovered
                    ? colors.border.withAlpha(isDark ? 55 : 40)
                    : colors.border.withAlpha(isDark ? 30 : 20),
                width: isCurrent ? 1.5 : 1.0,
              ),
              boxShadow: isCurrent
                  ? [
                      BoxShadow(
                        color: colors.goldGlow,
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primary.withAlpha(40),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: colors.primary.withAlpha(80),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        preset.style.toUpperCase(),
                        style: GoogleFonts.outfit(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: colors.primary,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    Text(
                      durationStr,
                      style: GoogleFonts.outfit(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: isCurrent
                            ? colors.primary
                            : (isDark ? Colors.white : Colors.black87),
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      preset.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.outfit(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      preset.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.outfit(
                        fontSize: 10,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isCurrent ? 'Broadcasting Now' : 'Click to Broadcast',
                      style: GoogleFonts.outfit(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: isCurrent ? colors.primary : colors.textMuted,
                      ),
                    ),
                    InkWell(
                      onTap: onEdit,
                      borderRadius: BorderRadius.circular(4),
                      child: Padding(
                        padding: const EdgeInsets.all(3.0),
                        child: Icon(
                          Icons.edit_outlined,
                          size: 14,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
