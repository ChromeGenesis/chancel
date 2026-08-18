import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/settings_service.dart';
import '../services/theme_service.dart';
import 'glass_widgets.dart';
import 'settings_correction_section.dart';
import 'settings/settings_appearance_section.dart';
import 'settings/settings_general_section.dart';
import 'settings/settings_speech_section.dart';

class SettingsModal extends StatefulWidget {
  final ValueChanged<List<String>>? onSaved;

  const SettingsModal({super.key, this.onSaved});

  static Future<void> show(
    BuildContext context, {
    ValueChanged<List<String>>? onSaved,
  }) {
    return showDialog(
      context: context,
      barrierColor: Colors.black.withAlpha(180),
      builder: (ctx) => SettingsModal(onSaved: onSaved),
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
    final settings = SettingsService.instance;
    _keyController = TextEditingController(text: settings.deepgramApiKey);
    _defaultTranslation = settings.defaultTranslation;
    _selectedThemeMode = AppThemeService.instance.themeMode;
    _selectedAccent = AppThemeService.instance.accent;
    _correctionKeyController = TextEditingController(
      text: settings.correctionApiKey,
    );
    _correctionBaseUrlController = TextEditingController(
      text: settings.correctionBaseUrl,
    );
    _correctionModelController = TextEditingController(
      text: settings.correctionModel,
    );
    _correctionEnabled = settings.correctionEnabled;

    final match = kCorrectionProviderPresets.entries.where(
      (e) =>
          e.value.baseUrl == settings.correctionBaseUrl &&
          e.value.model == settings.correctionModel,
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
    final settings = SettingsService.instance;
    final themeService = AppThemeService.instance;

    final key = _keyController.text.trim();
    final correctionKey = _correctionKeyController.text.trim();
    final correctionBaseUrl = _correctionBaseUrlController.text.trim();
    final correctionModel = _correctionModelController.text.trim();

    final List<String> changes = [];

    if (settings.deepgramApiKey != key) {
      changes.add('Deepgram Key');
    }
    if (settings.defaultTranslation != _defaultTranslation) {
      changes.add('Default Translation ($_defaultTranslation)');
    }
    if (themeService.themeMode != _selectedThemeMode) {
      final modeName = switch (_selectedThemeMode) {
        ThemeMode.system => 'System Theme',
        ThemeMode.dark => 'Dark Theme',
        ThemeMode.light => 'Light Theme',
      };
      changes.add(modeName);
    }
    if (themeService.accent != _selectedAccent) {
      changes.add('${_selectedAccent.label} Accent');
    }
    if (settings.correctionEnabled != _correctionEnabled) {
      changes.add(
        _correctionEnabled ? 'AI Correction Enabled' : 'AI Correction Disabled',
      );
    }
    if (settings.correctionApiKey != correctionKey ||
        settings.correctionBaseUrl != correctionBaseUrl ||
        settings.correctionModel != correctionModel) {
      changes.add('AI Model & Key');
    }

    await settings.saveAll(
      deepgramKey: key,
      correctionKey: correctionKey,
      autoPush: settings.autoPush,
      translation: _defaultTranslation,
      correctionBaseUrl: correctionBaseUrl,
      correctionModel: correctionModel,
      correctionEnabled: _correctionEnabled,
    );

    await themeService.setThemeMode(_selectedThemeMode);
    await themeService.setAccent(_selectedAccent);

    widget.onSaved?.call(changes);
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
