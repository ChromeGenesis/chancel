import 'package:flutter/material.dart';
import 'text_style_cache.dart';

import '../../services/theme_service.dart';

/// Shared bottom action row used by preset cards (alerts, countdowns, etc.).
///
/// Deliberately text-free: the card's own selected / live / docked styling
/// already answers "is this on air?" at a glance, so the row is a control bar
/// — every pixel of it goes to the buttons instead of to a caption the
/// operator stops reading after the first service. [onDock] appears only on
/// cards that have a docked delivery mode, and the buttons spread across the
/// full card width for a comfortably large hit target.
///
/// [accentColor] tints the docked dock button; [onEdit] and [onDock] are
/// triggered when their icon buttons are tapped.
class PresetCardFooter extends StatelessWidget {
  final Color accentColor;
  final VoidCallback onEdit;

  /// Optional "show this immediately, docked in a corner" action.
  ///
  /// When null the dock button is omitted, so cards that have no docked
  /// delivery mode keep their original two-slot footer.
  final VoidCallback? onDock;

  /// True while this preset is the one running as a docked corner timer.
  /// Only meaningful when [onDock] is set.
  final bool isDocked;

  /// Optional "fire this later" action. Null omits the button, so presets
  /// that have no scheduled delivery keep their existing footer.
  final VoidCallback? onSchedule;

  /// Highlights the schedule button when this preset already has a pending
  /// schedule, so the card shows its own state instead of a caption.
  final bool isScheduled;

  const PresetCardFooter({
    super.key,
    required this.accentColor,
    required this.onEdit,
    this.onDock,
    this.isDocked = false,
    this.onSchedule,
    this.isScheduled = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        if (onDock != null)
          PresetCardIconButton(
            icon: isDocked ? Icons.dock_rounded : Icons.dock_outlined,
            tooltip: 'Show now as a corner timer',
            color: isDocked ? accentColor : null,
            onTap: onDock!,
          ),
        if (onSchedule != null)
          PresetCardIconButton(
            icon: isScheduled
                ? Icons.schedule_rounded
                : Icons.schedule_send_outlined,
            tooltip: isScheduled
                ? 'Scheduled — tap to add another'
                : 'Schedule this alert',
            color: isScheduled ? accentColor : null,
            onTap: onSchedule!,
          ),
        PresetCardIconButton(
          icon: Icons.edit_outlined,
          tooltip: 'Edit preset',
          onTap: onEdit,
        ),
      ],
    );
  }
}

/// One icon action in a preset-card footer, or in the transport row that
/// replaces it while a card owns the live corner timer.
///
/// These buttons are visually identical on purpose — same hit target, tint and
/// tooltip shape — and had been hand-rolled at every call site, which is how
/// the tooltip on one of them went missing. [color] overrides the default
/// secondary tint for the few actions that carry state (a live dock, a
/// destructive stop).
///
/// [iconSize] and [padding] are public because a menu trigger sitting in the
/// same row has to match them without re-typing them.
class PresetCardIconButton extends StatelessWidget {
  /// Sized for a fingertip, not for a caption row: the footer is the card's
  /// control bar, and these are the primary way to start, adjust and stop a
  /// preset mid-service.
  static const double iconSize = 18.0;
  static const double padding = 6.0;

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color? color;

  const PresetCardIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.all(padding),
          child: Icon(
            icon,
            size: iconSize,
            color: color ?? context.colors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// Compact pill-shaped category / style tag used in preset-card headers.
///
/// Renders an optional [icon] followed by [label] in uppercase, all tinted
/// with [color]. Matches the decoration used in [AlertPresetCard] and
/// [CountdownPresetCard].
class PresetCategoryTag extends StatelessWidget {
  final Color color;
  final String label;

  /// Optional leading icon. When omitted only the text label is shown.
  final IconData? icon;

  const PresetCategoryTag({
    super.key,
    required this.color,
    required this.label,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(35),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withAlpha(80), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label.toUpperCase(),
              style: OutfitStyle.get(
                fontSize: 9,
                fontWeight: FontWeight.w800,
                color: color,
                letterSpacing: 0.5,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
