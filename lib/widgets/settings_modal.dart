import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/bible_engine.dart';
import '../services/secure_settings.dart';
import '../services/theme_service.dart';
import '../services/transcript_corrector.dart';
import 'glass_widgets.dart';
import 'settings_correction_section.dart';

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
    _correctionProvider = detectCorrectionProvider(
      widget.correctionBaseUrl,
      widget.correctionModel,
    );
  }

  void _onProviderChanged(String? provider) {
    if (provider == null || provider == _correctionProvider) return;
    if (provider == 'Custom') {
      setState(() => _correctionProvider = 'Custom');
      return;
    }
    final preset = kCorrectionProviderPresets[provider]!;
    setState(() {
      _correctionProvider = provider;
      _correctionBaseUrlController.text = preset.baseUrl;
      _correctionModelController.text = preset.model;
      // A different provider needs a different key — clear it so the field
      // visibly changes (the switch actually happened) and a stale key from
      // the previous provider is never submitted.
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

    // API keys go to the platform's secure storage; the rest of the
    // (non-secret) settings stay in SharedPreferences.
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

    // Push config into the correction service immediately.
    TranscriptCorrector.apiKey = correctionKey;
    TranscriptCorrector.baseUrl = correctionBaseUrl.isEmpty
        ? TranscriptCorrector.defaultBaseUrl
        : correctionBaseUrl;
    TranscriptCorrector.model = correctionModel.isEmpty
        ? TranscriptCorrector.defaultModel
        : correctionModel;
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
              // No desktop scrollbar — wheel scrolling still works, but the
              // thumb no longer clutters the right edge of the modal.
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
                    const SizedBox(height: 16),

                    // Two-column body: left = general config, right = LLM
                    // correction. Fits on a 1366x768 screen without scrolling.
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Left column: theme / Deepgram / translation ────
                        Expanded(
                          child: ScrollConfiguration(
                            behavior: ScrollConfiguration.of(
                              context,
                            ).copyWith(scrollbars: false),
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Theme Switcher (Dark / Light / System)
                                  Text(
                                    'Application Theme Mode',
                                    style: GoogleFonts.outfit(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? Colors.white70
                                          : const Color(0xFF475569),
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
                                  const SizedBox(height: 14),

                                  // Deepgram Live Key
                                  Text(
                                    'Deepgram Live Speech API Key',
                                    style: GoogleFonts.outfit(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? Colors.white70
                                          : const Color(0xFF475569),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  TextField(
                                    controller: _keyController,
                                    obscureText: true,
                                    style: GoogleFonts.firaCode(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF0F172A),
                                    ),
                                    decoration: glassInputDecoration(
                                      context: context,
                                      hintText:
                                          'Paste Deepgram API Key (nova-2 model)',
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
                                      color: isDark
                                          ? Colors.white38
                                          : const Color(0xFF94A3B8),
                                    ),
                                  ),
                                  const SizedBox(height: 14),

                                  // Auto-Push & Default Translation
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
                                  const SizedBox(height: 14),

                                  // Auto-push switch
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
                                          ? const Color(
                                              0xFF000000,
                                            ).withAlpha(180)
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
                                          _autoPush
                                              ? 'Auto-Push ON'
                                              : 'Manual Review',
                                          style: GoogleFonts.outfit(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: _autoPush
                                                ? const Color(0xFFF59E0B)
                                                : (isDark
                                                      ? Colors.white70
                                                      : const Color(
                                                          0xFF475569,
                                                        )),
                                          ),
                                        ),
                                        Switch(
                                          value: _autoPush,
                                          activeThumbColor: const Color(
                                            0xFFF59E0B,
                                          ),
                                          onChanged: (v) =>
                                              setState(() => _autoPush = v),
                                        ),
                                      ],
                                    ),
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

                        // ── Right column: LLM transcript correction ────────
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
      ),
    );
  }
}
