import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/theme_service.dart';

/// A sleek frosted glass button with glow & hover animations.
class GlassButton extends StatefulWidget {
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
  State<GlassButton> createState() => _GlassButtonState();
}

class _GlassButtonState extends State<GlassButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    Color bg;
    Color border;
    Color text;

    if (widget.isPrimary) {
      bg = _isHovered ? const Color(0xFFFBBF24) : colors.goldPrimary;
      border = colors.goldPrimary;
      text = const Color(0xFF0F172A);
    } else if (widget.isDanger) {
      bg = _isHovered
          ? colors.roseDanger.withAlpha(180)
          : colors.roseDanger.withAlpha(120);
      border = colors.roseDanger;
      text = Colors.white;
    } else if (widget.isSuccess) {
      bg = _isHovered ? colors.emeraldLive : const Color(0xFF059669);
      border = colors.emeraldLive;
      text = Colors.white;
    } else {
      bg =
          widget.color ??
          (isDark
              ? Colors.white.withAlpha(_isHovered ? 40 : 20)
              : Colors.black.withAlpha(_isHovered ? 25 : 12));
      border = isDark
          ? Colors.white.withAlpha(_isHovered ? 50 : 25)
          : Colors.black.withAlpha(_isHovered ? 35 : 18);
      text = widget.textColor ?? colors.textPrimary;
    }

    return MouseRegion(
      cursor: widget.onPressed != null
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          clipBehavior: Clip.antiAlias,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: widget.padding,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(widget.borderRadius),
              border: Border.all(color: border, width: 1.0),
              boxShadow: _isHovered && widget.isPrimary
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
                if (widget.icon != null) ...[
                  IconTheme(
                    data: IconThemeData(color: text, size: widget.fontSize + 2),
                    child: widget.icon!,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  widget.label,
                  style: GoogleFonts.outfit(
                    color: text,
                    fontSize: widget.fontSize,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Glass icon button with hover animations.
class GlassIconButton extends StatefulWidget {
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
  State<GlassIconButton> createState() => _GlassIconButtonState();
}

class _GlassIconButtonState extends State<GlassIconButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    final bg = widget.isActive
        ? (widget.activeColor ?? colors.goldPrimary)
        : (widget.color ??
              (isDark
                  ? Colors.white.withAlpha(_isHovered ? 40 : 18)
                  : Colors.black.withAlpha(_isHovered ? 25 : 10)));

    final border = widget.isActive
        ? (widget.activeColor ?? colors.goldPrimary)
        : (isDark
              ? Colors.white.withAlpha(_isHovered ? 60 : 30)
              : Colors.black.withAlpha(_isHovered ? 40 : 18));

    final iconCol = widget.isActive
        ? Colors.black
        : (widget.iconColor ??
              (isDark
                  ? (_isHovered ? Colors.white : Colors.white70)
                  : (_isHovered ? Colors.black : Colors.black87)));

    Widget btn = MouseRegion(
      cursor: widget.onPressed != null
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(9.0),
          clipBehavior: Clip.antiAlias,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(9.0),
              border: Border.all(color: border, width: 1.0),
            ),
            child: Center(
              child: Icon(widget.icon, size: widget.iconSize, color: iconCol),
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip != null) {
      return Tooltip(message: widget.tooltip!, child: btn);
    }
    return btn;
  }
}
