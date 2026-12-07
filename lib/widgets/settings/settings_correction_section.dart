import 'package:flutter/material.dart';

import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'settings_arrow_nav_scope.dart';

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

/// The optional LLM transcript-correction section of the settings modal:
/// the enable switch plus provider preset, model, and base URL fields.
///
/// Controllers are owned by the caller so the Save action can read the
/// final values directly.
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'AI Citation Correction & Polish',
                    style: OutfitStyle.get(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: colors.textPrimary,
                    ),
                  ),
                  Text(
                    'Fixes misheard words & grammar before scripture search. '
                    'OpenAI-compatible — works with Groq, Gemini, DeepSeek, OpenRouter.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: OutfitStyle.get(
                      fontSize: 12.5,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ArrowNavigableRow(
              // ←/→ flip the switch — mirrors the segmented-control cycle.
              onActivate: () => onCorrectionEnabledChanged(!correctionEnabled),
              builder: (context, focused) => Switch(
                value: correctionEnabled,
                activeThumbColor: colors.goldPrimary,
                onChanged: onCorrectionEnabledChanged,
              ),
            ),
          ],
        ),
        if (!correctionEnabled)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.surfaceVariant,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.borderSubtle),
              ),
              child: Text(
                'Correction is off. Only the offline misrecognition dictionary '
                'runs. Turn the switch on to edit provider, model and key.',
                style: OutfitStyle.get(
                  fontSize: 12.5,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ),
        const SizedBox(height: 10),
        AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: 1.0,
          child: IgnorePointer(
            ignoring: !correctionEnabled,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.surfaceVariant,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.borderGlass, width: 1.0),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: SectionLabel(
                          'Provider preset',
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0,
                          isUppercase: false,
                        ),
                      ),
                      Text(
                        'Auto-fills optimal model & endpoint',
                        style: OutfitStyle.get(
                          fontSize: 11.5,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  // Registered for arrow traversal ONLY while the feature
                  // is enabled — with the toggle off the row is inert
                  // (IgnorePointer above), and arrowing onto a dead row
                  // made keyboard navigation look broken ("stuck" on an
                  // unresponsive highlight).
                  if (correctionEnabled)
                    ArrowNavigableRow(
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
                    ),
                  const SizedBox(height: 10),
                  const SectionLabel(
                    'Model and endpoint',
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0,
                    isUppercase: false,
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: modelController,
                    enabled: correctionEnabled,
                    style: FiraCodeStyle.get(
                      fontSize: 14,
                      color: colors.textPrimary,
                    ),
                    decoration: glassInputDecoration(
                      context: context,
                      hintText: 'Model ID (e.g. llama-3.3-70b-versatile)',
                      prefixIcon: Icon(
                        Icons.memory,
                        size: 16,
                        color: colors.goldPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    provider == 'Gemini'
                        ? 'Key from aistudio.google.com · presets fill the '
                              'model + base URL'
                        : 'Presets fill model + base URL · switching provider '
                              'clears the API key',
                    style: OutfitStyle.get(
                      fontSize: 12,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: baseUrlController,
                    enabled: correctionEnabled,
                    style: FiraCodeStyle.get(
                      fontSize: 14,
                      color: colors.textPrimary,
                    ),
                    decoration: glassInputDecoration(
                      context: context,
                      hintText: 'Base URL (api.groq.com/openai/v1)',
                      prefixIcon: Icon(
                        Icons.link,
                        size: 16,
                        color: colors.goldPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: keyController,
                    focusNode: keyFocusNode,
                    obscureText: true,
                    enabled: correctionEnabled,
                    style: FiraCodeStyle.get(
                      fontSize: 14,
                      color: colors.textPrimary,
                    ),
                    decoration: glassInputDecoration(
                      context: context,
                      hintText: 'API Key (e.g. Groq gsk_...)',
                      prefixIcon: Icon(
                        Icons.auto_fix_high,
                        size: 16,
                        color: colors.goldPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    correctionEnabled
                        ? 'Corrects batches of ~6 lines in a few hundred ms for '
                              'fractions of a cent.'
                        : 'Correction is OFF — only the offline misrecognition '
                              'dictionary runs. Flip the switch to configure.',
                    style: OutfitStyle.get(
                      fontSize: 12.5,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
