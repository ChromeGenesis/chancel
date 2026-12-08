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

  Widget _pair(Widget left, Widget right) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: left),
      const SizedBox(width: 7),
      Expanded(child: right),
    ],
  );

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
        const SectionLabel('Output Styling & Themes'),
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

        // Paired selects keep the monitor pane short enough to scan without
        // scrolling. Short labels carry the same meaning in half the width.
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

        _pair(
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
          LinesPerSlideSelect(
            label: 'Lines / Slide',
            value: theme.slideLines,
            onChanged: (val) =>
                displaySync.updateTheme(theme.copyWith(slideLines: val)),
          ),
        ),
        const SizedBox(height: 8),

        _pair(
          GlassSelect<DisplayTextAlignment>(
            label: 'Alignment',
            value: theme.textAlignmentEnum,
            items: DisplayTextAlignment.values
                .map((e) => GlassSelectItem(value: e, label: e.label))
                .toList(),
            onChanged: (val) {
              if (val != null) {
                displaySync.updateTheme(theme.copyWith(textAlignmentEnum: val));
              }
            },
          ),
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
        ),
        const SizedBox(height: 8),

        GlassSelect<int>(
          label: 'Transition Speed',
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
      ],
    );
  }
}
