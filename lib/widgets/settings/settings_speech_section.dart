import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:record/record.dart';

import '../../services/secure_settings.dart';
import '../../services/settings_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'settings_arrow_nav_scope.dart';
import 'settings_content.dart';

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

  Widget _inlineAction(
    BuildContext context,
    String label,
    VoidCallback? onPressed,
  ) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: const Size(0, 26),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(
        label,
        style: OutfitStyle.get(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: context.colors.goldPrimary,
        ),
      ),
    );
  }

  Widget _slider(
    BuildContext context, {
    required double value,
    required double min,
    required double max,
    required int divisions,
    required String valueLabel,
    required ValueChanged<double> onChanged,
    required void Function(bool forward) onStep,
    required double valueWidth,
  }) {
    final colors = context.colors;
    return ArrowNavigableRow(
      onActivateDirectional: onStep,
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
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              ),
              child: Focus(
                // The slider's own focus node would eat arrow keys natively
                // and double-adjust the value while the scope also moves.
                canRequestFocus: false,
                child: Slider(
                  value: value,
                  min: min,
                  max: max,
                  divisions: divisions,
                  onChanged: onChanged,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: valueWidth,
            child: Text(
              valueLabel,
              textAlign: TextAlign.right,
              style: OutfitStyle.get(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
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

    final keyGroup = SettingsGroup(
      title: 'Deepgram live speech',
      description:
          'Processes preacher audio in real time with near-zero latency. '
          'The key stays on this computer.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SettingsField(
            label: 'API key',
            description: 'Paste the Deepgram key for the nova-3 model.',
            maxWidth: 620,
            child: ArrowNavigableRow(
              // ←/→ intentionally do nothing here: editing an API key with
              // arrows must behave like a normal text field.
              builder: (context, focused) => TextField(
                controller: keyController,
                focusNode: keyFocusNode,
                obscureText: true,
                style: OutfitStyle.get(fontSize: 14, color: colors.textPrimary),
                decoration: glassInputDecoration(
                  context: context,
                  hintText: 'Paste Deepgram API key',
                  prefixIcon: Icon(
                    Icons.key,
                    size: 16,
                    color: colors.goldPrimary,
                  ),
                ),
              ),
            ),
          ),
          if (!SecureSettings.secureStorageAvailable)
            SettingsNotice(
              'No system keyring available — keys are stored in plaintext '
              'preferences on this machine.',
              color: colors.roseDanger,
            )
          else
            const SettingsHint(
              'Audio is sent to Deepgram only while live listening is on.',
            ),
        ],
      ),
    );

    final recognition = SettingsGroup(
      title: 'Recognition',
      description: 'How eagerly a spoken reference becomes a citation.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsField(
            label: 'Auto-detect confidence',
            trailing: isRecommended
                ? null
                : _inlineAction(
                    context,
                    'Reset',
                    () => onThresholdChanged(
                      SettingsService.defaultHypothesisThreshold,
                    ),
                  ),
            maxWidth: double.infinity,
            child: _slider(
              context,
              value: hypothesisThreshold,
              min: 0.50,
              max: 1.00,
              divisions: 50,
              valueLabel: '${(hypothesisThreshold * 100).round()}%',
              valueWidth: 42,
              onChanged: onThresholdChanged,
              onStep: (forward) {
                const step = (1.00 - 0.50) / 50;
                final next = (hypothesisThreshold + (forward ? step : -step))
                    .clamp(0.50, 1.00);
                onThresholdChanged(next);
              },
            ),
          ),
          Text(
            isRecommended
                ? '85% is the recommended balance of sensitivity and accuracy.'
                : hypothesisThreshold <
                      SettingsService.defaultHypothesisThreshold
                ? 'Lower threshold triggers more easily, with more false '
                      'positives.'
                : 'Higher threshold is more conservative and may miss '
                      'fast-spoken references.',
            style: OutfitStyle.get(
              fontSize: 13,
              height: 1.4,
              color: isRecommended ? colors.goldPrimary : colors.textSecondary,
            ),
          ),
        ],
      ),
    );

    final audio = SettingsGroup(
      title: 'Audio input',
      description: 'Only the live speech feed uses this, not the projector.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsField(
            label: 'Microphone',
            trailing: onRefreshMics == null
                ? null
                : _inlineAction(context, 'Rescan', onRefreshMics),
            maxWidth: double.infinity,
            child: ArrowNavigableRow(
              onActivateDirectional: (forward) {
                // Walk the device rows in the pressed direction, wrapping.
                final items = _deviceItems;
                if (items.length < 2) return;
                final idx = items.indexWhere(
                  (item) => item.value == micDeviceId,
                );
                final step = forward ? 1 : -1;
                final next =
                    items[(idx + step + items.length) % items.length].value;
                final match = micDevices.where((device) => device.id == next);
                onMicDeviceChanged(match.isEmpty ? null : match.first);
              },
              builder: (context, focused) => GlassSelect<String>(
                value: micDeviceId,
                prefixIcon: Icon(
                  Icons.mic_none_rounded,
                  size: 15,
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
          ),
          Text(
            micDevices.isEmpty
                ? 'No microphones listed yet — hit Rescan, or leave it on the '
                      'system default.'
                : 'A USB lapel mic on the preacher beats the room mic every '
                      'time.',
            style: OutfitStyle.get(
              fontSize: 13,
              height: 1.4,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 18),
          SettingsField(
            label: 'Input gain',
            trailing: isDefaultGain
                ? null
                : _inlineAction(
                    context,
                    'Reset',
                    () => onMicGainChanged(SettingsService.defaultMicGain),
                  ),
            maxWidth: double.infinity,
            child: _slider(
              context,
              value: micGain,
              min: SettingsService.minMicGain,
              max: SettingsService.maxMicGain,
              divisions: 35,
              valueLabel: gainLabel(micGain),
              valueWidth: 60,
              onChanged: onMicGainChanged,
              onStep: (forward) {
                final step =
                    (SettingsService.maxMicGain - SettingsService.minMicGain) /
                    35;
                final next = (micGain + (forward ? step : -step)).clamp(
                  SettingsService.minMicGain,
                  SettingsService.maxMicGain,
                );
                onMicGainChanged(next);
              },
            ),
          ),
          Text(
            isDefaultGain
                ? 'Unity (×1.0) — gain is applied to the audio sent to '
                      'Deepgram, not the projector feed.'
                : micGain > SettingsService.defaultMicGain
                ? 'Boosting ×${micGain.toStringAsFixed(1)} helps a quiet mic, '
                      'but too much lifts room noise and mishears more.'
                : 'Cutting ×${micGain.toStringAsFixed(1)} tames a hot desk or '
                      'a mic that is clipping.',
            style: OutfitStyle.get(
              fontSize: 13,
              height: 1.4,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        keyGroup,
        const SizedBox(height: 30),
        SettingsColumns(left: recognition, right: audio),
      ],
    );
  }
}
