import 'package:flutter/material.dart';

import '../../../../services/theme_service.dart';
import '../../../../widgets/glass_widgets.dart';

class StageCuePresetItem {
  final String title;
  final String subtitle;
  final int duration;
  final IconData icon;

  const StageCuePresetItem({
    required this.title,
    required this.subtitle,
    required this.duration,
    required this.icon,
  });
}

class StageCuePicker extends StatelessWidget {
  final String currentTitle;
  final ValueChanged<StageCuePresetItem> onPresetSelected;

  const StageCuePicker({
    super.key,
    required this.currentTitle,
    required this.onPresetSelected,
  });

  static const List<StageCuePresetItem> presets = [
    StageCuePresetItem(
      title: 'Welcome & Pastoral Greetings',
      subtitle: 'Guest Reception & Announcements',
      duration: 5,
      icon: Icons.waving_hand_outlined,
    ),
    StageCuePresetItem(
      title: 'Opening Prayer & Invocation',
      subtitle: 'Service Dedication & Thanksgiving',
      duration: 5,
      icon: Icons.volunteer_activism_outlined,
    ),
    StageCuePresetItem(
      title: 'Praise & Worship Session',
      subtitle: 'Worship Team & Choir Ministrations',
      duration: 20,
      icon: Icons.music_note_rounded,
    ),
    StageCuePresetItem(
      title: 'Congregational Scripture Reading',
      subtitle: 'Passage Declaration & Reading',
      duration: 5,
      icon: Icons.menu_book_outlined,
    ),
    StageCuePresetItem(
      title: 'Announcements & Upcoming Events',
      subtitle: 'Church Secretary / Video Notices',
      duration: 5,
      icon: Icons.campaign_outlined,
    ),
    StageCuePresetItem(
      title: 'Sermon / Main Message',
      subtitle: 'Pastor / Guest Minister',
      duration: 40,
      icon: Icons.mic_external_on_outlined,
    ),
    StageCuePresetItem(
      title: 'Tithes, Offering & Ministrations',
      subtitle: 'Giving & Financial Blessing',
      duration: 8,
      icon: Icons.payments_outlined,
    ),
    StageCuePresetItem(
      title: 'Altar Call & Healing Ministry',
      subtitle: 'Salvation & Personal Ministry',
      duration: 10,
      icon: Icons.favorite_border_rounded,
    ),
    StageCuePresetItem(
      title: 'Holy Communion Session',
      subtitle: 'The Lord\'s Supper & Fellowship',
      duration: 15,
      icon: Icons.wine_bar_outlined,
    ),
    StageCuePresetItem(
      title: 'Benediction & Closing Blessing',
      subtitle: 'Pastoral Blessing & Dismissal',
      duration: 3,
      icon: Icons.star_border_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quick Stage Event & Agenda Presets',
          style: OutfitStyle.get(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: colors.foreground,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: SingleChildScrollView(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: presets.map((preset) {
                final isChosen = currentTitle == preset.title;
                return HoverBuilder(
                  builder: (context, isHovered) {
                    return GestureDetector(
                      onTap: () => onPresetSelected(preset),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: isChosen
                              ? colors.primary.withAlpha(isDark ? 45 : 35)
                              : isHovered
                                  ? colors.surface.withAlpha(isDark ? 140 : 180)
                                  : colors.surface.withAlpha(isDark ? 80 : 110),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isChosen
                                ? colors.primary
                                : colors.border.withAlpha(isDark ? 40 : 30),
                            width: isChosen ? 1.4 : 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              preset.icon,
                              size: 13,
                              color: isChosen ? colors.primary : colors.textSecondary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              preset.title,
                              style: OutfitStyle.get(
                                fontSize: 11.5,
                                fontWeight: isChosen ? FontWeight.bold : FontWeight.w500,
                                color: isChosen ? colors.primary : colors.foreground,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: colors.surface.withAlpha(isDark ? 100 : 130),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '${preset.duration}m',
                                style: OutfitStyle.get(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }
}
