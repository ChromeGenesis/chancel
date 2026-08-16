import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/models.dart';
import '../../services/display_sync.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';

class OperatorHeader extends StatelessWidget {
  final bool isListening;
  final double audioLevel;
  final VoidCallback onToggleListening;
  final VoidCallback onLaunchProjector;
  final VoidCallback onOpenSettings;

  const OperatorHeader({
    super.key,
    required this.isListening,
    required this.audioLevel,
    required this.onToggleListening,
    required this.onLaunchProjector,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final displaySync = DisplaySyncService.instance;
    final state = displaySync.state;
    final isDark = context.isDark;
    final isLogoActive =
        state.isLive &&
        state.contentType == ContentType.logo &&
        !state.isBlack &&
        !state.isClear;

    return GlassMorphicCard(
      borderRadius: 0,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      style: const GlassCardStyle(
        backgroundAlpha: 70,
        borderAlpha: 40,
        blurSigma: 0,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Brand + AI Mic Button + Audio Waveform + Theme Switcher
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFD97706), Color(0xFFF59E0B)],
                  ),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFF59E0B).withAlpha(80),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Center(
                  child: Text(
                    'Ρ',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0F172A),
                      fontSize: 18,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        'Rhema Live',
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B).withAlpha(35),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: const Color(0xFFF59E0B).withAlpha(80),
                          ),
                        ),
                        child: Text(
                          'STUDIO',
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w800,
                            fontSize: 9,
                            color: const Color(0xFFF59E0B),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Confidence Broadcast Operator',
                    style: GoogleFonts.outfit(
                      fontSize: 10,
                      color: isDark ? Colors.white54 : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 18),

              // AI Speech Mic Button + Live Meter
              Row(
                children: [
                  GlassButton(
                    icon: Icon(isListening ? Icons.radio : Icons.mic, size: 15),
                    label: isListening ? 'AI Mic (Listening...)' : 'AI Mic',
                    isDanger: isListening,
                    isPrimary: !isListening,
                    onPressed: onToggleListening,
                  ),
                  if (isListening) ...[
                    const SizedBox(width: 8),
                    Container(
                      height: 20,
                      width: 32,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444).withAlpha(30),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: const Color(0xFFEF4444).withAlpha(80),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            width: 3,
                            height: (audioLevel * 14).clamp(4.0, 16.0),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEF4444),
                              borderRadius: BorderRadius.circular(1.5),
                            ),
                          ),
                          Container(
                            width: 3,
                            height: (audioLevel * 18).clamp(6.0, 16.0),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF59E0B),
                              borderRadius: BorderRadius.circular(1.5),
                            ),
                          ),
                          Container(
                            width: 3,
                            height: (audioLevel * 12).clamp(3.0, 16.0),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981),
                              borderRadius: BorderRadius.circular(1.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(width: 12),

              // Theme Switcher (Dark / Light / Auto)
              AnimatedBuilder(
                animation: AppThemeService.instance,
                builder: (ctx, _) {
                  return GlassSegmentedControl<ThemeMode>(
                    selectedValue: AppThemeService.instance.themeMode,
                    children: const {
                      ThemeMode.dark: Row(
                        children: [
                          Icon(Icons.dark_mode, size: 13),
                          SizedBox(width: 4),
                          Text('Dark'),
                        ],
                      ),
                      ThemeMode.light: Row(
                        children: [
                          Icon(Icons.light_mode, size: 13),
                          SizedBox(width: 4),
                          Text('Light'),
                        ],
                      ),
                      ThemeMode.system: Row(
                        children: [
                          Icon(Icons.brightness_auto, size: 13),
                          SizedBox(width: 4),
                          Text('Auto'),
                        ],
                      ),
                    },
                    onValueChanged: (mode) {
                      AppThemeService.instance.setThemeMode(mode);
                    },
                  );
                },
              ),
            ],
          ),

          // Right: Blackout / Clear / Logo / Projector / Settings
          Row(
            children: [
              // Blackout Toggle
              GlassButton(
                icon: const Icon(Icons.videocam_off, size: 14),
                label: state.isBlack ? 'BLACK ON' : 'BLACK (F2)',
                isDanger: state.isBlack,
                color: isDark
                    ? Colors.white.withAlpha(20)
                    : Colors.black.withAlpha(10),
                onPressed: () => displaySync.toggleBlack(),
              ),
              const SizedBox(width: 8),

              // Clear Text Toggle
              GlassButton(
                icon: const Icon(Icons.layers_clear, size: 14),
                label: state.isClear ? 'CLEAR ON' : 'CLEAR (F3)',
                isDanger: state.isClear,
                color: isDark
                    ? Colors.white.withAlpha(20)
                    : Colors.black.withAlpha(10),
                onPressed: () => displaySync.toggleClear(),
              ),
              const SizedBox(width: 8),

              // Church Logo Toggle
              GlassButton(
                icon: const Icon(Icons.church, size: 14),
                label: isLogoActive ? 'LOGO ON' : 'LOGO (F4)',
                isDanger: isLogoActive,
                color: isDark
                    ? Colors.white.withAlpha(20)
                    : Colors.black.withAlpha(10),
                onPressed: () => displaySync.toggleLogo(),
              ),
              const SizedBox(width: 8),

              // Projector Window Launch
              GlassButton(
                icon: const Icon(Icons.connected_tv, size: 14),
                label: 'PROJECT (F5)',
                isSuccess: true,
                onPressed: onLaunchProjector,
              ),
              const SizedBox(width: 8),

              // Settings Dialog
              GlassIconButton(
                icon: Icons.settings,
                tooltip: 'Sanctuary Settings & AI Config',
                onPressed: onOpenSettings,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
