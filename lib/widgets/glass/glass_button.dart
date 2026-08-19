import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/theme_service.dart';
import '../shared/hover_builder.dart';

/// A sleek frosted glass button with glow & hover animations.
class GlassButton extends StatelessWidget {
  final Widget? icon;
  final String label;
  final VoidCallback? onPressed;
  final Color? color;
  final Color? textColor;
  final bool isPrimary;
  final bool isDanger;
  final bool isSuccess;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final double fontSize;

  const GlassButton({
    super.key,
    this.icon,
    required this.label,
    this.onPressed,
    this.color,
    this.textColor,
    this.isPrimary = false,
    this.isDanger = false,
    this.isSuccess = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
    this.borderRadius = 10.0,
    this.fontSize = 12.0,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return HoverBuilder(
      cursor: onPressed != null ? SystemMouseCursors.click : MouseCursor.defer,
      builder: (context, isHovered) {
        Color bg;
        Color border;
        Color text;

        if (isPrimary) {
          bg = isHovered ? colors.textGold : colors.goldPrimary;
          border = colors.goldPrimary;
          text = const Color(0xFF0A0A0A);
        } else if (isDanger) {
          bg = isHovered
              ? colors.roseDanger.withAlpha(180)
              : colors.roseDanger.withAlpha(120);
          border = colors.roseDanger;
          text = Colors.white;
        } else if (isSuccess) {
          bg = isHovered ? colors.emeraldLive : const Color(0xFF059669);
          border = colors.emeraldLive;
          text = Colors.white;
        } else {
          bg =
              color ??
              (isDark
                  ? Colors.white.withAlpha(isHovered ? 40 : 20)
                  : Colors.black.withAlpha(isHovered ? 25 : 12));
          border = isDark
              ? Colors.white.withAlpha(isHovered ? 50 : 25)
              : Colors.black.withAlpha(isHovered ? 35 : 18);
          text = textColor ?? colors.textPrimary;
        }

        return GestureDetector(
          onTap: onPressed,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(borderRadius),
            clipBehavior: Clip.antiAlias,
            child: Container(
              padding: padding,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(borderRadius),
                border: Border.all(color: border, width: 1.0),
                boxShadow: isHovered && isPrimary
                    ? [
                        BoxShadow(
                          color: colors.goldGlow,
                          blurRadius: 12,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    IconTheme(
                      data: IconThemeData(color: text, size: fontSize + 2),
                      child: icon!,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    style: GoogleFonts.outfit(
                      color: text,
                      fontSize: fontSize,
                      fontWeight: FontWeight.bold,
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

/// Glass icon button with hover animations.
class GlassIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? color;
  final Color? iconColor;
  final double size;
  final double iconSize;
  final bool isActive;
  final Color? activeColor;

  const GlassIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.color,
    this.iconColor,
    this.size = 34.0,
    this.iconSize = 16.0,
    this.isActive = false,
    this.activeColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    Widget btn = HoverBuilder(
      cursor: onPressed != null ? SystemMouseCursors.click : MouseCursor.defer,
      builder: (context, isHovered) {
        final bg = isActive
            ? (activeColor ?? colors.goldPrimary)
            : (color ??
                  (isDark
                      ? Colors.white.withAlpha(isHovered ? 40 : 18)
                      : Colors.black.withAlpha(isHovered ? 25 : 10)));

        final border = isActive
            ? (activeColor ?? colors.goldPrimary)
            : (isDark
                  ? Colors.white.withAlpha(isHovered ? 60 : 30)
                  : Colors.black.withAlpha(isHovered ? 40 : 18));

        final iconCol = isActive
            ? Colors.black
            : (iconColor ??
                  (isDark
                      ? (isHovered ? Colors.white : Colors.white70)
                      : (isHovered ? Colors.black : Colors.black87)));

        return GestureDetector(
          onTap: onPressed,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9.0),
            clipBehavior: Clip.antiAlias,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(9.0),
                border: Border.all(color: border, width: 1.0),
              ),
              child: Center(
                child: Icon(icon, size: iconSize, color: iconCol),
              ),
            ),
          ),
        );
      },
    );

    if (tooltip != null) {
      return Tooltip(message: tooltip!, child: btn);
    }
    return btn;
  }
}
