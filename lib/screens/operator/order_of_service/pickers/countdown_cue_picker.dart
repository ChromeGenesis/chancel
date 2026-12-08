import 'package:flutter/material.dart';

import '../../../../models/models.dart';
import '../../../../services/database/app_database.dart';
import '../../../../services/database/database_seeder.dart';
import '../../../../services/theme_service.dart';
import '../../../../widgets/glass_widgets.dart';

class CountdownPresetItem {
  final String label;
  final int seconds;

  const CountdownPresetItem({required this.label, required this.seconds});
}

class CountdownCuePicker extends StatelessWidget {
  final int selectedSeconds;
  final void Function(int seconds, String title, int durationMin)
  onPresetSelected;

  const CountdownCuePicker({
    super.key,
    required this.selectedSeconds,
    required this.onPresetSelected,
  });

  List<CountdownPresetItem> _getPresets() {
    final dbPresets = AppDatabase.instance.getPresets(
      type: ServiceCueType.countdown,
    );
    final items = dbPresets.isNotEmpty
        ? dbPresets
        : DatabaseSeeder.defaultCountdownPresets;
    return items.map((p) {
      final secs =
          p.payload['countdownSeconds'] as int? ?? (p.durationMinutes * 60);
      return CountdownPresetItem(label: '${secs ~/ 60} Minutes', seconds: secs);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final presets = _getPresets();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Preset Countdown Timers',
          style: OutfitStyle.get(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: colors.foreground,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: presets.map((p) {
            final isSelected = selectedSeconds == p.seconds;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: GlassButton(
                  label: p.label,
                  isPrimary: isSelected,
                  icon: const Icon(Icons.timer_outlined, size: 14),
                  onPressed: () => onPresetSelected(
                    p.seconds,
                    'Pre-Service Countdown (${p.seconds ~/ 60}m)',
                    p.seconds ~/ 60,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}
