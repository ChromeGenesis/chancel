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
  final bool isRehearsing;
  final VoidCallback onToggleRehearsal;

  const OperatorHeader({
    super.key,
    required this.isListening,
    required this.audioLevel,
    required this.onToggleListening,
    required this.onLaunchProjector,
    required this.onOpenSettings,
    this.isRehearsing = false,
    this.onToggleRehearsal = _noop,
  });

  static void _noop() {}

  @override
  Widget build(BuildContext context) {
    final displaySync = DisplaySyncService.instance;
    final state = displaySync.state;
    final colors = context.colors;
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
          // Left: Brand + AI Mic Control
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [colors.goldPrimary, colors.textGold],
                  ),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: colors.goldGlow,
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Center(
                  child: Text(
                    'Ρ',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: colors.scaffoldBackground,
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
                          color: colors.foreground,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: colors.primary.withAlpha(35),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: colors.primary.withAlpha(80),
                          ),
                        ),
                        child: Text(
                          'STUDIO',
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w800,
                            fontSize: 9,
                            color: colors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Presentation',
                    style: GoogleFonts.outfit(
                      fontSize: 10,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 18),

              // AI Speech Mic Button + Live Meter (pulsing pill + equalizer)
              _MicControl(
                isListening: isListening,
                audioLevel: audioLevel,
                onPressed: onToggleListening,
              ),
            ],
          ),

          // Right: Black / Logo / Projector / Settings
          Row(
            children: [
              // Blackout Toggle
              GlassButton(
                icon: const Icon(Icons.videocam_off, size: 14),
                label: state.isBlack ? 'BLACK ON' : 'BLACK (F2)',
                isDanger: state.isBlack,
                color: colors.border.withAlpha(context.isDark ? 20 : 10),
                onPressed: () => displaySync.toggleBlack(),
              ),
              const SizedBox(width: 8),

              // Church Logo Toggle
              GlassButton(
                icon: const Icon(Icons.church, size: 14),
                label: isLogoActive ? 'LOGO ON' : 'LOGO (F4)',
                isDanger: isLogoActive,
                color: colors.border.withAlpha(context.isDark ? 20 : 10),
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

              // Rehearsal Mode Toggle — preview everything locally, never
              // touching the projector.
              GlassButton(
                icon: Icon(
                  isRehearsing ? Icons.preview : Icons.theater_comedy,
                  size: 14,
                ),
                label: isRehearsing ? 'REHEARSING (F6)' : 'REHEARSE (F6)',
                isDanger: isRehearsing,
                color: colors.primary.withAlpha(
                  isRehearsing ? 60 : 15,
                ),
                onPressed: onToggleRehearsal,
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

/// Pulsing AI-mic pill with an animated 5-bar equalizer. The pulse ring only
/// runs while listening; the equalizer bars respond to the live audio level.
class _MicControl extends StatefulWidget {
  final bool isListening;
  final double audioLevel;
  final VoidCallback onPressed;

  const _MicControl({
    required this.isListening,
    required this.audioLevel,
    required this.onPressed,
  });

  @override
  State<_MicControl> createState() => _MicControlState();
}

class _MicControlState extends State<_MicControl>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  static const List<double> _barScales = [0.55, 0.9, 1.0, 0.7, 0.45];

  @override
  void didUpdateWidget(_MicControl old) {
    super.didUpdateWidget(old);
    if (widget.isListening && !old.isListening) {
      _pulse.repeat();
    } else if (!widget.isListening && old.isListening) {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final listening = widget.isListening;
    final level = widget.audioLevel.clamp(0.0, 1.0);

    return Row(
      children: [
        // Circular mic button with pulsing ring while listening
        SizedBox(
          width: 48,
          height: 48,
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (ctx, _) {
              final t = _pulse.value; // 0..1
              return Stack(
                alignment: Alignment.center,
                children: [
                  if (listening)
                    Container(
                      width: 40 + 8 * t,
                      height: 40 + 8 * t,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: colors.roseDanger.withAlpha(
                            ((1 - t) * 150).toInt(),
                          ),
                          width: 1.5,
                        ),
                      ),
                    ),
                  Tooltip(
                    message: listening
                        ? 'Stop AI Mic (Ctrl+M)'
                        : 'Start AI Mic (Ctrl+M)',
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: widget.onPressed,
                        customBorder: const CircleBorder(),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: listening
                                ? LinearGradient(
                                    colors: [
                                      colors.roseDanger,
                                      colors.roseDanger.withAlpha(180),
                                    ],
                                  )
                                : LinearGradient(
                                    colors: [
                                      colors.primary.withAlpha(160),
                                      colors.primary.withAlpha(70),
                                    ],
                                  ),
                            border: Border.all(
                              color: listening
                                  ? colors.roseDanger
                                  : colors.primary.withAlpha(120),
                            ),
                            boxShadow: listening
                                ? [
                                    BoxShadow(
                                      color: colors.roseDanger.withAlpha(90),
                                      blurRadius: 14,
                                    ),
                                  ]
                                : null,
                          ),
                          child: Icon(
                            listening ? Icons.graphic_eq : Icons.mic,
                            size: 18,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        // Animated 5-bar equalizer
        if (listening) ...[
          const SizedBox(width: 8),
          SizedBox(
            width: 46,
            height: 22,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final scale in _barScales)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 110),
                    width: 4,
                    height: (2 + 18 * level * scale).clamp(2.0, 20.0),
                    decoration: BoxDecoration(
                      color: colors.roseDanger.withAlpha(200),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
