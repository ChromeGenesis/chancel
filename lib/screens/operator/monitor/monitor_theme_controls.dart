import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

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
    final isSelected =
        state.theme.preset == id && state.theme.customBg.isEmpty;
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
        const SizedBox(height: 12),
        Divider(color: colors.border.withAlpha(20)),
        const SizedBox(height: 6),

        // Theme & Typography Controls
        Text(
          'OUTPUT STYLING & THEMES',
          style: GoogleFonts.outfit(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),

        // Preset Theme Color Chips
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _buildPresetChip(context, 'vantablack', 'Vantablack'),
            _buildPresetChip(context, 'midnight', 'Midnight Gold'),
            _buildPresetChip(context, 'navy', 'Navy Sanctuary'),
            _buildPresetChip(context, 'emerald', 'Emerald Grace'),
            _buildPresetChip(context, 'crimson', 'Crimson Praise'),
          ],
        ),
        const SizedBox(height: 12),

        // Font Scale Dropdown (GlassSelect)
        GlassSelect<String>(
          label: 'Screen Font Scale',
          value: state.theme.fontSize,
          items: const [
            GlassSelectItem(value: 'large', label: 'Large (42px)'),
            GlassSelectItem(value: 'xlarge', label: 'Very Large (54px)'),
            GlassSelectItem(
              value: 'huge',
              label: 'Huge (68px) - Recommended',
            ),
            GlassSelectItem(
              value: 'massive',
              label: 'Massive (88px) - High Contrast',
            ),
          ],
          onChanged: (val) {
            if (val != null) {
              displaySync.updateTheme(state.theme.copyWith(fontSize: val));
            }
          },
        ),
        const SizedBox(height: 10),

        // Header Scale Dropdown (GlassSelect)
        GlassSelect<String>(
          label: 'Reference Header Size',
          value: state.theme.headerSize,
          items: const [
            GlassSelectItem(value: 'auto', label: 'Auto (Proportional)'),
            GlassSelectItem(value: 'small', label: 'Small Reference'),
            GlassSelectItem(value: 'medium', label: 'Medium Reference'),
            GlassSelectItem(value: 'large', label: 'Large Reference'),
            GlassSelectItem(value: 'xlarge', label: 'Extra Large Reference'),
          ],
          onChanged: (val) {
            if (val != null) {
              displaySync.updateTheme(state.theme.copyWith(headerSize: val));
            }
          },
        ),
        const SizedBox(height: 10),

        // Typography Font Family
        GlassSelect<String>(
          label: 'Typography Style',
          value: state.theme.fontFamily,
          items: const [
            GlassSelectItem(value: 'segoe', label: 'Modern Sans (Outfit)'),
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
      ],
    );
  }
}
