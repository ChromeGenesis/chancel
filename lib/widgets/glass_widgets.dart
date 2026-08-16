import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Style configuration for glassmorphic cards and containers.
class GlassCardStyle {
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final int backgroundAlpha;
  final int borderAlpha;
  final double borderWidth;
  final double blurSigma;
  final List<BoxShadow>? boxShadow;

  const GlassCardStyle({
    this.padding = const EdgeInsets.all(16.0),
    this.borderRadius = 16.0,
    this.backgroundAlpha = 30,
    this.borderAlpha = 35,
    this.borderWidth = 1.0,
    this.blurSigma = 12.0,
    this.boxShadow,
  });

  static const standard = GlassCardStyle();

  static const feature = GlassCardStyle(
    padding: EdgeInsets.all(18.0),
    borderRadius: 18.0,
    backgroundAlpha: 45,
    borderAlpha: 55,
    borderWidth: 1.2,
    blurSigma: 16.0,
  );

  static const compact = GlassCardStyle(
    padding: EdgeInsets.all(10.0),
    borderRadius: 12.0,
    backgroundAlpha: 25,
    borderAlpha: 30,
    borderWidth: 0.8,
    blurSigma: 8.0,
  );
}

/// A premium glassmorphic card container with backdrop blur, customizable tint, and frosted borders.
class GlassMorphicCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? backgroundColor;
  final Color? borderColor;
  final double? borderRadius;
  final double? blurSigma;
  final List<BoxShadow>? boxShadow;
  final GlassCardStyle style;
  final VoidCallback? onTap;
  final bool isSelected;
  final Color? selectedBorderColor;

  const GlassMorphicCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.backgroundColor,
    this.borderColor,
    this.borderRadius,
    this.blurSigma,
    this.boxShadow,
    this.style = GlassCardStyle.standard,
    this.onTap,
    this.isSelected = false,
    this.selectedBorderColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = borderRadius ?? style.borderRadius;
    final sigma = blurSigma ?? style.blurSigma;
    
    final defaultBg = isDark 
        ? const Color(0xFF0F172A).withAlpha(style.backgroundAlpha)
        : Colors.white.withAlpha(style.backgroundAlpha + 100);

    final defaultBorder = isDark
        ? Colors.white.withAlpha(style.borderAlpha)
        : Colors.black.withAlpha(style.borderAlpha);

    final effectiveBorderColor = isSelected
        ? (selectedBorderColor ?? const Color(0xFFF59E0B))
        : (borderColor ?? defaultBorder);

    final effectiveBg = isSelected
        ? (isDark ? const Color(0xFFF59E0B).withAlpha(35) : const Color(0xFFF59E0B).withAlpha(25))
        : (backgroundColor ?? defaultBg);

    final effectiveShadow = isSelected
        ? [
            BoxShadow(
              color: const Color(0xFFF59E0B).withAlpha(45),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
            ...?boxShadow,
          ]
        : boxShadow ?? style.boxShadow;

    Widget body = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: padding ?? style.padding,
      decoration: BoxDecoration(
        color: effectiveBg,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: effectiveBorderColor,
          width: isSelected ? 1.5 : style.borderWidth,
        ),
        boxShadow: effectiveShadow,
      ),
      child: child,
    );

    Widget content = sigma > 0.1
        ? ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            clipBehavior: Clip.antiAlias,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
              child: body,
            ),
          )
        : ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            clipBehavior: Clip.antiAlias,
            child: body,
          );

    if (onTap != null) {
      content = MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: content,
        ),
      );
    }

    if (margin != null) {
      content = Padding(padding: margin!, child: content);
    }

    return content;
  }
}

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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    Color bg;
    Color border;
    Color text;

    if (widget.isPrimary) {
      bg = _isHovered ? const Color(0xFFFBBF24) : const Color(0xFFF59E0B);
      border = const Color(0xFFF59E0B);
      text = const Color(0xFF0F172A);
    } else if (widget.isDanger) {
      bg = _isHovered ? const Color(0xFFEF4444).withAlpha(180) : const Color(0xFFEF4444).withAlpha(120);
      border = const Color(0xFFEF4444);
      text = Colors.white;
    } else if (widget.isSuccess) {
      bg = _isHovered ? const Color(0xFF10B981) : const Color(0xFF059669);
      border = const Color(0xFF10B981);
      text = Colors.white;
    } else {
      bg = widget.color ?? (isDark ? Colors.white.withAlpha(_isHovered ? 40 : 20) : Colors.black.withAlpha(_isHovered ? 25 : 12));
      border = isDark ? Colors.white.withAlpha(_isHovered ? 50 : 25) : Colors.black.withAlpha(_isHovered ? 35 : 18);
      text = widget.textColor ?? (isDark ? Colors.white : const Color(0xFF0F172A));
    }

    return MouseRegion(
      cursor: widget.onPressed != null ? SystemMouseCursors.click : MouseCursor.defer,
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
                        color: const Color(0xFFF59E0B).withAlpha(80),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    final bg = widget.isActive
        ? (widget.activeColor ?? const Color(0xFFF59E0B))
        : (widget.color ?? (isDark ? Colors.white.withAlpha(_isHovered ? 40 : 18) : Colors.black.withAlpha(_isHovered ? 25 : 10)));

    final border = widget.isActive
        ? (widget.activeColor ?? const Color(0xFFF59E0B))
        : (isDark ? Colors.white.withAlpha(_isHovered ? 60 : 30) : Colors.black.withAlpha(_isHovered ? 40 : 18));

    final iconCol = widget.isActive
        ? Colors.black
        : (widget.iconColor ?? (isDark ? (_isHovered ? Colors.white : Colors.white70) : (_isHovered ? Colors.black : Colors.black87)));

    Widget btn = MouseRegion(
      cursor: widget.onPressed != null ? SystemMouseCursors.click : MouseCursor.defer,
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

/// Glass segmented selector for Theme Switcher (Dark / Light / System) & multi-choice toggles.
class GlassSegmentedControl<T> extends StatelessWidget {
  final T selectedValue;
  final Map<T, Widget> children;
  final ValueChanged<T> onValueChanged;

  const GlassSegmentedControl({
    super.key,
    required this.selectedValue,
    required this.children,
    required this.onValueChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(3.0),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A).withAlpha(160) : Colors.black.withAlpha(15),
        borderRadius: BorderRadius.circular(10.0),
        border: Border.all(
          color: isDark ? Colors.white.withAlpha(25) : Colors.black.withAlpha(20),
          width: 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: children.entries.map((entry) {
          final isSelected = entry.key == selectedValue;
          return GestureDetector(
            onTap: () => onValueChanged(entry.key),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7.0),
              clipBehavior: Clip.antiAlias,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706))
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(7.0),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: const Color(0xFFF59E0B).withAlpha(60),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: IconTheme(
                  data: IconThemeData(
                    color: isSelected
                        ? (isDark ? const Color(0xFF0F172A) : Colors.white)
                        : (isDark ? Colors.white70 : const Color(0xFF475569)),
                    size: 15,
                  ),
                  child: DefaultTextStyle(
                    style: GoogleFonts.outfit(
                      color: isSelected
                          ? (isDark ? const Color(0xFF0F172A) : Colors.white)
                          : (isDark ? Colors.white70 : const Color(0xFF475569)),
                      fontSize: 11,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    ),
                    child: entry.value,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Custom sleek glass selector dropdown to eliminate standard Material dropdowns.
class GlassSelect<T> extends StatelessWidget {
  final T value;
  final List<GlassSelectItem<T>> items;
  final ValueChanged<T?> onChanged;
  final String? label;
  final Widget? prefixIcon;

  const GlassSelect({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.label,
    this.prefixIcon,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedItem = items.firstWhere(
      (it) => it.value == value,
      orElse: () => items.first,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(
            label!,
            style: GoogleFonts.outfit(
              color: isDark ? Colors.white70 : const Color(0xFF475569),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
        ],
        Theme(
          data: Theme.of(context).copyWith(
            popupMenuTheme: PopupMenuThemeData(
              color: isDark ? const Color(0xFF0F172A) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: isDark ? Colors.white.withAlpha(35) : Colors.black.withAlpha(20),
                ),
              ),
              surfaceTintColor: Colors.transparent,
            ),
          ),
          child: PopupMenuButton<T>(
            initialValue: value,
            onSelected: onChanged,
            tooltip: label ?? 'Select option',
            offset: const Offset(0, 36),
            itemBuilder: (ctx) {
              return items.map((item) {
                final isCurrent = item.value == value;
                return PopupMenuItem<T>(
                  value: item.value,
                  height: 36,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        item.label,
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          color: isCurrent
                              ? const Color(0xFFF59E0B)
                              : (isDark ? Colors.white : const Color(0xFF0F172A)),
                          fontWeight: isCurrent ? FontWeight.bold : FontWeight.w500,
                        ),
                      ),
                      if (isCurrent)
                        const Icon(Icons.check, size: 14, color: Color(0xFFF59E0B)),
                    ],
                  ),
                );
              }).toList();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF020617).withAlpha(180) : Colors.white.withAlpha(220),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: isDark ? Colors.white.withAlpha(30) : Colors.black.withAlpha(25),
                  width: 1.0,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (prefixIcon != null) ...[
                        prefixIcon!,
                        const SizedBox(width: 6),
                      ],
                      Text(
                        selectedItem.label,
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  Icon(
                    Icons.unfold_more_rounded,
                    size: 16,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class GlassSelectItem<T> {
  final T value;
  final String label;

  const GlassSelectItem({required this.value, required this.label});
}

/// Glass Chip for tags, presets, and recent selections.
class GlassChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final Widget? icon;

  const GlassChip({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bg = isSelected
        ? const Color(0xFFF59E0B).withAlpha(45)
        : (isDark ? Colors.white.withAlpha(15) : Colors.black.withAlpha(10));

    final border = isSelected
        ? const Color(0xFFF59E0B)
        : (isDark ? Colors.white.withAlpha(25) : Colors.black.withAlpha(18));

    final textCol = isSelected
        ? const Color(0xFFF59E0B)
        : (isDark ? Colors.white70 : const Color(0xFF475569));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          clipBehavior: Clip.antiAlias,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border, width: 1.0),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  IconTheme(
                    data: IconThemeData(color: textCol, size: 13),
                    child: icon!,
                  ),
                  const SizedBox(width: 4),
                ],
                Text(
                  label,
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: textCol,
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

/// Frosted input decoration helper for text fields.
InputDecoration glassInputDecoration({
  required BuildContext context,
  required String hintText,
  Widget? prefixIcon,
  Widget? suffixIcon,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;

  return InputDecoration(
    hintText: hintText,
    hintStyle: GoogleFonts.outfit(
      color: isDark ? Colors.white38 : Colors.black38,
      fontSize: 12,
    ),
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    filled: true,
    fillColor: isDark ? const Color(0xFF020617).withAlpha(180) : Colors.white.withAlpha(230),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(
        color: isDark ? Colors.white.withAlpha(25) : Colors.black.withAlpha(20),
        width: 1.0,
      ),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(
        color: isDark ? Colors.white.withAlpha(25) : Colors.black.withAlpha(20),
        width: 1.0,
      ),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(
        color: Color(0xFFF59E0B),
        width: 1.5,
      ),
    ),
  );
}

/// Individual glass tile for menus, settings, and list views.
class GlassTile extends StatefulWidget {
  final Widget? prefix;
  final Widget title;
  final Widget? subtitle;
  final Widget? details;
  final Widget? suffix;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  const GlassTile({
    super.key,
    this.prefix,
    required this.title,
    this.subtitle,
    this.details,
    this.suffix = const Icon(Icons.chevron_right_rounded, size: 18, color: Colors.white70),
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  });

  @override
  State<GlassTile> createState() => _GlassTileState();
}

class _GlassTileState extends State<GlassTile> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final bgAlpha = _isPressed ? 45 : (_isHovered ? 25 : 0);

    return MouseRegion(
      cursor: widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) {
          setState(() => _isPressed = false);
          widget.onTap?.call();
        },
        onTapCancel: () => setState(() => _isPressed = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          color: Colors.white.withAlpha(bgAlpha),
          padding: widget.padding,
          child: Row(
            children: [
              if (widget.prefix != null) ...[
                SizedBox(
                  width: 24,
                  child: Align(
                    alignment: Alignment.center,
                    child: IconTheme(
                      data: IconThemeData(
                        color: Colors.amber.withAlpha(220),
                        size: 18,
                      ),
                      child: widget.prefix!,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DefaultTextStyle(
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                      child: widget.title,
                    ),
                    if (widget.subtitle != null) ...[
                      const SizedBox(height: 2),
                      DefaultTextStyle(
                        style: TextStyle(
                          color: Colors.white.withAlpha(140),
                          fontSize: 12,
                          fontWeight: FontWeight.w300,
                        ),
                        child: widget.subtitle!,
                      ),
                    ],
                  ],
                ),
              ),
              if (widget.details != null) ...[
                const SizedBox(width: 8),
                DefaultTextStyle(
                  style: const TextStyle(
                    color: Colors.amber,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  child: widget.details!,
                ),
              ],
              if (widget.suffix != null) ...[
                const SizedBox(width: 8),
                widget.suffix!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Group container for bundling multiple [GlassTile] items with frosted glass borders and separators.
class GlassTileGroup extends StatelessWidget {
  final Widget? label;
  final List<Widget> children;
  final double borderRadius;
  final bool showDividers;

  const GlassTileGroup({
    super.key,
    this.label,
    required this.children,
    this.borderRadius = 14.0,
    this.showDividers = true,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: DefaultTextStyle(
              style: TextStyle(
                color: Colors.white.withAlpha(200),
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
              ),
              child: label!,
            ),
          ),
        ],
        ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          clipBehavior: Clip.antiAlias,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A).withAlpha(180),
                borderRadius: BorderRadius.circular(borderRadius),
                border: Border.all(
                  color: Colors.white.withAlpha(30),
                  width: 1.0,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: _buildTiles(),
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildTiles() {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      items.add(children[i]);
      if (showDividers && i < children.length - 1) {
        items.add(
          Divider(
            height: 1,
            thickness: 0.5,
            indent: 48,
            color: Colors.white.withAlpha(20),
          ),
        );
      }
    }
    return items;
  }
}
