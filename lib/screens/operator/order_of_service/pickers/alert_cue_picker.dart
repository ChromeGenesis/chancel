import 'package:flutter/material.dart';

import '../../../../models/models.dart';
import '../../../../services/database/app_database.dart';
import '../../../../services/database/database_seeder.dart';
import '../../../../services/theme_service.dart';
import '../../../../widgets/glass_widgets.dart';

class AlertCuePicker extends StatelessWidget {
  final String currentTitle;
  final ValueChanged<String> onAlertSelected;

  const AlertCuePicker({
    super.key,
    required this.currentTitle,
    required this.onAlertSelected,
  });

  List<String> _getAlerts() {
    final dbPresets = AppDatabase.instance.getPresets(
      type: ServiceCueType.alert,
    );
    final items = dbPresets.isNotEmpty
        ? dbPresets
        : DatabaseSeeder.defaultAlertPresets;
    return items.map((p) => p.title).toList();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final samples = _getAlerts();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Preset Marquee Notices',
          style: OutfitStyle.get(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: colors.foreground,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: samples.map((txt) {
            final isChosen = currentTitle == txt;
            return GlassChip(
              label: txt,
              isSelected: isChosen,
              onTap: () => onAlertSelected(txt),
            );
          }).toList(),
        ),
      ],
    );
  }
}
