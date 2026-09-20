import 'package:flutter/material.dart';
import '../../services/theme_service.dart';
import 'hover_builder.dart';
import 'text_style_cache.dart';

/// Standard floating action pill button for operator decks (Service Deck, Media Library, etc.)
/// Features gold/primary hover accent, subtle glowing shadow, and an integrated keyboard shortcut badge.
class DeckFab extends StatelessWidget {
  final IconData icon;
  final String label;
  final String shortcut;
  final VoidCallback onPressed;

  const DeckFab({
    super.key,
    required this.icon,
    required this.label,
    required this.shortcut,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return HoverBuilder(
      builder: (context, isHovered) {
        return GestureDetector(
          onTap: onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: isHovered ? colors.textGold : colors.primary,
              borderRadius: BorderRadius.circular(21),
              border: Border.all(color: colors.primary, width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: colors.goldGlow,
                  blurRadius: isHovered ? 16 : 10,
                  offset: const Offset(0, 4),
                ),
                BoxShadow(
                  color: Colors.black.withAlpha(90),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 17, color: const Color(0xFF0A0A0A)),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: OutfitStyle.get(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0A0A0A),
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withAlpha(70),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: Colors.white.withAlpha(90),
                      width: 0.9,
                    ),
                  ),
                  child: Text(
                    shortcut,
                    style: OutfitStyle.get(
                      // Shortcut hints must stay legible at a glance during a
                      // live service — this badge sits on a saturated fill.
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: 0.4,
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
