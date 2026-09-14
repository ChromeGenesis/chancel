import 'package:flutter/material.dart';

import '../services/theme_service.dart';
import 'shared/text_style_cache.dart';

/// Overlay panel listing all keyboard shortcuts for the Operator screen.
///
/// Triggered by Ctrl+Shift+? or the help button in the header.
class KeyboardShortcutGuide extends StatelessWidget {
  const KeyboardShortcutGuide({super.key});

  /// Convenience method to show the guide as a modal dialog.
  static void show(BuildContext context) {
    showDialog(context: context, builder: (_) => const KeyboardShortcutGuide());
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return AlertDialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.border.withAlpha(50)),
      ),
      title: Row(
        children: [
          Icon(Icons.keyboard_outlined, size: 18, color: colors.primary),
          const SizedBox(width: 8),
          Text(
            'Keyboard Shortcuts',
            style: OutfitStyle.get(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: colors.foreground,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _section(
                'Navigation',
                [
                  _shortcut('Ctrl + F', 'Focus search in active workspace'),
                  _shortcut('Ctrl + Tab', 'Switch to next workspace'),
                  _shortcut(
                    'Ctrl + Shift + Tab',
                    'Switch to previous workspace',
                  ),
                ],
                colors,
                isDark,
              ),
              const SizedBox(height: 10),
              _section(
                'Scriptures',
                [
                  _shortcut('Enter', 'Fire first verse (when no verse live)'),
                  _shortcut('\u2190 / Page Up', 'Previous verse'),
                  _shortcut('\u2192 / Page Down', 'Next verse'),
                  _shortcut('\u2191 / \u2193', 'Cycle translation dropdown'),
                  _shortcut(
                    'Ctrl + \u2190 / Ctrl + \u2192',
                    'Cycle Strong\'s \u2192 All/OT/NT \u2192 translation',
                  ),
                ],
                colors,
                isDark,
              ),
              const SizedBox(height: 10),
              _section(
                'Songs',
                [
                  _shortcut('Enter', 'Fire current song slide'),
                  _shortcut('\u2190 / Page Up', 'Previous slide'),
                  _shortcut('\u2192 / Page Down', 'Next slide'),
                ],
                colors,
                isDark,
              ),
              const SizedBox(height: 10),
              _section(
                'Display',
                [
                  _shortcut('F4', 'Toggle splash screen'),
                  _shortcut('F5', 'Launch / focus projector window'),
                  _shortcut('F6', 'Toggle live monitor preview'),
                  _shortcut('Ctrl + \u23FB', 'Zoom image in'),
                  _shortcut('Ctrl + \u2212', 'Zoom image out'),
                  _shortcut('Ctrl + 0', 'Reset image zoom'),
                ],
                colors,
                isDark,
              ),
              const SizedBox(height: 10),
              _section(
                'General',
                [
                  _shortcut('Ctrl + S', 'Open settings'),
                  _shortcut(
                    '\u2191 / \u2193 (Settings)',
                    'Move between setting rows',
                  ),
                  _shortcut(
                    '\u2190 / \u2192 (Settings)',
                    'Change focused setting value',
                  ),
                  _shortcut('Ctrl + M', 'Toggle AI microphone'),
                  _shortcut('F12', 'Test snackbar notification'),
                ],
                colors,
                isDark,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            'Close',
            style: OutfitStyle.get(fontSize: 12, color: colors.textSecondary),
          ),
        ),
      ],
    );
  }

  Widget _section(
    String title,
    List<Widget> shortcuts,
    RhemaColors colors,
    bool isDark,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: OutfitStyle.get(
            fontSize: 9,
            fontWeight: FontWeight.bold,
            color: colors.primary,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 4),
        ...shortcuts,
      ],
    );
  }

  Widget _shortcut(String keys, String description) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: Colors.white.withAlpha(30), width: 0.6),
            ),
            child: Text(
              keys,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: Colors.white,
                fontFamily: 'monospace',
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              description,
              style: OutfitStyle.get(fontSize: 10.5, color: Colors.white70),
            ),
          ),
        ],
      ),
    );
  }
}
