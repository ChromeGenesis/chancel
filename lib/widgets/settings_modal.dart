import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/bible_engine.dart';
import '../services/theme_service.dart';
import '../services/transcript_corrector.dart';
import 'glass_widgets.dart';

/// Everything saved from the settings modal.
typedef SettingsResult = ({
  String deepgramKey,
  bool autoPush,
  String translation,
  String correctionKey,
  String correctionBaseUrl,
  String correctionModel,
  bool correctionEnabled,
});

class SettingsModal extends StatefulWidget {
  final String apiKey;
  final bool autoPush;
  final String defaultTranslation;
  final String correctionKey;
  final String correctionBaseUrl;
  final String correctionModel;
  final bool correctionEnabled;
  final ValueChanged<SettingsResult> onSave;

  const SettingsModal({
    super.key,
    required this.apiKey,
    required this.autoPush,
    required this.defaultTranslation,
    required this.correctionKey,
    required this.correctionBaseUrl,
    required this.correctionModel,
    required this.correctionEnabled,
    required this.onSave,
  });

  static Future<void> show(
    BuildContext context, {
    required String apiKey,
    required bool autoPush,
    required String defaultTranslation,
    required String correctionKey,
    required String correctionBaseUrl,
    required String correctionModel,
    required bool correctionEnabled,
    required ValueChanged<SettingsResult> onSave,
  }) {
    return showDialog(
      context: context,
      barrierColor: Colors.black.withAlpha(180),
      builder: (ctx) => SettingsModal(
        apiKey: apiKey,
        autoPush: autoPush,
        defaultTranslation: defaultTranslation,
        correctionKey: correctionKey,
        correctionBaseUrl: correctionBaseUrl,
        correctionModel: correctionModel,
        correctionEnabled: correctionEnabled,
        onSave: onSave,
      ),
    );
  }

  @override
  State<SettingsModal> createState() => _SettingsModalState();
}

class _SettingsModalState extends State<SettingsModal> {
  late final TextEditingController _keyController;
  late final TextEditingController _correctionKeyController;
  late final TextEditingController _correctionBaseUrlController;
  late final TextEditingController _correctionModelController;
  late bool _autoPush;
  late bool _correctionEnabled;
  late String _defaultTranslation;
  late String _correctionProvider;
  late ThemeMode _selectedThemeMode;

