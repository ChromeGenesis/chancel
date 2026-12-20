import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/companion_service.dart';
import '../../services/display_sync.dart';
import '../../services/extension_service.dart';
import '../../services/splash_templates.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';
import '../../widgets/splash/splash_editor_modal.dart';

class OperatorHeader extends StatefulWidget {
  final bool isListening;

  /// Live mic input level (0..1). A ValueListenable so the 10–30 Hz PCM
  /// volume ticks rebuild only the equalizer bars, never the whole header.
  final ValueListenable<double> audioLevel;
  final VoidCallback onToggleListening;
  final VoidCallback onLaunchProjector;
  final bool isProjectorActive;
  final VoidCallback onOpenCompanion;
  final VoidCallback onOpenSettings;
  final VoidCallback onShowShortcuts;

  const OperatorHeader({
    super.key,
    required this.isListening,
    required this.audioLevel,
    required this.onToggleListening,
    required this.onLaunchProjector,
    this.isProjectorActive = false,
    required this.onOpenCompanion,
    required this.onOpenSettings,
    required this.onShowShortcuts,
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

  // (#100) The header only renders a couple of display-sync values (splash
  // visibility flags + preview mode). Skip setState when nothing it renders
  // changed — the sync service notifies at ~4 Hz for unrelated updates.
  String _renderSignature(DisplayState state, bool previewMode) =>
      '${state.isLive}|${state.contentType == ContentType.splash}'
      '|${state.isBlack}|${state.isClear}|$previewMode'
      '|${_displaySync.canUndoAir}|${_displaySync.undoAirLabel}'
      '|${_displaySync.recentAirEntries.map((entry) => '${entry.stepsBack}:${entry.label}:${entry.detail}').join('~')}';

  String? _lastSignature;

  void _onStateChange() {
    if (!mounted) return;
    final sig = _renderSignature(_displaySync.state, _displaySync.previewMode);
    if (sig == _lastSignature) return;
    _lastSignature = sig;
    setState(() {});
  }

  void _toggleSplash() => _displaySync.toggleSplash();

  void _editSplash(BuildContext context) {
    final store = SplashTemplateStore.instance;
    final churchSplash = _displaySync.state.churchSplash;
    final active =
        store.byId(churchSplash.id) ??
        (store.templates.isNotEmpty
            ? store.templates.first
            : ChurchSplashInfo());
    SplashEditorModal.show(
      context,
      initialSplash: active,
      title: 'Edit Church Splash Screen',
      onSave: (splash) async {
        await store.updateTemplate(splash);
        _displaySync.updateChurchSplash(splash);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _displaySync.state;
    final colors = context.colors;
    final isSplashActive =
        state.isLive &&
        state.contentType == ContentType.splash &&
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
              const ChancelLogo(size: 34),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        'Chancel Live',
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

          // Right: Back / Splash / Projector / Preview / Settings
          Row(
            children: [
              // Air undo: returns to whatever was live before the current
              // item. Gold while there is something to go back to, quiet
              // otherwise so the header does not grow a dead button.
              GlassIconButton(
                icon: Icons.undo_rounded,
                tooltip: _displaySync.previewMode
                    ? 'Exit Preview (F6) to go back'
                    : _displaySync.canUndoAir
                    ? 'Back to ${_displaySync.undoAirLabel} · Alt+Z'
                    : 'Nothing to go back to',
                onPressed: _displaySync.canUndoAir
                    ? _displaySync.undoAir
                    : null,
                color: _displaySync.canUndoAir
                    ? colors.goldPrimary.withAlpha(28)
                    : null,
                iconColor: _displaySync.canUndoAir
                    ? colors.goldPrimary
                    : colors.textMuted.withAlpha(110),
              ),
              if (_displaySync.canUndoAir) ...[
                const SizedBox(width: 4),
                PopupMenuButton<int>(
                  tooltip: 'Recent live items',
                  color: colors.surface,
                  // A live operator needs the menu to appear and dismiss on
                  // the same frame as the click; Material's default scale and
                  // fade transition made it feel sticky.
                  popUpAnimationStyle: AnimationStyle.noAnimation,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: colors.border.withAlpha(context.isDark ? 25 : 15),
                    ),
                  ),
                  onSelected: _displaySync.restoreAir,
                  itemBuilder: (ctx) => [
                    PopupMenuItem<int>(
                      enabled: false,
                      height: 28,
                      child: SectionLabel(
                        'RECENT LIVE ITEMS',
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                      ),
                    ),
                    for (final entry in _displaySync.recentAirEntries)
                      PopupMenuItem<int>(
                        value: entry.stepsBack,
                        child: Row(
                          children: [
                            Icon(
                              Icons.history_rounded,
                              size: 14,
                              color: colors.goldPrimary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    entry.label,
                                    style: OutfitStyle.get(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                  if (entry.detail.isNotEmpty)
                                    Text(
                                      entry.detail,
                                      style: OutfitStyle.get(
                                        fontSize: 10,
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  child: GlassIconButton(
                    icon: Icons.history_rounded,
                    tooltip: null,
                    color: colors.goldPrimary.withAlpha(20),
                    iconColor: colors.goldPrimary,
                  ),
                ),
              ],
              const SizedBox(width: 8),

              // Splash Screen Toggle (F4) & Secondary Tap to Configure
              GlassButton(
                icon: const Icon(Icons.water_drop, size: 14),
                label: isSplashActive ? 'SPLASH ON' : 'SPLASH (F4)',
                isPrimary: isSplashActive,
                tooltip: isSplashActive
                    ? 'Hide Splash (F4) • Right-click to configure'
                    : 'Splash (F4) • Right-click to configure',
                color: colors.primary.withAlpha(isSplashActive ? 60 : 15),
                onPressed: _toggleSplash,
                onSecondaryTap: () => _editSplash(context),
              ),
              const SizedBox(width: 8),

              // Projector Window Launch / Toggle (F5)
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

              // Preview Mode Toggle (F6) — preview locally without broadcasting to projector
              GlassButton(
                icon: const Icon(Icons.tv_off_rounded, size: 14),
                label: _displaySync.previewMode
                    ? 'PREVIEWING (F6)'
                    : 'PREVIEW (F6)',
                isDanger: _displaySync.previewMode,
                color: colors.primary.withAlpha(
                  _displaySync.previewMode ? 60 : 15,
                ),
                onPressed: _displaySync.togglePreview,
              ),
              const SizedBox(width: 8),

              // Stage & Remote companion. The icon turns gold while the local
              // server is ready; a filled button and a count badge appear once
              // at least one phone is paired, so "connected" is visible from
              // across the room.
              ListenableBuilder(
                listenable: CompanionService.instance,
                builder: (context, _) {
                  final companion = CompanionService.instance;
                  final running = companion.isRunning;
                  final connected = companion.connectedCount;
                  final connectedLabel = connected == 1
                      ? '1 device connected'
                      : '$connected devices connected';
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      GlassIconButton(
                        icon: Icons.phone_iphone_rounded,
                        tooltip: connected > 0
                            ? 'Stage & Remote · $connectedLabel'
                            : running
                            ? 'Stage & Remote (live on your Wi-Fi)'
                            : 'Stage & Remote',
                        isActive: connected > 0,
                        activeColor: colors.goldPrimary,
                        iconColor: running ? colors.goldPrimary : null,
                        onPressed: widget.onOpenCompanion,
                      ),
                      if (connected > 0)
                        Positioned(
                          right: -4,
                          top: -4,
                          child: _CompanionCountBadge(count: connected),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(width: 8),

              // Keyboard shortcut guide (Ctrl+Shift+/)
              GlassIconButton(
                icon: Icons.keyboard_outlined,
                tooltip: 'Keyboard Shortcuts (Ctrl+Shift+/)',
                onPressed: widget.onShowShortcuts,
              ),
              const SizedBox(width: 8),

              // Settings Dialog. A quiet dot means an extension update is
              // waiting; a small ring means content is downloading.
              ListenableBuilder(
                listenable: ExtensionService.instance,
                builder: (context, _) => ValueListenableBuilder(
                  valueListenable: ExtensionService.instance.syncStatuses,
                  builder: (context, statuses, _) {
                    final pending = ExtensionService.instance.updateCount > 0;
                    final busy = statuses.values.any((status) => status.isBusy);
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        GlassIconButton(
                          icon: Icons.settings,
                          tooltip: busy
                              ? 'Updating extension content'
                              : pending
                              ? 'Extension update available'
                              : 'Chancel Settings',
                          onPressed: widget.onOpenSettings,
                        ),
                        if (pending || busy)
                          Positioned(
                            right: 5,
                            top: 5,
                            child: busy
                                ? SizedBox(
                                    width: 10,
                                    height: 10,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.6,
                                      color: colors.goldPrimary,
                                    ),
                                  )
                                : Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: colors.goldPrimary,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: colors.surface,
                                        width: 1,
                                      ),
                                    ),
                                  ),
                          ),
                      ],
                    );
                  },
                ),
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
  final ValueListenable<double> audioLevel;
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
            // Level updates arrive at 10–30 Hz; ValueListenableBuilder keeps
            // them scoped to the bars (the pulse loop rebuilds them anyway).
            child: ValueListenableBuilder<double>(
              valueListenable: widget.audioLevel,
              builder: (ctx, rawLevel, _) => AnimatedBuilder(
                animation: _pulse,
                builder: (ctx, _) {
                  final t = _pulse.value; // 0..1, looping while listening
                  final level = rawLevel.clamp(0.0, 1.0);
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
                              : (3 + 19 * level * _barScales[i]).clamp(
                                  3.0,
                                  24.0,
                                ),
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
          ),
        ],
      ],
    );
  }
}

/// Paired-device count on the Stage & Remote button. Hidden at zero, so the
/// badge itself means "a phone is connected right now".
class _CompanionCountBadge extends StatelessWidget {
  final int count;

  const _CompanionCountBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      constraints: const BoxConstraints(minWidth: 17),
      height: 17,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.live,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: colors.surface, width: 1.5),
      ),
      child: Text(
        '$count',
        style: OutfitStyle.get(
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          height: 1,
          color: colors.liveBadgeText,
        ),
      ),
    );
  }
}
