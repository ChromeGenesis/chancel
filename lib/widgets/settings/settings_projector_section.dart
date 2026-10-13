import 'package:flutter/material.dart';

import '../../services/idle_return_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'settings_arrow_nav_scope.dart';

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
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel('LINES PER SLIDE', fontSize: 11),
        const SizedBox(height: 4),
        Text(
          'A long verse or chorus paginates into several slides past this many '
          'rows. Fewer rows means bigger text from the back rows; more rows '
          'means fewer advances mid-song.',
          style: OutfitStyle.get(fontSize: 10.5, color: colors.textSecondary),
        ),
        const SizedBox(height: 8),
        ArrowNavigableRow(
          onActivateDirectional: (forward) {
            // ←/→ step through the offered counts, in the same order the
            // dropdown lists them.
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
        const SizedBox(height: 14),
        const SectionLabel('SCREEN PROTECTION'),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Return to splash when idle',
                    style: OutfitStyle.get(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: colors.foreground,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Puts the church splash back on the projector after the '
                    'time below with nothing new fired. Off by default.',
                    style: OutfitStyle.get(
                      fontSize: 10.5,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ArrowNavigableRow(
              // ←/→ flip the switch, like every other row in this modal.
              onActivate: () => onIdleReturnChanged(!idleReturnEnabled),
              builder: (context, focused) => Switch(
                value: idleReturnEnabled,
                activeThumbColor: colors.goldPrimary,
                onChanged: onIdleReturnChanged,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                'Idle time before the splash returns',
                style: OutfitStyle.get(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: idleReturnEnabled
                      ? colors.textPrimary
                      : colors.textMuted,
                ),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 130,
              child: GlassSelect<int>(
                value: idleMinutes,
                prefixIcon: Icon(
                  Icons.timer_outlined,
                  size: 13,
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
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(Icons.info_outline_rounded, size: 12, color: colors.textMuted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Playing video, a running countdown, an on-air alert and a '
                'blackout all pause the timer — it only replaces content the '
                'operator has stopped driving.',
                style: OutfitStyle.get(
                  fontSize: 10.5,
                  color: colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
