import 'package:flutter/material.dart';

import '../../services/settings_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'settings_arrow_nav_scope.dart';
import 'settings_appearance_section.dart';
import 'settings_correction_section.dart';
import 'settings_general_section.dart';
import 'settings_speech_section.dart';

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
  late double _hypothesisThreshold;
  late String _defaultTranslation;
  late String _searchTranslation;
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
    _searchTranslation = settings.searchTranslation;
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
    _hypothesisThreshold = settings.hypothesisThreshold;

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
    if (settings.searchTranslation != _searchTranslation) {
      changes.add('Search Index ($_searchTranslation)');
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
      searchTranslation: _searchTranslation,
      correctionBaseUrl: correctionBaseUrl,
      correctionModel: correctionModel,
      correctionEnabled: _correctionEnabled,
      hypothesisThreshold: _hypothesisThreshold,
    );

    await themeService.setThemeMode(_selectedThemeMode);
    await themeService.setAccent(_selectedAccent);

    widget.onSaved?.call(changes);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return SettingsArrowNavScope(
      onChanged: () => setState(() {}),
      child: GlassModalShell(
        width: 640,
        maxHeight: 640,
        icon: Icon(Icons.tune, color: colors.goldPrimary, size: 20),
        title: 'Sanctuary Settings & AI Config',
        subtitle:
            'Speech Recognition, Transcript Correction, Translation & Theme',
        actions: [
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
        body: Row(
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
                        onThemeModeChanged: (mode) {
                          setState(() => _selectedThemeMode = mode);
                          AppThemeService.instance.setThemeMode(mode);
                        },
                        selectedAccent: _selectedAccent,
                        onAccentChanged: (preset) {
                          setState(() => _selectedAccent = preset);
                          AppThemeService.instance.setAccent(preset);
                        },
                      ),
                      const SizedBox(height: 14),
                      SettingsSpeechSection(
                        keyController: _keyController,
                        hypothesisThreshold: _hypothesisThreshold,
                        onThresholdChanged: (v) =>
                            setState(() => _hypothesisThreshold = v),
                      ),
                      const SizedBox(height: 14),
                      SettingsGeneralSection(
                        defaultTranslation: _defaultTranslation,
                        searchTranslation: _searchTranslation,
                        translations: _translations,
                        onTranslationChanged: (v) {
                          if (v != null) {
                            setState(() => _defaultTranslation = v);
                          }
                        },
                        onSearchTranslationChanged: (v) {
                          if (v != null) {
                            setState(() => _searchTranslation = v);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 20),
            Container(width: 1, height: 320, color: colors.divider),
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
      ),
    );
  }
}
