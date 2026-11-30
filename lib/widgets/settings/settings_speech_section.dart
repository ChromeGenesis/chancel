import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:record/record.dart';

import '../../services/secure_settings.dart';
import '../../services/settings_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'settings_arrow_nav_scope.dart';

class SettingsSpeechSection extends StatelessWidget {
  final TextEditingController keyController;

  /// Attached to the API key input so the modal can put the caret straight
  /// into it when the dialog was opened because this key is what the operator
  /// is missing. Null when no jump was requested.
  final FocusNode? keyFocusNode;

  final double hypothesisThreshold;
  final ValueChanged<double> onThresholdChanged;

  /// Microphones the OS reports. Empty until the first scan lands; the picker
  /// still works with just the system-default row.
  final List<InputDevice> micDevices;
  final String micDeviceId;
  final String micDeviceLabel;
  final double micGain;

  /// Commits a device choice. `null` means "system default" (stored as '').
  final ValueChanged<InputDevice?> onMicDeviceChanged;
  final ValueChanged<double> onMicGainChanged;
  final VoidCallback? onRefreshMics;

  const SettingsSpeechSection({
    super.key,
    required this.keyController,
    this.keyFocusNode,
    required this.hypothesisThreshold,
    required this.onThresholdChanged,
    this.micDevices = const [],
    this.micDeviceId = '',
    this.micDeviceLabel = '',
    this.micGain = SettingsService.defaultMicGain,
    this.onMicDeviceChanged = _noopMicDevice,
    this.onMicGainChanged = _noopMicGain,
    this.onRefreshMics,
  });

  static void _noopMicDevice(InputDevice? _) {}
  static void _noopMicGain(double _) {}

  /// Dropdown rows: the system default plus every enumerated device.
  ///
  /// A saved device the OS no longer lists is appended as "Not connected"
  /// rather than letting the selection silently snap back to the default —
  /// unplugging a USB mic must not look like losing the setting.
  List<GlassSelectItem<String>> get _deviceItems {
    final items = <GlassSelectItem<String>>[
      const GlassSelectItem(value: '', label: 'System default'),
      for (final device in micDevices)
        GlassSelectItem(
          value: device.id,
          label: device.label,
          subtitle: device.type == InputDeviceType.unknown
              ? null
              : _typeLabel(device.type),
        ),
    ];
    if (micDeviceId.isNotEmpty &&
        !micDevices.any((device) => device.id == micDeviceId)) {
      items.add(
        GlassSelectItem(
          value: micDeviceId,
          label: micDeviceLabel.isEmpty ? micDeviceId : micDeviceLabel,
          subtitle: 'Not connected — using system default',
        ),
      );
    }
    return items;
  }

  static String _typeLabel(InputDeviceType type) => switch (type) {
    InputDeviceType.usb => 'USB',
    InputDeviceType.builtIn => 'Built-in',
    InputDeviceType.lineIn => 'Line-in',
    InputDeviceType.hdmi => 'HDMI',
    InputDeviceType.thunderbolt => 'Thunderbolt',
    InputDeviceType.displayPort => 'DisplayPort',
    InputDeviceType.airPlay => 'AirPlay',
    InputDeviceType.bluetoothSco ||
    InputDeviceType.bluetoothA2dp ||
    InputDeviceType.bluetoothLe => 'Bluetooth',
    InputDeviceType.wiredHeadset => 'Headset',
    InputDeviceType.unknown => 'Input',
  };

  /// Gain shown the way a sound operator reads it: dB relative to unity,
  /// with the raw multiplier alongside for a quick sanity check.
  static String gainLabel(double gain) {
    final db = 20 * (math.log(gain) / math.ln10);
    final rounded = db.abs() < 0.05 ? '0.0' : db.toStringAsFixed(1);
    final sign = db > 0.05 ? '+' : '';
    return '$sign$rounded dB';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isRecommended =
        (hypothesisThreshold - SettingsService.defaultHypothesisThreshold)
            .abs() <
        0.005;
    final isDefaultGain =
        (micGain - SettingsService.defaultMicGain).abs() < 0.005;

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
            focusNode: keyFocusNode,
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
        if (!SecureSettings.secureStorageAvailable)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'No system keyring available — keys are stored in plaintext preferences.',
              style: OutfitStyle.get(
                fontSize: 10.5,
                color: colors.roseDanger,
              ),
            ),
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
        const SizedBox(height: 16),

