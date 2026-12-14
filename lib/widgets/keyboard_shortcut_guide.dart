import 'package:flutter/material.dart';

import '../services/theme_service.dart';
import 'shared/text_style_cache.dart';

/// Overlay panel listing all keyboard shortcuts for the Operator screen.
///
/// Triggered by Ctrl+Shift+/ or the keyboard button in the header.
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
                  _shortcut(
                    colors,
                    'Ctrl + F',
                    'Focus search in active workspace',
                  ),
                  _shortcut(colors, 'Ctrl + Tab', 'Switch to next workspace'),
                  _shortcut(
                    colors,
                    'Ctrl + Shift + Tab',
                    'Switch to previous workspace',
                  ),
                  _shortcut(
                    colors,
                    'Ctrl + B',
                    'Collapse / expand the sidebar rail',
                  ),
                  _shortcut(
                    colors,
                    'Drag sidebar edge',
                    'Resize the sidebar (double-click resets width)',
                  ),
                ],
                colors,
                isDark,
              ),
              const SizedBox(height: 10),
              _section(
                'Scriptures',
                [
                  _shortcut(
                    colors,
                    'Enter',
                    'Fire first verse (when no verse live)',
                  ),
                  _shortcut(colors, '\u2190 / Page Up', 'Previous verse'),
                  _shortcut(colors, '\u2192 / Page Down', 'Next verse'),
                  _shortcut(
                    colors,
                    '\u2191 / \u2193',
                    'Preview translation (local only — projector unchanged)',
                  ),
                  _shortcut(
                    colors,
                    'Enter',
                    'Commit previewed translation to projector',
                  ),
                  _shortcut(
                    colors,
                    'Ctrl + Z',
                    'Undo translation preview, else back to search results',
                  ),
                  _shortcut(
                    colors,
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
                  _shortcut(
                    colors,
                    'Enter',
                    'Fire current slide (arm a close match first)',
                  ),
                  _shortcut(
                    colors,
                    '\u2191 / \u2193',
                    'Move through results or close matches',
                  ),
                  _shortcut(colors, 'Esc', 'Clear the song search'),
                  _shortcut(
                    colors,
                    '\u2190 / Page Up',
                    'Previous slide (walks back through every part and section)',
                  ),
                  _shortcut(
                    colors,
                    '\u2192 / Page Down',
                    'Next slide (walks on through every part and section)',
                  ),
                  _shortcut(
                    colors,
                    'Alt + W',
                    'Save the current search to the wishlist and clear it',
                  ),
                  _shortcut(colors, 'Ctrl + Y', 'Open artist filter'),
                  _shortcut(colors, 'Ctrl + G', 'Open language filter'),
                  _shortcut(colors, 'Ctrl + L', 'Clear all filters'),
                  _shortcut(colors, 'Ctrl + D', 'Review duplicate songs'),
                ],
                colors,
                isDark,
              ),
              const SizedBox(height: 10),
              _section(
                'Schedule',
                [
                  _shortcut(
                    colors,
                    'Click a cue',
                    'Goes live — never leaves the current workspace',
                  ),
                  _shortcut(
                    colors,
                    'Ctrl + click',
                    'Open the live item in its own workspace (same as F7)',
                  ),
                  _shortcut(
                    colors,
                    'Live cue icon',
                    'Open the live item in its workspace',
                  ),
                ],
                colors,
                isDark,
              ),
              const SizedBox(height: 10),
              _section(
                'Order of Service',
                [
                  _shortcut(
                    colors,
                    'Enter / Space',
                    'Broadcast the selected cue',
                  ),
                  _shortcut(
                    colors,
                    'Page Up / Page Down',
                    'Select previous / next cue',
                  ),
                  _shortcut(colors, 'Ctrl + N', 'Add a cue'),
                  _shortcut(colors, 'Ctrl + D', 'Duplicate the selected cue'),
                  _shortcut(
                    colors,
                    'Alt + \u2191 / Alt + \u2193',
                    'Move the selected cue one slot',
                  ),
                  _shortcut(
                    colors,
                    'Delete',
                    'Remove the selected cue (asks first)',
                  ),
                ],
                colors,
                isDark,
              ),
              const SizedBox(height: 10),
              _section(
                'Display',
                [
                  _shortcut(
                    colors,
                    'Alt + Z',
                    'Go back to the previous live item',
                  ),
                  _shortcut(colors, 'F4', 'Toggle splash screen'),
                  _shortcut(
                    colors,
                    'Ctrl + C',
                    'Standby / back On Air (all tabs)',
                  ),
                  _shortcut(colors, 'F5', 'Launch / focus projector window'),
                  _shortcut(colors, 'F6', 'Toggle live monitor preview'),
                  _shortcut(
                    colors,
                    'F7',
                    'Jump to the workspace of the live item',
                  ),
                  // U+23FB (⏻ power symbol) previously sat here where a
                  // plus belonged — it rendered as a strange glyph.
                  _shortcut(
                    colors,
                    'Ctrl + + / Ctrl + -',
                    'Zoom image in / out',
                  ),
                  _shortcut(colors, 'Ctrl + 0', 'Reset image zoom'),
                ],
                colors,
                isDark,
              ),
              const SizedBox(height: 10),
              _section(
                'General',
                [
                  _shortcut(colors, 'Ctrl + Shift + /', 'Show this guide'),
                  _shortcut(colors, 'Ctrl + S', 'Open settings'),
                  _shortcut(
                    colors,
                    '\u2191 / \u2193 (Settings)',
                    'Move between setting rows',
                  ),
                  _shortcut(
                    colors,
                    '\u2190 / \u2192 (Settings)',
                    'Change focused setting value',
                  ),
                  _shortcut(colors, 'Ctrl + M', 'Toggle AI microphone'),
                  _shortcut(colors, 'F12', 'Test snackbar notification'),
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
    ChancelColors colors,
    bool isDark,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: OutfitStyle.get(
            fontSize: 10.5,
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

  Widget _shortcut(ChancelColors colors, String keys, String description) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: colors.surfaceVariant,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: colors.border.withAlpha(110),
                width: 0.8,
              ),
            ),
            child: Text(
              keys,
              style: FiraCodeStyle.get(
                // Key chips are the app-wide hint language — kept large and
                // high-contrast so they read at a glance mid-service.
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: colors.foreground,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              description,
              style: OutfitStyle.get(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: colors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
