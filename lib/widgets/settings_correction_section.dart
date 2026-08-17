import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/theme_service.dart';
import 'glass_widgets.dart';

/// Known OpenAI-compatible provider presets for the transcript-correction
/// LLM pass.
const Map<String, ({String baseUrl, String model})>
    kCorrectionProviderPresets = {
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
  final normalized =
      baseUrl.trim().replaceAll(RegExp(r'/+$'), '').toLowerCase();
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

  const CorrectionSettingsSection({
    super.key,
    required this.correctionEnabled,
    required this.onCorrectionEnabledChanged,
    required this.keyController,
    required this.provider,
    required this.onProviderChanged,
    required this.modelController,
    required this.baseUrlController,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Transcript Correction (optional)',
                        style: GoogleFonts.outfit(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? Colors.white70
                              : const Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: correctionEnabled
                              ? const Color(0xFF10B981).withAlpha(35)
                              : (isDark
                                    ? Colors.white.withAlpha(16)
                                    : Colors.black.withAlpha(12)),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: correctionEnabled
                                ? const Color(0xFF10B981).withAlpha(110)
                                : (isDark
                                      ? Colors.white.withAlpha(28)
                                      : Colors.black.withAlpha(20)),
                          ),
                        ),
                        child: Text(
                          correctionEnabled ? 'ON' : 'OFF',
                          style: GoogleFonts.outfit(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: correctionEnabled
                                ? const Color(0xFF10B981)
                                : colors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Fixes misheard words & grammar before scripture search. '
                    'OpenAI-compatible — works with Groq, Gemini, DeepSeek, OpenRouter.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.outfit(
                      fontSize: 10,
                      color: isDark
                          ? Colors.white38
                          : const Color(0xFF94A3B8),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Switch(
              value: correctionEnabled,
              activeThumbColor: const Color(0xFFF59E0B),
              onChanged: onCorrectionEnabledChanged,
            ),
          ],
        ),
        const SizedBox(height: 8),
        AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: correctionEnabled ? 1.0 : 0.35,
          child: IgnorePointer(
            ignoring: !correctionEnabled,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withAlpha(16)
                      : Colors.black.withAlpha(12),
                ),
                color: isDark
                    ? Colors.white.withAlpha(6)
                    : Colors.black.withAlpha(4),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: keyController,
                    obscureText: true,
                    enabled: correctionEnabled,
                    style: GoogleFonts.firaCode(
                      fontSize: 12,
                      color: isDark
                          ? Colors.white
                          : const Color(0xFF0F172A),
                    ),
                    decoration: glassInputDecoration(
                      context: context,
                      hintText: 'Paste API Key (e.g. Groq gsk_...)',
                      prefixIcon: const Icon(
                        Icons.auto_fix_high,
                        size: 16,
                        color: Color(0xFFF59E0B),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: GlassSelect<String>(
                          value: provider,
                          items: kCorrectionProviderPresets.keys
                              .map(
                                (k) => GlassSelectItem(
                                  value: k,
                                  label: k,
                                ),
                              )
                              .toList(),
                          onChanged: onProviderChanged,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: Text(
                          provider == 'Gemini'
                              ? 'Key from aistudio.google.com'
                              : 'Presets fill model + base URL',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.outfit(
                            fontSize: 10,
                            color: isDark
                                ? Colors.white38
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: modelController,
                          enabled: correctionEnabled,
                          style: GoogleFonts.firaCode(
                            fontSize: 12,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                          decoration: glassInputDecoration(
                            context: context,
                            hintText: 'Model (llama-3.3-70b-versatile)',
                            prefixIcon: const Icon(
                              Icons.smart_toy_outlined,
                              size: 16,
                              color: Color(0xFFF59E0B),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 4,
                        child: TextField(
                          controller: baseUrlController,
                          enabled: correctionEnabled,
                          style: GoogleFonts.firaCode(
                            fontSize: 12,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                          decoration: glassInputDecoration(
                            context: context,
                            hintText: 'Base URL (api.groq.com/openai/v1)',
                            prefixIcon: const Icon(
                              Icons.link,
                              size: 16,
                              color: Color(0xFFF59E0B),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    correctionEnabled
                        ? 'Corrects batches of ~6 lines in a few hundred ms for '
                            'fractions of a cent.'
                        : 'Correction is OFF — only the offline misrecognition '
                            'dictionary runs. Flip the switch to configure.',
                    style: GoogleFonts.outfit(
                      fontSize: 10,
                      color: isDark
                          ? Colors.white38
                          : const Color(0xFF94A3B8),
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
