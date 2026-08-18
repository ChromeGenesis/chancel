import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../services/logo_photo_picker.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

class MediaTabButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const MediaTabButton({
    super.key,
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isActive
                ? colors.primary.withAlpha(context.isDark ? 40 : 50)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isActive
                  ? colors.primary.withAlpha(120)
                  : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: isActive ? colors.primary : colors.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: GoogleFonts.outfit(
                  fontSize: 12,
                  fontWeight: isActive ? FontWeight.bold : FontWeight.w600,
                  color: isActive ? colors.primary : colors.textSecondary,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MediaSubToggle extends StatelessWidget {
  final bool showLogos;
  final ValueChanged<bool> onChanged;

  const MediaSubToggle({
    super.key,
    required this.showLogos,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.surface.withAlpha(isDark ? 160 : 200),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: colors.border.withAlpha(isDark ? 35 : 25),
          width: 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _SubToggleBtn(
            icon: Icons.auto_awesome,
            label: 'Logos',
            isActive: showLogos,
            onTap: () => onChanged(true),
          ),
          const SizedBox(width: 2),
          _SubToggleBtn(
            icon: Icons.slideshow,
            label: 'Slides',
            isActive: !showLogos,
            onTap: () => onChanged(false),
          ),
        ],
      ),
    );
  }
}

class _SubToggleBtn extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _SubToggleBtn({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  State<_SubToggleBtn> createState() => _SubToggleBtnState();
}

class _SubToggleBtnState extends State<_SubToggleBtn> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final isActive = widget.isActive;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: isActive
                ? colors.primary
                : _isHovered
                ? colors.border.withAlpha(isDark ? 25 : 15)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: colors.goldGlow,
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget.icon,
                size: 13,
                color: isActive
                    ? const Color(0xFF0A0A0A)
                    : colors.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: GoogleFonts.outfit(
                  fontSize: 12,
                  fontWeight: isActive ? FontWeight.bold : FontWeight.w600,
                  color: isActive
                      ? const Color(0xFF0A0A0A)
                      : colors.textSecondary,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MediaPickPhotoButton extends StatelessWidget {
  final ValueChanged<String> onPhotoPicked;

  const MediaPickPhotoButton({super.key, required this.onPhotoPicked});

  @override
  Widget build(BuildContext context) {
    return GlassButton(
      icon: const Icon(Icons.photo_library_outlined, size: 14),
      label: 'Choose Photo…',
      isPrimary: true,
      onPressed: () async {
        final path = await pickAndStoreLogoPhoto();
        if (path != null) onPhotoPicked(path);
      },
    );
  }
}
