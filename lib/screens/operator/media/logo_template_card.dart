import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// Interactive card for selecting, editing, or deleting a saved church logo template.
class LogoTemplateCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final String description;
  final bool noPhoto;
  final bool isSelected;
  final bool isLive;
  final Widget preview;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;
  final String? badge;

  const LogoTemplateCard({
    super.key,
    required this.label,
    required this.icon,
    required this.description,
    required this.isSelected,
    required this.isLive,
    required this.preview,
    required this.onTap,
    required this.onEdit,
    this.onDelete,
    this.noPhoto = false,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return HoverBuilder(
      builder: (context, isHovered) {
        final borderColor = isLive
            ? colors.live
            : isSelected
            ? colors.goldPrimary
            : isHovered
            ? colors.border.withAlpha(context.isDark ? 80 : 50)
            : colors.border.withAlpha(context.isDark ? 30 : 20);

        return GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: colors.surface.withAlpha(context.isDark ? 120 : 180),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: borderColor,
                width: (isLive || isSelected) ? 1.5 : 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(
                    (isLive || isSelected) ? 140 : 80,
                  ),
                  blurRadius: (isLive || isSelected) ? 10 : 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header row: icon, label, badges
                Row(
                  children: [
                    Icon(icon, size: 12, color: colors.goldPrimary),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        label.toUpperCase(),
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.bold,
                          fontSize: 9,
                          letterSpacing: 0.3,
                          color: Colors.white,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (badge != null)
                      _InlineBadge(text: badge!),
                    if (isLive)
                      const LiveBadge.live()
                    else if (isSelected)
                      const ArmedBadge(),
                  ],
                ),
                const SizedBox(height: 4),
                // Preview
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFF111827), Color(0xFF030712)],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                      borderRadius: BorderRadius.all(Radius.circular(8)),
                    ),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: preview,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                // Bottom row: concise description + action buttons
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        description,
                        style: GoogleFonts.outfit(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w500,
                          color: noPhoto
                              ? colors.goldPrimary
                              : colors.textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (onDelete != null && isHovered) ...[
                      GestureDetector(
                        onTap: onDelete,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: colors.roseDanger.withAlpha(30),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.delete_outline,
                            size: 11,
                            color: colors.roseDanger,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    GestureDetector(
                      onTap: onEdit,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: isHovered
                              ? colors.primary.withAlpha(60)
                              : colors.primary.withAlpha(25),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isHovered
                                ? colors.primary
                                : colors.primary.withAlpha(80),
                            width: 0.8,
                          ),
                        ),
                        child: Icon(Icons.edit, size: 11.5, color: colors.primary),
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

/// "New Template" action tile in the logo grid.
class NewLogoTemplateCard extends StatelessWidget {
  final VoidCallback onTap;

  const NewLogoTemplateCard({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return HoverBuilder(
      builder: (context, isHovered) {
        return GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: colors.surface.withAlpha(context.isDark ? 120 : 180),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isHovered
                    ? colors.border.withAlpha(context.isDark ? 80 : 50)
                    : colors.border.withAlpha(context.isDark ? 30 : 20),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(isHovered ? 110 : 80),
                  blurRadius: isHovered ? 8 : 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: colors.primary.withAlpha(isHovered ? 45 : 30),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: colors.primary.withAlpha(isHovered ? 130 : 90),
                    ),
                  ),
                  child: Icon(Icons.add, color: colors.primary, size: 18),
                ),
                const SizedBox(height: 8),
                Text(
                  'NEW',
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.bold,
                    fontSize: 9,
                    letterSpacing: 0.4,
                    color: Colors.white,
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

/// A generic small text pill badge (e.g. "DEFAULT", "CUSTOM").
/// Private to this file — not the live-status badge.
class _InlineBadge extends StatelessWidget {
  final String text;

  const _InlineBadge({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 4),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(26),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: Colors.white.withAlpha(40)),
      ),
      child: Text(
        text,
        style: GoogleFonts.outfit(
          fontSize: 7,
          fontWeight: FontWeight.w900,
          color: Colors.white70,
        ),
      ),
    );
  }
}
