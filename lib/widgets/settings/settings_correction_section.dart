import 'package:flutter/material.dart';

import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'settings_arrow_nav_scope.dart';
import 'settings_content.dart';

/// Known OpenAI-compatible provider presets for the transcript-correction
/// LLM pass.
const Map<String, ({String baseUrl, String model})> kCorrectionProviderPresets =
    {
      'Groq': (
        baseUrl: 'https://api.groq.com/openai/v1',
        model: 'llama-3.3-70b-versatile',
      ),
      'Gemini': (
        baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
        model: 'gemini-2.5-flash-lite',
      ),
      'OpenRouter': (
        baseUrl: 'https://openrouter.ai/api/v1',
        model: 'meta-llama/llama-3.3-70b-instruct:free',
      ),
      'DeepSeek': (
        baseUrl: 'https://api.deepseek.com/v1',
        model: 'deepseek-chat',
      ),
      'Custom': (baseUrl: '', model: ''),
    };

/// Matches the saved base URL + model to a known provider preset, falling
/// back to 'Custom' for anything else.
String detectCorrectionProvider(String baseUrl, String model) {
  final normalized = baseUrl
      .trim()
      .replaceAll(RegExp(r'/+$'), '')
      .toLowerCase();
  for (final entry in kCorrectionProviderPresets.entries) {
    if (entry.key == 'Custom') continue;
    if (normalized == entry.value.baseUrl.toLowerCase() &&
        model.trim() == entry.value.model) {
      return entry.key;
    }
  }
  return 'Custom';
}

/// The optional LLM transcript-correction section of the settings modal.
///
/// Controllers are owned by the caller so the Save action can read the final
/// values directly.
class CorrectionSettingsSection extends StatelessWidget {
  final bool correctionEnabled;
  final ValueChanged<bool> onCorrectionEnabledChanged;
  final TextEditingController keyController;
  final String provider;
  final ValueChanged<String?> onProviderChanged;
  final TextEditingController modelController;
  final TextEditingController baseUrlController;

  /// Attached to the API key input so the modal can put the caret straight
  /// into it when the dialog was opened because this key is what the operator
  /// is missing. Null when no jump was requested.
  ///
  /// Note the input is disabled while [correctionEnabled] is false, so a
  /// request against a disabled field is a no-op — the modal still lands on
  /// the right pane, where the toggle explains itself.
  final FocusNode? keyFocusNode;

  const CorrectionSettingsSection({
    super.key,
    required this.correctionEnabled,
    required this.onCorrectionEnabledChanged,
    required this.keyController,
    required this.provider,
    required this.onProviderChanged,
    required this.modelController,
    required this.baseUrlController,
    this.keyFocusNode,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final providerGroup = SettingsGroup(
      title: 'Provider',
      description:
          'Presets fill the model and endpoint. Switching providers clears '
          'the API key.',
      child: Opacity(
        opacity: correctionEnabled ? 1 : 0.72,
        child: IgnorePointer(
          ignoring: !correctionEnabled,
          child: correctionEnabled
              ? ArrowNavigableRow(
                  onActivateDirectional: (forward) {
                    // ←/→ cycle providers in the pressed direction:
                    // Groq → Gemini → OpenRouter → DeepSeek → Custom.
                    final names = kCorrectionProviderPresets.keys.toList(
                      growable: false,
                    );
                    final idx = names.indexOf(provider);
                    final step = forward ? 1 : -1;
                    onProviderChanged(
                      names[(idx + step + names.length) % names.length],
                    );
                  },
                  builder: (context, focused) => Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ...kCorrectionProviderPresets.keys.map((name) {
                        final selected = provider == name;
                        return GlassChip(
                          label: name,
                          isSelected: selected,
                          onTap: () => onProviderChanged(name),
                        );
                      }),
                    ],
                  ),
                )
              : Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final name in kCorrectionProviderPresets.keys)
                      GlassChip(
                        label: name,
                        isSelected: provider == name,
                        onTap: () {},
                      ),
                  ],
                ),
        ),
      ),
    );

    final connection = SettingsGroup(
      title: 'Connection',
      description:
          'Any OpenAI-compatible endpoint works. The key is stored on this '
          'computer.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsField(
            label: 'Model',
            maxWidth: double.infinity,
            child: TextField(
              controller: modelController,
              enabled: correctionEnabled,
              style: FiraCodeStyle.get(fontSize: 14, color: colors.textPrimary),
              decoration: glassInputDecoration(
                context: context,
                hintText: 'e.g. llama-3.3-70b-versatile',
                prefixIcon: Icon(
                  Icons.memory,
                  size: 16,
                  color: colors.goldPrimary,
                ),
              ),
            ),
          ),
          SettingsField(
            label: 'Base URL',
            maxWidth: double.infinity,
            child: TextField(
              controller: baseUrlController,
              enabled: correctionEnabled,
              style: FiraCodeStyle.get(fontSize: 14, color: colors.textPrimary),
              decoration: glassInputDecoration(
                context: context,
                hintText: 'https://api.groq.com/openai/v1',
                prefixIcon: Icon(
                  Icons.link,
                  size: 16,
                  color: colors.goldPrimary,
                ),
              ),
            ),
          ),
          SettingsField(
            label: 'API key',
            maxWidth: double.infinity,
            child: TextField(
              controller: keyController,
              focusNode: keyFocusNode,
              obscureText: true,
              enabled: correctionEnabled,
              style: FiraCodeStyle.get(fontSize: 14, color: colors.textPrimary),
              decoration: glassInputDecoration(
                context: context,
                hintText: 'Paste provider API key',
                prefixIcon: Icon(
                  Icons.auto_fix_high,
                  size: 16,
                  color: colors.goldPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          title: 'AI citation correction',
          description:
              'Fixes misheard words and grammar before scripture search. '
              'Optional — the offline dictionary always runs.',
          trailing: ArrowNavigableRow(
            onActivate: () => onCorrectionEnabledChanged(!correctionEnabled),
            builder: (context, focused) => Switch(
              value: correctionEnabled,
              activeThumbColor: colors.goldPrimary,
              onChanged: onCorrectionEnabledChanged,
            ),
          ),
          child: correctionEnabled
              ? const SettingsHint(
                  'Only transcript text is sent to the provider you choose. '
                  'Audio never leaves this computer.',
                )
              : SettingsNotice(
                  'Correction is off. Only the offline misrecognition '
                  'dictionary runs. Turn the switch on to edit provider, '
                  'model and key.',
                ),
        ),
        const SizedBox(height: 28),
        SettingsColumns(left: providerGroup, right: connection),
      ],
    );
  }
}
