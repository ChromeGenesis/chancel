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
              child: GlassSelect<String>(
                label: 'Screen Font Scale',
                value: state.theme.fontSize,
                items: const [
                  GlassSelectItem(value: 'large', label: 'Large (42px)'),
                  GlassSelectItem(value: 'xlarge', label: 'Very Large (54px)'),
                  GlassSelectItem(value: 'huge', label: 'Huge (68px)'),
                  GlassSelectItem(value: 'massive', label: 'Massive (88px)'),
                ],
                onChanged: (val) {
                  if (val != null) {
                    displaySync.updateTheme(
                      state.theme.copyWith(fontSize: val),
                    );
                  }
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GlassSelect<String>(
                label: 'Reference Header Size',
                value: state.theme.headerSize,
                items: const [
                  GlassSelectItem(value: 'auto', label: 'Auto (0.75x)'),
                  GlassSelectItem(value: 'small', label: 'Small'),
                  GlassSelectItem(value: 'medium', label: 'Medium'),
                  GlassSelectItem(value: 'large', label: 'Large'),
                  GlassSelectItem(value: 'xlarge', label: 'Extra Large'),
                ],
                onChanged: (val) {
                  if (val != null) {
                    displaySync.updateTheme(
                      state.theme.copyWith(headerSize: val),
                    );
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Typography Style
        GlassSelect<String>(
          label: 'Typography Style',
          value: state.theme.fontFamily,
          items: const [
            GlassSelectItem(value: 'segoe', label: 'Modern Sans (Outfit)'),
            GlassSelectItem(value: 'inter', label: 'Clean High-Legibility (Inter)'),
            GlassSelectItem(value: 'roboto', label: 'Standard Readable (Roboto)'),
            GlassSelectItem(value: 'montserrat', label: 'Wide Screen Bold (Montserrat)'),
            GlassSelectItem(
              value: 'georgia',
              label: 'Classic Serif (Merriweather)',
            ),
          ],
          onChanged: (val) {
            if (val != null) {
              displaySync.updateTheme(state.theme.copyWith(fontFamily: val));
            }
          },
        ),
        const SizedBox(height: 10),

        // Slide Transition & Transition Speed (Side-by-Side)
        Row(
          children: [
            Expanded(
              child: GlassSelect<String>(
                label: 'Slide Transition',
                value: state.theme.transitionType,
                items: const [
                  GlassSelectItem(value: 'fade', label: 'Fade (Crossfade)'),
                  GlassSelectItem(value: 'slide', label: 'Slide (Push)'),
                  GlassSelectItem(value: 'rise', label: 'Rise (Slide Up)'),
                  GlassSelectItem(value: 'zoom', label: 'Zoom In (Scale Up)'),
                  GlassSelectItem(value: 'zoom_out', label: 'Settle (Scale Down)'),
                  GlassSelectItem(value: 'cut', label: 'Cut (Instant)'),
                ],
                onChanged: (val) {
                  if (val != null) {
                    displaySync.updateTheme(
                      state.theme.copyWith(transitionType: val),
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
