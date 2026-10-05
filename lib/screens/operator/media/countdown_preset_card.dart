import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// Secondary overlay controls, collapsed behind one button so the card footer
/// stays readable at the narrowest workspace width.
enum _CardOverlayAction { cycleCorner, cycleStyle, toggleBind }

/// Card showing countdown preset metadata with instant broadcast & edit actions.
///
/// When this preset is the running corner overlay ([isDocked]) the card becomes
/// its own transport: the header shows live remaining time and the footer shows
/// the running controls. That keeps the controls next to the timer they govern
/// and, crucially, means nothing is inserted above the grid when a timer starts,
/// so the layout never shifts under the operator mid-service.
class CountdownPresetCard extends StatelessWidget {
  final CountdownItem preset;
  final bool isCurrent;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  /// Starts this preset immediately as a docked corner timer, without taking
  /// the slide full screen.
  final VoidCallback? onDock;

  /// True while this preset is the one running as a docked corner timer.
  final bool isDocked;

  /// The live overlay, non-null exactly when [isDocked]. Supplies the ticking
  /// digits and the running state shown on the card.
  final OverlayTimer? overlay;

  final DisplaySyncService? displaySync;

  const CountdownPresetCard({
    super.key,
    required this.preset,
    required this.isCurrent,
    required this.onTap,
    required this.onEdit,
    this.onDock,
    this.isDocked = false,
    this.overlay,
    this.displaySync,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isTargetTime = preset.targetTime != null;
    final durationStr = isTargetTime
        ? preset.targetTime!
        : formatDurationMs(preset.totalSeconds * 1000);

    return InteractiveCardShell(
      isSelected: isCurrent || isDocked,
      onTap: onTap,
      accentColor: colors.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // ── Header Row ──────────────────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              PresetCategoryTag(
                color: isDocked ? colors.live : colors.primary,
                label: isDocked
                    ? 'DOCKED'
                    : isTargetTime
                    ? 'Target: ${preset.targetTime}'
                    : preset.style,
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isTargetTime && !isDocked) ...[
                    Icon(
                      Icons.schedule_rounded,
                      size: 14,
                      color: isCurrent ? colors.primary : colors.textSecondary,
                    ),
                    const SizedBox(width: 4),
                  ],
                  // The slot that normally shows the preset's total shows live
                  // remaining time while this card is the running timer, so
                  // the number the operator cares about is already in view.
                  if (overlay != null)
                    _LiveDigits(
                      overlay: overlay!,
                      color: isDocked ? colors.live : colors.primary,
                    )
                  else
                    Text(
                      durationStr,
                      style: OutfitStyle.get(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: isCurrent ? colors.primary : colors.textPrimary,
                      ),
                    ),
                ],
              ),
            ],
          ),
          // ── Title & Subtitle ────────────────────────────────────
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                preset.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OutfitStyle.get(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                preset.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OutfitStyle.get(
                  fontSize: 10,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
          // ── Bottom Action Row ───────────────────────────────────
          // A control bar in both states: the docked card swaps the dock
          // action for its transport, and edit stays where it always is so
          // the trailing button never moves out from under the operator.
          isDocked && displaySync != null
              ? _DockedFooter(
                  overlay: overlay!,
                  displaySync: displaySync!,
                  onEdit: onEdit,
                )
              : PresetCardFooter(
                  accentColor: colors.primary,
                  onEdit: onEdit,
                  onDock: onDock,
                  isDocked: isDocked,
                ),
        ],
      ),
    );
  }
}

/// Running controls for the card that owns the live overlay timer.
///
/// Replaces [PresetCardFooter] only while this preset is docked, so the card
/// grid keeps a constant height and nothing shifts when a timer starts. The
/// running state is carried by the card itself — its highlight, the DOCKED
/// tag, the live digits in the header and the pause/play glyph below — so no
/// footer label competes with the buttons for width.
class _DockedFooter extends StatelessWidget {
  final OverlayTimer overlay;
  final DisplaySyncService displaySync;

  /// Editing stays available while the timer runs: the card that is on air is
  /// exactly the one an operator wants to fix mid-service.
  final VoidCallback onEdit;

  const _DockedFooter({
    required this.overlay,
    required this.displaySync,
    required this.onEdit,
  });

  static const int _stepSeconds = 60;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        PresetCardIconButton(
          icon: overlay.isRunning ? Icons.pause : Icons.play_arrow,
          tooltip: overlay.isRunning ? 'Pause' : 'Resume',
          onTap: displaySync.toggleOverlayTimerPlay,
        ),
        PresetCardIconButton(
          icon: Icons.remove,
          tooltip: '-${_stepSeconds ~/ 60}m',
          onTap: () => displaySync.adjustOverlayTimerSeconds(-_stepSeconds),
        ),
        PresetCardIconButton(
          icon: Icons.add,
          tooltip: '+${_stepSeconds ~/ 60}m',
          onTap: () => displaySync.adjustOverlayTimerSeconds(_stepSeconds),
        ),
        _OverflowMenu(overlay: overlay, displaySync: displaySync),
        PresetCardIconButton(
          icon: Icons.edit_outlined,
          tooltip: 'Edit preset',
          onTap: onEdit,
        ),
        PresetCardIconButton(
          icon: Icons.stop_circle_outlined,
          tooltip: 'Stop timer',
          color: colors.roseDanger,
          onTap: displaySync.clearOverlayTimer,
        ),
      ],
    );
  }
}

