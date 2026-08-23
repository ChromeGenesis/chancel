import 'package:flutter/material.dart';

import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// Clean visual card for selecting, editing, or deleting a saved church splash template.
class SplashTemplateCard extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final String? description;
  final bool noPhoto;
  final bool isSelected;
  final bool isLive;
  final Widget preview;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;
  final String? badge;

  const SplashTemplateCard({
    super.key,
    this.label,
    this.icon,
    this.description,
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
                    ? colors.border.withAlpha(context.isDark ? 90 : 60)
                    : colors.border.withAlpha(context.isDark ? 35 : 20);

        return GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            decoration: BoxDecoration(
              color: colors.surface.withAlpha(context.isDark ? 120 : 180),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: borderColor,
                width: (isLive || isSelected) ? 1.6 : 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(
                    (isLive || isSelected) ? 140 : 70,
                  ),
                  blurRadius: (isLive || isSelected) ? 12 : 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Full-frame template preview
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFF111827), Color(0xFF030712)],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: preview,
                        ),
                      ),
                    ),
                  ),

                  // Top-right Live / Armed status badge
                  Positioned(
                    top: 7,
                    right: 7,
                    child: isLive
                        ? const LiveBadge.live()
                        : isSelected
                            ? const ArmedBadge()
                            : const SizedBox.shrink(),
                  ),

                  // Bottom-right floating action buttons (Edit & Delete)
                  Positioned(
                    bottom: 6,
                    right: 6,
                    child: AnimatedOpacity(
                      opacity: isHovered ? 1.0 : (isSelected ? 0.85 : 0.0),
                      duration: const Duration(milliseconds: 150),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (onDelete != null) ...[
                            GestureDetector(
                              onTap: onDelete,
                              child: Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: colors.surface.withAlpha(220),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: colors.roseDanger.withAlpha(120),
                                    width: 0.8,
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Colors.black45,
                                      blurRadius: 4,
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  Icons.delete_outline,
                                  size: 13,
                                  color: colors.roseDanger,
                                ),
                              ),
                            ),
                            const SizedBox(width: 5),
                          ],
                          GestureDetector(
                            onTap: onEdit,
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: colors.surface.withAlpha(220),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: colors.goldPrimary.withAlpha(140),
                                  width: 0.8,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black45,
                                    blurRadius: 4,
                                  ),
                                ],
                              ),
                              child: Icon(
                                Icons.edit_outlined,
                                size: 13,
                                color: colors.goldPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// "New Template" action tile in the splash grid.
class NewSplashTemplateCard extends StatelessWidget {
  final VoidCallback onTap;

  const NewSplashTemplateCard({super.key, required this.onTap});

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
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isHovered
                    ? colors.border.withAlpha(context.isDark ? 90 : 60)
                    : colors.border.withAlpha(context.isDark ? 35 : 20),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(isHovered ? 110 : 70),
                  blurRadius: isHovered ? 8 : 5,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: colors.primary.withAlpha(isHovered ? 50 : 30),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.primary.withAlpha(isHovered ? 140 : 90),
                    ),
                  ),
                  child: Icon(Icons.add, color: colors.primary, size: 20),
                ),
                const SizedBox(height: 8),
                Text(
                  'NEW TEMPLATE',
                  style: OutfitStyle.get(
                    fontWeight: FontWeight.bold,
                    fontSize: 9.5,
                    letterSpacing: 0.5,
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

typedef LogoTemplateCard = SplashTemplateCard;
typedef NewLogoTemplateCard = NewSplashTemplateCard;