        // ── Capture input: which mic, and how hard it is driven ────────────
        Row(
          children: [
            const SectionLabel(
              'Capture Microphone',
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0,
              isUppercase: false,
            ),
            const Spacer(),
            if (onRefreshMics != null)
              GestureDetector(
                onTap: onRefreshMics,
                child: Text(
                  'Rescan',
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
            // ←/→ walk the device rows in the pressed direction, wrapping,
            // mirroring the dropdown's own cycling.
            final items = _deviceItems;
            if (items.length < 2) return;
            final idx = items.indexWhere((item) => item.value == micDeviceId);
            final step = forward ? 1 : -1;
            final next = items[(idx + step + items.length) % items.length].value;
            final match = micDevices.where((device) => device.id == next);
            onMicDeviceChanged(match.isEmpty ? null : match.first);
          },
          builder: (context, focused) => GlassSelect<String>(
            value: micDeviceId,
            prefixIcon: Icon(
              Icons.mic_none_rounded,
              size: 13,
              color: colors.goldPrimary,
            ),
            items: _deviceItems,
            onChanged: (id) {
              if (id == null) return;
              final match = micDevices.where((device) => device.id == id);
              onMicDeviceChanged(match.isEmpty ? null : match.first);
            },
          ),
        ),
        const SizedBox(height: 6),
        Text(
          micDevices.isEmpty
              ? 'No microphones listed yet — hit Rescan, or leave it on the '
                    'system default.'
              : 'Only the Deepgram live feed uses this. A USB lapel mic on the '
                    'preacher beats the room mic every time.',
          style: OutfitStyle.get(fontSize: 10.5, color: colors.textSecondary),
        ),
        const SizedBox(height: 14),

        // ── Input gain ────────────────────────────────────────────────────
        Row(
          children: [
            const SectionLabel(
              'Input Gain',
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0,
              isUppercase: false,
            ),
            const Spacer(),
            if (!isDefaultGain)
              GestureDetector(
                onTap: () =>
                    onMicGainChanged(SettingsService.defaultMicGain),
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
            // ←/→ nudge the gain one step (0.1×) in the pressed direction;
            // ←/→ below. Same division count as the slider.
            final step = (SettingsService.maxMicGain - SettingsService.minMicGain) / 35;
            final next = (micGain + (forward ? step : -step)).clamp(
              SettingsService.minMicGain,
              SettingsService.maxMicGain,
            );
            onMicGainChanged(next);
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
                    // Same reason as the threshold slider: the Material focus
                    // node would eat ←/→ natively and double-adjust the value
                    // while the scope also moved focus.
                    canRequestFocus: false,
                    child: Slider(
                      value: micGain,
                      min: SettingsService.minMicGain,
                      max: SettingsService.maxMicGain,
                      divisions: 35,
                      onChanged: onMicGainChanged,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 58,
                child: Text(
                  gainLabel(micGain),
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
        Text(
          isDefaultGain
              ? 'Unity (×1.0) — gain is applied to the audio sent to Deepgram, '
                    'not to the projector feed.'
              : micGain > SettingsService.defaultMicGain
              ? 'Boosting ×${micGain.toStringAsFixed(1)} — helps a quiet mic, '
                    'but too much lifts room noise and mishears more.'
              : 'Cutting ×${micGain.toStringAsFixed(1)} — tames a hot desk or '
                    'a mic that is clipping.',
          style: OutfitStyle.get(fontSize: 10, color: colors.textSecondary),
        ),
      ],
    );
  }
}
