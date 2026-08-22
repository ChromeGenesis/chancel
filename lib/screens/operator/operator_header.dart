import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/display_sync.dart';
import '../../services/logo_templates.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';
import '../../widgets/logo_editor_modal.dart';

class OperatorHeader extends StatefulWidget {
  final bool isListening;
  final double audioLevel;
  final VoidCallback onToggleListening;
  final VoidCallback onLaunchProjector;
  final bool isProjectorActive;
  final VoidCallback onOpenSettings;

  const OperatorHeader({
    super.key,
    required this.isListening,
    required this.audioLevel,
    required this.onToggleListening,
    required this.onLaunchProjector,
    this.isProjectorActive = false,
    required this.onOpenSettings,
  });

  @override
  State<OperatorHeader> createState() => _OperatorHeaderState();
}

class _OperatorHeaderState extends State<OperatorHeader> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;

  @override
  void initState() {
    super.initState();
    _displaySync.addListener(_onStateChange);
  }

  @override
  void dispose() {
    _displaySync.removeListener(_onStateChange);
    super.dispose();
  }

  void _onStateChange() {
    if (mounted) setState(() {});
  }

  void _toggleLogo() => _displaySync.toggleLogo();

  void _editLogo(BuildContext context) {
    final store = LogoTemplateStore.instance;
    final churchLogo = _displaySync.state.churchLogo;
    final active =
        store.byId(churchLogo.id) ??
        (store.templates.isNotEmpty ? store.templates.first : ChurchLogoInfo());
    LogoEditorModal.show(
      context,
      initialLogo: active,
      title: 'Edit Church Logo & Branding',
      onSave: (logo) async {
        await store.updateTemplate(logo);
        _displaySync.updateChurchLogo(logo);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _displaySync.state;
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
                    'R',
                    style: OutfitStyle.get(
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
                        style: OutfitStyle.get(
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
                          style: OutfitStyle.get(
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
                    style: OutfitStyle.get(
                      fontSize: 10,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 18),

              // AI Speech Mic Button + Live Meter (pulsing pill + equalizer)
              _MicControl(
                isListening: widget.isListening,
                audioLevel: widget.audioLevel,
                onPressed: widget.onToggleListening,
              ),
            ],
          ),

          // Right: Logo / Projector / Settings
          Row(
            children: [
              // Church Logo Toggle & Quick Editor
              _HeaderLogoControl(
                isLogoActive: isLogoActive,
                onToggle: _toggleLogo,
                onEdit: () => _editLogo(context),
              ),
              const SizedBox(width: 8),

              // Projector Window Launch / Toggle
              GlassIconButton(
                icon: Icons.connected_tv,
                tooltip: widget.isProjectorActive
                    ? 'Hide Projector Window (F5)'
                    : 'Project to Screen (F5)',
                isActive: widget.isProjectorActive,
                activeColor: colors.primary,
                onPressed: widget.onLaunchProjector,
              ),
              const SizedBox(width: 8),

              // Rehearsal Mode Toggle — preview everything locally, never
              // touching the projector.
              GlassButton(
                icon: Icon(
                  _displaySync.rehearsalMode
                      ? Icons.preview
                      : Icons.theater_comedy,
                  size: 14,
                ),
                label: _displaySync.rehearsalMode
                    ? 'REHEARSING (F6)'
                    : 'REHEARSE (F6)',
                isDanger: _displaySync.rehearsalMode,
                color: colors.primary.withAlpha(
                  _displaySync.rehearsalMode ? 60 : 15,
                ),
                onPressed: _displaySync.toggleRehearsal,
              ),
              const SizedBox(width: 8),

              // Settings Dialog
              GlassIconButton(
                icon: Icons.settings,
                tooltip: 'Sanctuary Settings & AI Config',
                onPressed: widget.onOpenSettings,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Pulsing AI-mic pill with an animated 7-bar equalizer. The pulse ring only
/// runs while listening; the equalizer bars respond to the live audio level
/// and breathe gently while connected-but-silent (e.g. during handshake).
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

  static const List<double> _barScales = [0.5, 0.75, 1.0, 1.3, 1.0, 0.75, 0.5];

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
        // Animated 7-bar equalizer: rose→gold gradient bars with rounded
        // caps and a soft glow. While connected but silent the bars breathe
        // on the pulse loop so the pill never looks dead.
        if (listening) ...[
          const SizedBox(width: 8),
          SizedBox(
            width: 64,
            height: 26,
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (ctx, _) {
                final t = _pulse.value; // 0..1, looping while listening
                final isIdle = level <= 0.001;
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < _barScales.length; i++)
                      Container(
                        width: 5,
                        height: isIdle
                            ? 3.5 +
                                  6.5 *
                                      (0.5 +
                                          0.5 *
                                              math.sin(
                                                2 * math.pi * t + i * 1.15,
                                              ))
                            : (3 + 19 * level * _barScales[i]).clamp(3.0, 24.0),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              colors.goldPrimary.withAlpha(170),
                              colors.roseDanger,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(3),
                          boxShadow: [
                            BoxShadow(
                              color: colors.roseDanger.withAlpha(70),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// A split-style button for LOGO:
/// - Left side: toggles the logo on/off (F4)
/// - Right side: pencil icon button to edit logo & branding
class _HeaderLogoControl extends StatelessWidget {
  final bool isLogoActive;
  final VoidCallback onToggle;
  final VoidCallback onEdit;

  const _HeaderLogoControl({
    required this.isLogoActive,
    required this.onToggle,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isActive = isLogoActive;

    return HoverBuilder(
      builder: (context, isHoveredMain) {
        final baseBg = isActive
            ? (isHoveredMain
                  ? colors.roseDanger.withAlpha(180)
                  : colors.roseDanger.withAlpha(120))
            : colors.border.withAlpha(isHoveredMain ? 35 : 18);

        final baseBorder = isActive
            ? colors.roseDanger
            : colors.border.withAlpha(isHoveredMain ? 50 : 25);

        final text = isActive ? Colors.white : colors.textPrimary;

        return ClipRRect(
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: Container(
            height: 34,
            decoration: BoxDecoration(
              color: baseBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: baseBorder, width: 1.0),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Main button: toggle logo
                GestureDetector(
                  onTap: onToggle,
                  child: Container(
                    color: Colors.transparent,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 7,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconTheme(
                          data: IconThemeData(color: text, size: 14),
                          child: const Icon(Icons.church, size: 14),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isActive ? 'LOGO ON' : 'LOGO (F4)',
                          style: OutfitStyle.get(
                            color: text,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Divider
                Container(
                  width: 1,
                  height: 18,
                  color: isActive
                      ? Colors.white.withAlpha(60)
                      : colors.border.withAlpha(30),
                ),
                // Edit button: opens logo modal
                HoverBuilder(
                  builder: (context, isHoveredEdit) {
                    return Tooltip(
                      message: 'Edit Logo & Branding',
                      child: GestureDetector(
                        onTap: onEdit,
                        child: Container(
                          height: 34,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          color: isHoveredEdit
                              ? colors.border.withAlpha(35)
                              : Colors.transparent,
                          child: Center(
                            child: Icon(
                              Icons.edit_outlined,
                              size: 13,
                              color: isHoveredEdit
                                  ? (isActive
                                        ? Colors.white
                                        : colors.goldPrimary)
                                  : (isActive
                                        ? Colors.white70
                                        : colors.textSecondary),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
