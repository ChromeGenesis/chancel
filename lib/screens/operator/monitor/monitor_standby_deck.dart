import 'package:flutter/material.dart';

import '../../../../models/models.dart';
import '../../../../services/theme_service.dart';
import '../../../../widgets/glass_widgets.dart';

/// Standby and photo display status deck for the operator monitor.
class MonitorStandbyDeck extends StatelessWidget {
  final DisplayState state;

  const MonitorStandbyDeck({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isPhoto = state.contentType == ContentType.photo;

    final String title;
    final String subtitle;
    final IconData icon;
    final Color iconColor;

    if (isPhoto) {
      title = 'PHOTO DISPLAY LIVE';
      subtitle = state.activePhotoPath.split(r'[\/]').last;
      icon = Icons.image;
      iconColor = colors.primary;
    } else {
      title = 'LIVE FEED READY';
      subtitle = 'Standby for cue or presentation';
      icon = Icons.sensors;
      iconColor = colors.emeraldLive;
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: iconColor),
            const SizedBox(width: 6),
            Text(
              title,
              style: OutfitStyle.get(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
                color: iconColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: OutfitStyle.get(fontSize: 10, color: colors.textMuted),
        ),
      ],
    );
  }
}
