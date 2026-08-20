import 'package:flutter/material.dart';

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

  static const List<String> samples = [
    'Nursery Call: Parent of Baby #12 please come to the nursery',
    'Vehicle Notice: Silver Sedan blocking the entrance driveway',
    'Giving: Tithes & Offerings can be transferred to First Bank',
    'Welcome to all our first time worshippers today!',
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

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
