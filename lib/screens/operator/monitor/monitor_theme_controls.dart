import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

class MonitorThemeControls extends StatelessWidget {
  final DisplaySyncService displaySync;
  final DisplayState state;

  const MonitorThemeControls({
    super.key,
    required this.displaySync,
    required this.state,
  });

  Widget _buildPresetChip(BuildContext context, String id, String label) {
    final isSelected = state.theme.preset == id && state.theme.customBg.isEmpty;
    return GlassChip(
      label: label,
      isSelected: isSelected,
      onTap: () => displaySync.updateTheme(
        state.theme.copyWith(preset: id, customBg: ''),
      ),
    );
  }

  /// Only controls that describe the same thing share a row. Font scale and
  /// header size are both type sizes; transition type and speed are both
  /// motion. Everything else gets its own line rather than being forced into
  /// a grid that makes unrelated settings look related.
  Widget _pair(Widget left, Widget right) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: left),
      const SizedBox(width: 7),
      Expanded(child: right),
    ],
  );

  void _setAlignment(DisplayTextAlignment alignment) {
    displaySync.updateTheme(state.theme.copyWith(textAlignmentEnum: alignment));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final theme = state.theme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Divider(color: colors.border.withAlpha(20), height: 1),
        const SizedBox(height: 6),

        // Alignment is a three-state view control, not a setting that needs a
        // dropdown and a full row. The icons sit in the section caption so
        // they cost no vertical space and read instantly.
        Row(
          children: [
            const Expanded(child: SectionLabel('Output Styling & Themes')),
            _AlignmentButton(
              icon: Icons.format_align_left,
              tooltip: 'Align projected text left',
              isSelected: theme.textAlignmentEnum == DisplayTextAlignment.left,
              onTap: () => _setAlignment(DisplayTextAlignment.left),
            ),
            const SizedBox(width: 2),
            _AlignmentButton(
              icon: Icons.format_align_center,
              tooltip: 'Center projected text',
              isSelected:
                  theme.textAlignmentEnum == DisplayTextAlignment.center,
              onTap: () => _setAlignment(DisplayTextAlignment.center),
            ),
            const SizedBox(width: 2),
            _AlignmentButton(
              icon: Icons.format_align_right,
              tooltip: 'Align projected text right',
              isSelected: theme.textAlignmentEnum == DisplayTextAlignment.right,
              onTap: () => _setAlignment(DisplayTextAlignment.right),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _buildPresetChip(context, 'vantablack', 'Vantablack'),
            _buildPresetChip(context, 'midnight', 'Midnight Gold'),
            _buildPresetChip(context, 'crimson', 'Crimson'),
          ],
        ),
        const SizedBox(height: 12),

        _pair(
          GlassSelect<DisplayFontScale>(
            label: 'Font Scale',
            value: theme.fontScaleEnum,
            items: DisplayFontScale.values
                .map((e) => GlassSelectItem(value: e, label: e.label))
                .toList(),
            onChanged: (val) {
              if (val != null) {
                displaySync.updateTheme(theme.copyWith(fontScaleEnum: val));
              }
            },
          ),
          GlassSelect<DisplayHeaderSize>(
            label: 'Header Size',
            value: theme.headerSizeEnum,
            items: DisplayHeaderSize.values
                .map((e) => GlassSelectItem(value: e, label: e.label))
                .toList(),
            onChanged: (val) {
              if (val != null) {
                displaySync.updateTheme(theme.copyWith(headerSizeEnum: val));
              }
            },
          ),
        ),
        const SizedBox(height: 8),

        GlassSelect<DisplayFontFamily>(
          label: 'Typography',
          value: theme.fontFamilyEnum,
          items: DisplayFontFamily.values
              .map((e) => GlassSelectItem(value: e, label: e.label))
              .toList(),
          onChanged: (val) {
            if (val != null) {
              displaySync.updateTheme(theme.copyWith(fontFamilyEnum: val));
            }
          },
        ),
        const SizedBox(height: 8),

        LinesPerSlideSelect(
          label: 'Lines / Slide',
          value: theme.slideLines,
          onChanged: (val) =>
              displaySync.updateTheme(theme.copyWith(slideLines: val)),
        ),
        const SizedBox(height: 8),

        _pair(
          GlassSelect<DisplayTransitionType>(
            label: 'Transition',
            value: theme.transitionTypeEnum,
            items: DisplayTransitionType.values
                .map((e) => GlassSelectItem(value: e, label: e.label))
                .toList(),
            onChanged: (val) {
              if (val != null) {
                displaySync.updateTheme(
                  theme.copyWith(transitionTypeEnum: val),
                );
              }
            },
          ),
          GlassSelect<int>(
            label: 'Speed',
            value: theme.transitionDurationMs,
            items: const [
              GlassSelectItem(value: 0, label: '0ms (Cut)'),
              GlassSelectItem(value: 200, label: '200ms (Fast)'),
              GlassSelectItem(value: 400, label: '400ms (Smooth)'),
              GlassSelectItem(value: 700, label: '700ms (Cinema)'),
              GlassSelectItem(value: 1000, label: '1s (Slow)'),
            ],
            onChanged: (val) {
              if (val != null) {
                displaySync.updateTheme(
                  theme.copyWith(transitionDurationMs: val),
                );
              }
            },
          ),
        ),
      ],
    );
  }
}

/// A bare, compact alignment toggle. No border or filled container: the
/// selected icon is gold, the others stay quiet until hovered.
class _AlignmentButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool isSelected;
  final VoidCallback onTap;

  const _AlignmentButton({
    required this.icon,
    required this.tooltip,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        selected: isSelected,
        child: HoverBuilder(
          cursor: SystemMouseCursors.click,
          builder: (context, isHovered) {
            final color = isSelected
                ? colors.goldPrimary
                : (isHovered ? colors.textPrimary : colors.textMuted);

            return GestureDetector(
              onTap: onTap,
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: isSelected
                      ? colors.goldPrimary.withAlpha(18)
                      : (isHovered
                            ? colors.surfaceGlass.withAlpha(45)
                            : Colors.transparent),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(icon, size: 16, color: color),
              ),
            );
          },
        ),
      ),
    );
  }
}
