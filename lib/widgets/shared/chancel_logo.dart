import 'package:flutter/material.dart';

import '../../services/theme_service.dart';

/// The Chancel brand mark, shared by the operator header and the startup
/// splash.
///
/// `assets/app_icon.png` is the single source of truth for the logo: the gold
/// speech-bubble-and-book glyph on its navy rounded tile. The old header drew
/// a gold square with a hard-coded `R` — a Rhema-era placeholder that read as
/// an arrow rather than a brand. Never substitute a single letter for this.
class ChancelLogo extends StatelessWidget {
  const ChancelLogo({
    super.key,
    this.size = 34,
    this.radius = 10,
    this.glow = true,
  });

  final double size;
  final double radius;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: glow
            ? [
                BoxShadow(
                  color: colors.goldGlow.withAlpha(90),
                  blurRadius: size * 0.3,
                  offset: Offset(0, size * 0.06),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Image.asset(
          'assets/app_icon.png',
          fit: BoxFit.cover,
          filterQuality: FilterQuality.high,
          semanticLabel: 'Chancel logo',
        ),
      ),
    );
  }
}
