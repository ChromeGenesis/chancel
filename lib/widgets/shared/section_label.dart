import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/theme_service.dart';

/// A small ALL-CAPS section label used to title sub-sections in deck panels
/// and media views (e.g. "CHURCH ALERT & NOTICE PRESETS", "VIDEO CONTROLS").
///
/// Replaces the repeated `Text(…, GoogleFonts.outfit(11pt, w800, letterSpacing 1.0))`
/// blocks across deck files.
class SectionLabel extends StatelessWidget {
  final String text;
  final double fontSize;
  final double letterSpacing;

  const SectionLabel(
    this.text, {
    super.key,
    this.fontSize = 11.0,
    this.letterSpacing = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Text(
      text,
      style: GoogleFonts.outfit(
        fontSize: fontSize,
        fontWeight: FontWeight.w800,
        letterSpacing: letterSpacing,
        color: colors.textSecondary,
      ),
    );
  }
}
