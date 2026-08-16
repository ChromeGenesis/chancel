import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/bible_engine.dart';
import '../services/theme_service.dart';
import 'glass_widgets.dart';

class SettingsModal extends StatefulWidget {
  final String apiKey;
  final bool autoPush;
  final String defaultTranslation;
  final Function(String newKey, bool newAutoPush, String newTranslation) onSave;

  const SettingsModal({
    super.key,
    required this.apiKey,
    required this.autoPush,
    required this.defaultTranslation,
    required this.onSave,
  });

  static Future<void> show(
    BuildContext context, {
    required String apiKey,
    required bool autoPush,
    required String defaultTranslation,
    required Function(String newKey, bool newAutoPush, String newTranslation)
    onSave,
  }) {
    return showDialog(
      context: context,
      barrierColor: Colors.black.withAlpha(180),
      builder: (ctx) => SettingsModal(
        apiKey: apiKey,
        autoPush: autoPush,
        defaultTranslation: defaultTranslation,
        onSave: onSave,
      ),
    );
  }

  @override
  State<SettingsModal> createState() => _SettingsModalState();
}

class _SettingsModalState extends State<SettingsModal> {
  late final TextEditingController _keyController;
  late bool _autoPush;
  late String _defaultTranslation;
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
  }

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  void _handleSave() async {
    final key = _keyController.text.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('rhema_deepgram_key', key);
    await prefs.setBool('rhema_auto_push', _autoPush);
    await prefs.setString('rhema_default_translation', _defaultTranslation);

    await AppThemeService.instance.setThemeMode(_selectedThemeMode);

    widget.onSave(key, _autoPush, _defaultTranslation);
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
            width: 540,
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
                              'Speech Recognition, Default Translation & Theme',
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
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
    );
  }
}
