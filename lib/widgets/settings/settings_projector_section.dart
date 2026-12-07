import 'package:flutter/material.dart';

import '../../services/idle_return_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'settings_arrow_nav_scope.dart';
import 'settings_content.dart';

/// Projector output that is not about looks: how much of a long section fits on
/// one slide, and what the screen should do on its own when nobody is driving it.
class SettingsProjectorSection extends StatelessWidget {
  final bool idleReturnEnabled;
  final int idleMinutes;
  final ValueChanged<bool> onIdleReturnChanged;
  final ValueChanged<int> onIdleMinutesChanged;

  /// Lyric rows per projected slide — the same value the monitor's output
  /// styling edits, surfaced here so it is findable by search.
  final int slideLines;
  final ValueChanged<int> onSlideLinesChanged;

  const SettingsProjectorSection({
    super.key,
    required this.idleReturnEnabled,
    required this.idleMinutes,
    required this.onIdleReturnChanged,
    required this.onIdleMinutesChanged,
    required this.slideLines,
    required this.onSlideLinesChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          title: 'Lines per slide',
          description:
              'Long verses and choruses paginate past this many rows. Fewer rows means bigger text from the back rows; more rows means fewer advances mid-song.',
          child: ArrowNavigableRow(
            onActivateDirectional: (forward) {
              final choices = LinesPerSlideSelect.choices;
              final idx = choices.indexOf(slideLines);
              if (idx == -1) return;
              final step = forward ? 1 : -1;
              onSlideLinesChanged(
                choices[(idx + step + choices.length) % choices.length],
              );
            },
            builder: (context, focused) => LinesPerSlideSelect(
              value: slideLines,
              onChanged: onSlideLinesChanged,
            ),
          ),
        ),
        const SizedBox(height: 20),
        SettingsGroup(
          title: 'Screen protection',
          description: 'What the projector does when nobody is driving it.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SettingsRow(
                label: 'Return to splash when idle',
                description:
                    'Puts the church splash back after the time below with nothing new fired.',
                control: ArrowNavigableRow(
                  onActivate: () => onIdleReturnChanged(!idleReturnEnabled),
                  builder: (context, focused) => Switch(
                    value: idleReturnEnabled,
                    activeThumbColor: colors.goldPrimary,
                    onChanged: onIdleReturnChanged,
                  ),
                ),
              ),
              const Divider(height: 20),
              SettingsRow(
                label: 'Idle time before return',
                description: idleReturnEnabled
                    ? 'How long the screen waits before returning to the splash.'
                    : 'Enable the switch above to use this setting.',
                control: SizedBox(
                  width: 150,
                  child: GlassSelect<int>(
                    value: idleMinutes,
                    prefixIcon: Icon(
                      Icons.timer_outlined,
                      size: 15,
                      color: colors.goldPrimary,
                    ),
                    items: [
                      for (final minutes in IdleReturnService.minuteChoices)
                        GlassSelectItem(
                          value: minutes,
                          label: minutes == 60 ? '1 hour' : '$minutes min',
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) onIdleMinutesChanged(v);
                    },
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 15,
                    color: colors.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Playing video, a running countdown, an on-air alert and a blackout all pause the timer.',
                      style: OutfitStyle.get(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
