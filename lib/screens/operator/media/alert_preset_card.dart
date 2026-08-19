import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// Card showing alert preset metadata with 1-click broadcast & edit actions.
///
/// Icon and color mappings have been moved to [AlertItem.iconForName] and
/// [AlertItem.colorForStyle] — this widget only renders, it no longer
/// owns the mapping logic.
class AlertPresetCard extends StatelessWidget {
  final AlertItem preset;
  final bool isCurrent;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  const AlertPresetCard({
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
    final accentColor = AlertItem.colorForStyle(preset.style);

    return HoverBuilder(
      builder: (context, isHovered) {
        return GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isCurrent
                  ? accentColor.withAlpha(isDark ? 40 : 50)
                  : colors.surface.withAlpha(isDark ? 120 : 160),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isCurrent
                    ? accentColor
                    : isHovered
                    ? colors.border.withAlpha(isDark ? 55 : 40)
                    : colors.border.withAlpha(isDark ? 30 : 20),
                width: isCurrent ? 1.5 : 1.0,
              ),
              boxShadow: isCurrent
                  ? [
                      BoxShadow(
                        color: accentColor.withAlpha(100),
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
                // ── Header Tag ──────────────────────────────────────────
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: accentColor.withAlpha(35),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: accentColor.withAlpha(80),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            AlertItem.iconForName(preset.iconName),
                            size: 11,
                            color: accentColor,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            preset.category.toUpperCase(),
                            style: GoogleFonts.outfit(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: accentColor,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      preset.loopCount == 0 ? '∞' : '${preset.loopCount}x',
                      style: GoogleFonts.outfit(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: isCurrent ? accentColor : colors.textMuted,
                      ),
                    ),
                  ],
                ),

                // ── Alert Message Snippet ───────────────────────────────
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    preset.text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.outfit(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                      color: colors.textPrimary,
                    ),
                  ),
                ),

                // ── Bottom Action Row ───────────────────────────────────
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isCurrent ? 'Broadcasting Now' : 'Click to Broadcast',
                      style: GoogleFonts.outfit(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: isCurrent ? accentColor : colors.textMuted,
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
