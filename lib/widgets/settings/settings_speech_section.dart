import 'package:flutter/material.dart';

import '../../services/settings_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'settings_arrow_nav_scope.dart';

class SettingsSpeechSection extends StatelessWidget {
  final TextEditingController keyController;
  final double hypothesisThreshold;
  final ValueChanged<double> onThresholdChanged;

  const SettingsSpeechSection({
    super.key,
    required this.keyController,
    required this.hypothesisThreshold,
    required this.onThresholdChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isRecommended =
        (hypothesisThreshold - SettingsService.defaultHypothesisThreshold)
            .abs() <
        0.005;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel(
          'Deepgram Live Speech API Key',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
          isUppercase: false,
        ),
        const SizedBox(height: 4),
        ArrowNavigableRow(
          // ←/→ intentionally do nothing here: editing an API key with
          // arrows must behave like a normal text field.
          builder: (context, focused) => TextField(
            controller: keyController,
            obscureText: true,
            style: OutfitStyle.get(fontSize: 12, color: colors.textPrimary),
            decoration: glassInputDecoration(
              context: context,
              hintText: 'Paste Deepgram API Key (nova-3 model)',
              prefixIcon: Icon(Icons.key, size: 16, color: colors.goldPrimary),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Processes preacher audio in real-time in ~200ms with near-zero latency.',
          style: OutfitStyle.get(fontSize: 10.5, color: colors.textSecondary),
        ),
        const SizedBox(height: 16),

        // ── Hypothesis threshold slider ───────────────────────────────────
        Row(
          children: [
            const SectionLabel(
              'Auto-Detect Confidence Threshold',
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0,
              isUppercase: false,
            ),
            const Spacer(),
            if (!isRecommended)
              GestureDetector(
                onTap: () => onThresholdChanged(
                  SettingsService.defaultHypothesisThreshold,
                ),
                child: Text(
                  'Reset',
                  style: OutfitStyle.get(
                    fontSize: 10,
                    color: colors.goldPrimary,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        ArrowNavigableRow(
          onActivateDirectional: (forward) {
            // ←/→ nudge the threshold one division (0.01) in the pressed
            // direction. The slider itself stays clickable/draggable for
            // exact positioning. ↑/↓ never reach this row's value: the
            // Material slider's own focus node (which would otherwise eat
            // ↑/↓ AND ←/→ natively, double-adjusting while the scope also
            // moved focus) is disabled via canRequestFocus: false below.
            final step = (1.00 - 0.50) / 50;
            final next = (hypothesisThreshold + (forward ? step : -step)).clamp(
              0.50,
              1.00,
            );
            onThresholdChanged(next);
          },
          builder: (context, focused) => Row(
            children: [
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: colors.goldPrimary,
                    inactiveTrackColor: colors.borderSubtle,
                    thumbColor: colors.goldPrimary,
                    overlayColor: colors.goldPrimary.withAlpha(30),
                    trackHeight: 2.5,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                    ),
                  ),
                  child: Focus(
                    // The slider's internal focus node consumes arrow keys
                    // natively — with it enabled, → both nudged the value
                    // (scope activation) and shifted focus toward the next
                    // control. Killing the node makes the scope's ←/→ the
                    // single source of truth for this row's value.
                    canRequestFocus: false,
                    child: Slider(
                      value: hypothesisThreshold,
                      min: 0.50,
                      max: 1.00,
                      divisions: 50,
                      onChanged: onThresholdChanged,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 38,
                child: Text(
                  '${(hypothesisThreshold * 100).round()}%',
                  style: OutfitStyle.get(
                    fontSize: 12,
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.right,
                ),
              ),
            ],
          ),
        ),
        if (isRecommended)
          Text(
            '✦ Recommended (85%) — best balance of sensitivity and accuracy.',
            style: OutfitStyle.get(
              fontSize: 10,
              color: colors.goldPrimary.withAlpha(200),
            ),
          )
        else
          Text(
            hypothesisThreshold < SettingsService.defaultHypothesisThreshold
                ? 'Lower threshold → triggers more easily, higher false-positive risk.'
                : 'Higher threshold → more conservative, may miss fast-spoken references.',
            style: OutfitStyle.get(fontSize: 10, color: colors.textSecondary),
          ),
      ],
    );
  }
}
