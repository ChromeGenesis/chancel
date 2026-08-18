import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/secure_settings.dart';
import '../services/theme_service.dart';
import '../services/transcript_corrector.dart';
import 'glass_widgets.dart';
import 'settings_correction_section.dart';
import 'settings/settings_appearance_section.dart';
import 'settings/settings_general_section.dart';
import 'settings/settings_logo_section.dart';
import 'settings/settings_speech_section.dart';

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
  late AccentPreset _selectedAccent;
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
    _selectedAccent = AppThemeService.instance.accent;
    _correctionKeyController = TextEditingController(
      text: widget.correctionKey,
    );
    _correctionBaseUrlController = TextEditingController(
      text: widget.correctionBaseUrl,
    );
    _correctionModelController = TextEditingController(
      text: widget.correctionModel,
    );
    _correctionEnabled = widget.correctionEnabled;

    final match = kCorrectionProviderPresets.entries.where(
      (e) =>
          e.value.baseUrl == widget.correctionBaseUrl &&
          e.value.model == widget.correctionModel,
    );
    _correctionProvider = match.isNotEmpty ? match.first.key : 'Custom';
  }

  void _onProviderChanged(String? provider) {
    if (provider == null || provider == 'Custom') {
      setState(() => _correctionProvider = 'Custom');
      return;
    }
    final preset = kCorrectionProviderPresets[provider]!;
    setState(() {
      _correctionProvider = provider;
      _correctionBaseUrlController.text = preset.baseUrl;
      _correctionModelController.text = preset.model;
      _correctionKeyController.clear();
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

    await SecureSettings.save(
      deepgramApiKey: key,
      correctionApiKey: correctionKey,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('rhema_auto_push', _autoPush);
    await prefs.setString('rhema_default_translation', _defaultTranslation);
    await prefs.setString('rhema_correction_base_url', correctionBaseUrl);
    await prefs.setString('rhema_correction_model', correctionModel);
    await prefs.setBool('rhema_correction_enabled', _correctionEnabled);

    TranscriptCorrector.apiKey = correctionKey;
    TranscriptCorrector.baseUrl = correctionBaseUrl.isEmpty
        ? TranscriptCorrector.defaultBaseUrl
        : correctionBaseUrl;
    TranscriptCorrector.model = correctionModel.isEmpty
        ? TranscriptCorrector.defaultModel
        : correctionModel;
    TranscriptCorrector.enabled = _correctionEnabled;

    await AppThemeService.instance.setThemeMode(_selectedThemeMode);
    await AppThemeService.instance.setAccent(_selectedAccent);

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
            width: 640,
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
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(
                context,
              ).copyWith(scrollbars: false),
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
                                color: colors.goldPrimary.withAlpha(40),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: colors.goldPrimary.withAlpha(90),
                                ),
                              ),
                              child: Icon(
                                Icons.tune,
                                color: colors.goldPrimary,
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
                    const SizedBox(height: 16),

                    // Two-column body: left = general config, right = LLM correction
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Left Column
                        Expanded(
                          child: ScrollConfiguration(
                            behavior: ScrollConfiguration.of(
                              context,
                            ).copyWith(scrollbars: false),
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SettingsAppearanceSection(
                                    selectedThemeMode: _selectedThemeMode,
                                    onThemeModeChanged: (mode) => setState(
                                      () => _selectedThemeMode = mode,
                                    ),
                                    selectedAccent: _selectedAccent,
                                    onAccentChanged: (preset) => setState(
                                      () => _selectedAccent = preset,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  SettingsSpeechSection(
                                    keyController: _keyController,
                                  ),
                                  const SizedBox(height: 14),
                                  SettingsGeneralSection(
                                    defaultTranslation: _defaultTranslation,
                                    translations: _translations,
                                    onTranslationChanged: (v) {
                                      if (v != null) {
                                        setState(() => _defaultTranslation = v);
                                      }
                                    },
                                    autoPush: _autoPush,
                                    onAutoPushChanged: (v) =>
                                        setState(() => _autoPush = v),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 20),
                        Container(
                          width: 1,
                          height: 320,
                          color: isDark
                              ? Colors.white.withAlpha(14)
                              : Colors.black.withAlpha(12),
                        ),
                        const SizedBox(width: 20),

                        // Right Column
                        Expanded(
                          child: ScrollConfiguration(
                            behavior: ScrollConfiguration.of(
                              context,
                            ).copyWith(scrollbars: false),
                            child: SingleChildScrollView(
                              child: CorrectionSettingsSection(
                                correctionEnabled: _correctionEnabled,
                                onCorrectionEnabledChanged: (v) =>
                                    setState(() => _correctionEnabled = v),
                                keyController: _correctionKeyController,
                                provider: _correctionProvider,
                                onProviderChanged: _onProviderChanged,
                                modelController: _correctionModelController,
                                baseUrlController: _correctionBaseUrlController,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 18),

                    // Church Logo & Branding Section
                    const SettingsLogoSection(),

                    const SizedBox(height: 18),

                    // Footer Buttons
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
      ),
    );
  }
}