  static const Map<String, ({String baseUrl, String model})>
      _providerPresets = {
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

  final List<String> _translations = [
    'NLT',
    'NIV',
    'KJV',
    'NKJV',
    'AMP',
    'MSG',
    'BSB',
    'ASV',
    'ESV',
    'WEB',
  ];

  @override
  void initState() {
    super.initState();
    _keyController = TextEditingController(text: widget.apiKey);
    _autoPush = widget.autoPush;
    _defaultTranslation = widget.defaultTranslation;
    _selectedThemeMode = AppThemeService.instance.themeMode;
    _correctionKeyController =
        TextEditingController(text: widget.correctionKey);
    _correctionBaseUrlController =
        TextEditingController(text: widget.correctionBaseUrl);
    _correctionModelController =
        TextEditingController(text: widget.correctionModel);
    _correctionEnabled = widget.correctionEnabled;
    _correctionProvider = _detectProvider(
      widget.correctionBaseUrl,
      widget.correctionModel,
    );
  }

  /// Matches the saved base URL + model to a known provider preset, falling
  /// back to 'Custom' for anything else.
  String _detectProvider(String baseUrl, String model) {
    final normalized =
        baseUrl.trim().replaceAll(RegExp(r'/+$'), '').toLowerCase();
    for (final entry in _providerPresets.entries) {
      if (entry.key == 'Custom') continue;
      if (normalized == entry.value.baseUrl.toLowerCase() &&
          model.trim() == entry.value.model) {
        return entry.key;
      }
    }
    return 'Custom';
  }

  void _onProviderChanged(String? provider) {
    if (provider == null) return;
    if (provider == 'Custom') {
      setState(() => _correctionProvider = 'Custom');
      return;
    }
    final preset = _providerPresets[provider]!;
    setState(() {
      _correctionProvider = provider;
      _correctionBaseUrlController.text = preset.baseUrl;
      _correctionModelController.text = preset.model;
    });
  }

  @override
  void dispose() {
    _keyController.dispose();
    _correctionKeyController.dispose();
    _correctionBaseUrlController.dispose();
    _correctionModelController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    final key = _keyController.text.trim();
    final correctionKey = _correctionKeyController.text.trim();
    final correctionBaseUrl = _correctionBaseUrlController.text.trim();
    final correctionModel = _correctionModelController.text.trim();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('rhema_deepgram_key', key);
    await prefs.setBool('rhema_auto_push', _autoPush);
    await prefs.setString('rhema_default_translation', _defaultTranslation);
    await prefs.setString('rhema_correction_key', correctionKey);
    await prefs.setString('rhema_correction_base_url', correctionBaseUrl);
    await prefs.setString('rhema_correction_model', correctionModel);
    await prefs.setBool('rhema_correction_enabled', _correctionEnabled);

    // Push config into the correction service immediately.
    TranscriptCorrector.apiKey = correctionKey;
    TranscriptCorrector.baseUrl =
        correctionBaseUrl.isEmpty ? TranscriptCorrector.defaultBaseUrl : correctionBaseUrl;
    TranscriptCorrector.model =
        correctionModel.isEmpty ? TranscriptCorrector.defaultModel : correctionModel;
    TranscriptCorrector.enabled = _correctionEnabled;

    await AppThemeService.instance.setThemeMode(_selectedThemeMode);

    widget.onSave((
      deepgramKey: key,
      autoPush: _autoPush,
      translation: _defaultTranslation,
      correctionKey: correctionKey,
      correctionBaseUrl: correctionBaseUrl,
      correctionModel: correctionModel,
      correctionEnabled: _correctionEnabled,
    ));
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Center(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Container(
            width: 560,
            constraints: const BoxConstraints(maxHeight: 640),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: colors.surface.withAlpha(245),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: colors.borderGlass, width: 1.0),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(100),
                  blurRadius: 32,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF59E0B).withAlpha(40),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xFFF59E0B).withAlpha(90),
                              ),
                            ),
                            child: const Icon(
                              Icons.tune,
                              color: Color(0xFFF59E0B),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Sanctuary Settings & AI Config',
                                style: GoogleFonts.outfit(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
                                ),
                              ),
                              Text(
                                'Speech Recognition, Transcript Correction, Translation & Theme',
                                style: GoogleFonts.outfit(
                                  fontSize: 11,
                                  color: isDark
                                      ? Colors.white60
                                      : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      GlassIconButton(
                        icon: Icons.close,
                        size: 30,
                        iconSize: 16,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Theme Switcher (Dark / Light / System)
                  Text(
                    'Application Theme Mode',
                    style: GoogleFonts.outfit(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : const Color(0xFF475569),
                    ),
                  ),
                  const SizedBox(height: 6),
                  GlassSegmentedControl<ThemeMode>(
                    selectedValue: _selectedThemeMode,
                    children: const {
                      ThemeMode.dark: Row(
                        children: [
                          Icon(Icons.dark_mode, size: 14),
                          SizedBox(width: 6),
                          Text('Dark'),
                        ],
                      ),
                      ThemeMode.light: Row(
                        children: [
                          Icon(Icons.light_mode, size: 14),
                          SizedBox(width: 6),
                          Text('Light'),
                        ],
                      ),
                      ThemeMode.system: Row(
                        children: [
                          Icon(Icons.brightness_auto, size: 14),
                          SizedBox(width: 6),
                          Text('System'),
                        ],
                      ),
                    },
                    onValueChanged: (mode) {
                      setState(() => _selectedThemeMode = mode);
                    },
                  ),
                  const SizedBox(height: 16),

                  // Deepgram Live Key
                  Text(
                    'Deepgram Live Speech API Key',
                    style: GoogleFonts.outfit(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : const Color(0xFF475569),
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: _keyController,
                    obscureText: true,
                    style: GoogleFonts.firaCode(
                      fontSize: 12,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                    decoration: glassInputDecoration(
                      context: context,
                      hintText: 'Paste Deepgram API Key (nova-2 model)',
                      prefixIcon: const Icon(
                        Icons.key,
                        size: 16,
                        color: Color(0xFFF59E0B),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Processes preacher audio in real-time in ~200ms with near-zero latency.',
                    style: GoogleFonts.outfit(
                      fontSize: 10,
                      color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Auto-Push & Default Translation
                  Row(
                    children: [
                      // Translation
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Default Bible Translation',
                              style: GoogleFonts.outfit(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? Colors.white70
                                    : const Color(0xFF475569),
                              ),
                            ),
                            const SizedBox(height: 4),
                            GlassSelect<String>(
                              value: _defaultTranslation,
                              items: _translations
                                  .map(
                                    (t) => GlassSelectItem(
                                      value: t,
                                      label:
                                          '$t (${BibleEngine.offlineTranslations.contains(t) ? 'Offline' : 'Online'})',
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _defaultTranslation = v);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),

                      // Auto-push switch
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Auto-Push Live Citations',
                              style: GoogleFonts.outfit(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? Colors.white70
                                    : const Color(0xFF475569),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF020617).withAlpha(180)
                                    : Colors.white.withAlpha(220),
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(
                                  color: isDark
                                      ? Colors.white.withAlpha(30)
                                      : Colors.black.withAlpha(25),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    _autoPush ? 'Auto-Push ON' : 'Manual Review',
                                    style: GoogleFonts.outfit(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: _autoPush
                                          ? const Color(0xFFF59E0B)
                                          : (isDark
                                                ? Colors.white70
                                                : const Color(0xFF475569)),
                                    ),
                                  ),
                                  Switch(
                                    value: _autoPush,
                                    activeThumbColor: const Color(0xFFF59E0B),
                                    onChanged: (v) =>
                                        setState(() => _autoPush = v),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // ── Transcript Correction (optional LLM pass) ──────────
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
                                    color: _correctionEnabled
                                        ? const Color(0xFF10B981)
                                            .withAlpha(35)
                                        : (isDark
                                              ? Colors.white.withAlpha(16)
                                              : Colors.black.withAlpha(12)),
                                    borderRadius: BorderRadius.circular(5),
                                    border: Border.all(
                                      color: _correctionEnabled
                                          ? const Color(0xFF10B981)
                                              .withAlpha(110)
                                          : (isDark
                                                ? Colors.white.withAlpha(28)
                                                : Colors.black.withAlpha(20)),
                                    ),
                                  ),
                                  child: Text(
                                    _correctionEnabled ? 'ON' : 'OFF',
                                    style: GoogleFonts.outfit(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.8,
                                      color: _correctionEnabled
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
                        value: _correctionEnabled,
                        activeThumbColor: const Color(0xFFF59E0B),
                        onChanged: (v) =>
                            setState(() => _correctionEnabled = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: _correctionEnabled ? 1.0 : 0.35,
                    child: IgnorePointer(
                      ignoring: !_correctionEnabled,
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
                              controller: _correctionKeyController,
                              obscureText: true,
                              enabled: _correctionEnabled,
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
                                    value: _correctionProvider,
                                    items: _providerPresets.keys
                                        .map(
                                          (k) => GlassSelectItem(
                                            value: k,
                                            label: k,
                                          ),
                                        )
                                        .toList(),
                                    onChanged: _onProviderChanged,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 2,
                                  child: Text(
                                    _correctionProvider == 'Gemini'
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
                                    controller: _correctionModelController,
                                    enabled: _correctionEnabled,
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
                                    controller: _correctionBaseUrlController,
                                    enabled: _correctionEnabled,
                                    style: GoogleFonts.firaCode(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF0F172A),
                                    ),
                                    decoration: glassInputDecoration(
                                      context: context,
                                      hintText:
                                          'Base URL (api.groq.com/openai/v1)',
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
                              _correctionEnabled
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

                  const SizedBox(height: 22),
                  // Footer
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      GlassButton(
                        label: 'Cancel',
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 8),
                      GlassButton(
                        label: 'Save Settings',
                        isPrimary: true,
                        icon: const Icon(Icons.check, size: 14),
                        onPressed: _handleSave,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
