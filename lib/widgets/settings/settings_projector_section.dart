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

    final slideLayout = SettingsGroup(
      title: 'Slide layout',
      description:
          'Long verses and choruses paginate past this many rows. Fewer rows '
          'means bigger text from the back; more rows means fewer advances '
          'mid-song.',
      child: SettingsField(
        label: 'Lines per slide',
        maxWidth: 260,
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
    );

    final idleSelect = GlassSelect<int>(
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
    );

    final screenProtection = SettingsGroup(
      title: 'Screen protection',
      description: 'What the projector does when nobody is driving it.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsRows(
            children: [
              SettingsRow(
                label: 'Return to splash when idle',
                description:
                    'Puts the church splash back after the time below with '
                    'nothing new fired.',
                controlMaxWidth: 80,
                control: ArrowNavigableRow(
                  onActivate: () => onIdleReturnChanged(!idleReturnEnabled),
                  builder: (context, focused) => Switch(
                    value: idleReturnEnabled,
                    activeThumbColor: colors.goldPrimary,
                    onChanged: onIdleReturnChanged,
                  ),
                ),
              ),
              SettingsRow(
                label: 'Idle time before return',
                description: idleReturnEnabled
                    ? 'How long the screen waits before returning to the splash.'
                    : 'Turn on Return to splash to use this timing.',
                controlMaxWidth: 160,
                control: idleReturnEnabled
                    ? ArrowNavigableRow(
                        onActivateDirectional: (forward) {
                          final choices = IdleReturnService.minuteChoices;
                          final idx = choices.indexOf(idleMinutes);
                          if (idx == -1) return;
                          final step = forward ? 1 : -1;
                          onIdleMinutesChanged(
                            choices[(idx + step + choices.length) %
                                choices.length],
                          );
                        },
                        builder: (context, focused) => idleSelect,
                      )
                    : Opacity(opacity: 0.7, child: idleSelect),
              ),
            ],
          ),
          const SettingsHint(
            'Playing video, a running countdown, an on-air alert and a blackout '
            'all pause the timer.',
          ),
        ],
      ),
    );

    return SettingsColumns(left: slideLayout, right: screenProtection);
  }
}