/// Corner, style and scope for the running timer, behind one button.
///
/// These are set once and then rarely touched mid-service, so they do not earn
/// a permanent slot in the card footer the way pause and stop do.
class _OverflowMenu extends StatelessWidget {
  final OverlayTimer overlay;
  final DisplaySyncService displaySync;

  const _OverflowMenu({required this.overlay, required this.displaySync});

  /// Scoping a timer to the current item is the one action that can fail
  /// silently, because binding to an empty content key makes the timer vanish
  /// on the next slide transition with no explanation. Say so instead.
  void _toggleBind(BuildContext context) {
    if (overlay.isGlobal && displaySync.state.contentKey.isEmpty) {
      GlassSnackbar.show(
        context,
        type: SnackType.warning,
        title: 'Nothing on screen to bind to',
        message:
            'Left as a persistent timer — it runs across every slide until '
            'you stop it.',
      );
      return;
    }
    displaySync.bindOverlayTimer(toCurrentItem: overlay.isGlobal);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return PopupMenuButton<_CardOverlayAction>(
      tooltip: 'Timer options',
      padding: EdgeInsets.zero,
      position: PopupMenuPosition.under,
      constraints: const BoxConstraints(minWidth: 168),
      color: context.isDark
          ? colors.surface.withAlpha(245)
          : Colors.white.withAlpha(250),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.borderSubtle),
      ),
      onSelected: (action) {
        switch (action) {
          case _CardOverlayAction.cycleCorner:
            displaySync.cycleOverlayTimerCorner();
          case _CardOverlayAction.cycleStyle:
            displaySync.setOverlayTimer(
              overlay.copyWith(
                style: overlay.style == OverlayTimerStyle.scrim
                    ? OverlayTimerStyle.minimal
                    : OverlayTimerStyle.scrim,
              ),
            );
          case _CardOverlayAction.toggleBind:
            _toggleBind(context);
        }
      },
      itemBuilder: (context) => [
        _item(
          context,
          Icons.crop_free,
          'Corner: ${overlay.corner.label}',
          _CardOverlayAction.cycleCorner,
        ),
        _item(
          context,
          overlay.style.icon,
          'Style: ${overlay.style.label}',
          _CardOverlayAction.cycleStyle,
        ),
        _item(
          context,
          overlay.isGlobal ? Icons.push_pin_outlined : Icons.push_pin,
          overlay.isGlobal ? 'Bind to this item' : 'Make persistent',
          _CardOverlayAction.toggleBind,
        ),
      ],
      // Matches the buttons either side of it: a menu trigger that is smaller
      // than its neighbours reads as a different kind of control.
      child: Padding(
        padding: const EdgeInsets.all(PresetCardIconButton.padding),
        child: Icon(
          Icons.more_horiz,
          size: PresetCardIconButton.iconSize,
          color: colors.textSecondary,
        ),
      ),
    );
  }

  PopupMenuItem<_CardOverlayAction> _item(
    BuildContext context,
    IconData icon,
    String label,
    _CardOverlayAction value,
  ) => PopupMenuItem<_CardOverlayAction>(
    value: value,
    height: 34,
    child: Row(
      children: [
        Icon(icon, size: 14, color: context.colors.textSecondary),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: OutfitStyle.get(
              fontSize: 11,
              color: context.colors.textPrimary,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Live remaining time, ticking once a second and rebuilding only itself so the
/// surrounding preset grid is not rebuilt 60 times a minute.
///
/// The heartbeat itself is [CountdownTicker], shared with the projector's
/// corner overlay so a paused, finished or re-targeted clock behaves the same
/// on the wall and on the card that governs it.
class _LiveDigits extends StatelessWidget {
  final OverlayTimer overlay;
  final Color color;

  const _LiveDigits({required this.overlay, required this.color});

  @override
  Widget build(BuildContext context) {
    final overtimeColor = context.colors.roseDanger;
    return CountdownTicker(
      timer: overlay,
      builder: (context, remaining) {
        final isOvertime = remaining < 0 && overlay.countUpWhenFinished;
        return Text(
          '${isOvertime ? '+' : ''}${formatDurationMs(remaining.abs() * 1000)}',
          style: FiraCodeStyle.get(
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: isOvertime ? overtimeColor : color,
            letterSpacing: 0.4,
          ),
        );
      },
    );
  }
}
