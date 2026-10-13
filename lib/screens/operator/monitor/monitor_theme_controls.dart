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

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Divider(color: colors.border.withAlpha(20), height: 1),
        const SizedBox(height: 6),

        // Theme & Typography Controls Header
        Text(
          'OUTPUT STYLING & THEMES',
          style: OutfitStyle.get(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),

        // Preset Theme Color Chips (Vantablack, Midnight Gold, Crimson)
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

        // Row 1: Screen Font Scale & Reference Header Size (Side-by-Side)
        Row(
          children: [
            Expanded(
              child: GlassSelect<DisplayFontScale>(
                label: 'Screen Font Scale',
                value: state.theme.fontScaleEnum,
                items: DisplayFontScale.values
                    .map((e) => GlassSelectItem(value: e, label: e.label))
                    .toList(),
                onChanged: (val) {
                  if (val != null) {
                    displaySync.updateTheme(
                      state.theme.copyWith(fontScaleEnum: val),
                    );
                  }
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GlassSelect<DisplayHeaderSize>(
                label: 'Reference Header Size',
                value: state.theme.headerSizeEnum,
                items: DisplayHeaderSize.values
                    .map((e) => GlassSelectItem(value: e, label: e.label))
                    .toList(),
                onChanged: (val) {
                  if (val != null) {
                    displaySync.updateTheme(
                      state.theme.copyWith(headerSizeEnum: val),
                    );
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Typography Style
        GlassSelect<DisplayFontFamily>(
          label: 'Typography Style',
          value: state.theme.fontFamilyEnum,
          items: DisplayFontFamily.values
              .map((e) => GlassSelectItem(value: e, label: e.label))
              .toList(),
          onChanged: (val) {
            if (val != null) {
              displaySync.updateTheme(state.theme.copyWith(fontFamilyEnum: val));
            }
          },
        ),
        const SizedBox(height: 10),

        // Lines Per Slide: long sections paginate into sub-slides past
        // this many lyric rows instead of shrinking to unreadable sizes.
        // Same picker as Settings → Projector & Screens.
        LinesPerSlideSelect(
          label: 'Lines Per Slide',
          value: state.theme.slideLines,
          onChanged: (val) =>
              displaySync.updateTheme(state.theme.copyWith(slideLines: val)),
        ),
        const SizedBox(height: 10),

        // Slide Transition & Transition Speed (Side-by-Side)
        Row(
          children: [
            Expanded(
              child: GlassSelect<DisplayTransitionType>(
                label: 'Slide Transition',
                value: state.theme.transitionTypeEnum,
                items: DisplayTransitionType.values
                    .map((e) => GlassSelectItem(value: e, label: e.label))
                    .toList(),
                onChanged: (val) {
                  if (val != null) {
                    displaySync.updateTheme(
                      state.theme.copyWith(transitionTypeEnum: val),
                    );
                  }
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GlassSelect<int>(
                label: 'Transition Speed',
                value: state.theme.transitionDurationMs,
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
                      state.theme.copyWith(transitionDurationMs: val),
                    );
                  }
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}
