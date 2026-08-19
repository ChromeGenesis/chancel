import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/theme_service.dart';
import '../glass/glass_button.dart';

/// Frosted-glass bottom-sheet shell for scripture overlays and transcripts.
///
/// Provides a consistent 60 % viewport height container with:
/// * A header row: [icon] + [title] + optional [actions] + close button.
/// * An [Expanded] body for arbitrary scroll content.
///
/// Usage — inside a `showModalBottomSheet` builder:
/// ```dart
/// ScriptureSheetShell(
///   icon: Icons.radio,
///   iconColor: colors.roseDanger,
///   title: 'Live Session Transcript',
///   actions: [copyButton],
///   child: transcriptListView,
/// )
/// ```
class ScriptureSheetShell extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final List<Widget> actions;
  final Widget child;

  const ScriptureSheetShell({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    this.actions = const [],
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      height: MediaQuery.of(context).size.height * 0.6,
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface.withAlpha(245),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.borderGlass, width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(100),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: iconColor),
              const SizedBox(width: 6),
              Text(
                title,
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: colors.foreground,
                ),
              ),
              const Spacer(),
              ...actions,
              const SizedBox(width: 6),
              GlassIconButton(
                icon: Icons.close,
                tooltip: 'Close',
                size: 28,
                iconSize: 14,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(child: child),
        ],
      ),
    );
  }
}
