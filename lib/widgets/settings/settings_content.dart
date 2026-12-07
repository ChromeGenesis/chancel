import 'package:flutter/material.dart';

import '../../services/theme_service.dart';
import '../glass_widgets.dart';

/// Shared content language for settings panes.
///
/// Settings are a workspace, not a stack of cards: each group is a titled
/// block separated by a hairline, rows keep their label beside a fixed-width
/// control, and fields put the label above the input. Nothing here stretches a
/// switch or dropdown across the pane.
class SettingsGroup extends StatelessWidget {
  final String title;
  final String? description;
  final Widget? trailing;
  final Widget child;

  const SettingsGroup({
    super.key,
    required this.title,
    this.description,
    this.trailing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: OutfitStyle.get(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: colors.textPrimary,
                    ),
                  ),
                  if (description != null && description!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Text(
                        description!,
                        style: OutfitStyle.get(
                          fontSize: 13.5,
                          height: 1.4,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 16), trailing!],
          ],
        ),
        const SizedBox(height: 12),
        Divider(height: 1, color: colors.divider),
        const SizedBox(height: 14),
        child,
      ],
    );
  }
}

/// Two settings groups side by side when there is room. Narrow windows stack
/// them, so a 900px minimum modal still reads as one column.
class SettingsColumns extends StatelessWidget {
  final Widget left;
  final Widget right;
  final double gap;

  const SettingsColumns({
    super.key,
    required this.left,
    required this.right,
    this.gap = 32,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 760) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [left, const SizedBox(height: 28), right],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            SizedBox(width: gap),
            Expanded(child: right),
          ],
        );
      },
    );
  }
}

/// A field with the label above the control.
///
/// The optional [maxWidth] is the important part: a settings input should stop
/// at a readable measure even when the pane is wider. Full-width rows pass
/// [maxWidth] explicitly.
class SettingsField extends StatelessWidget {
  final String label;
  final String? description;
  final Widget? trailing;
  final Widget child;
  final double maxWidth;

  const SettingsField({
    super.key,
    required this.label,
    this.description,
    this.trailing,
    required this.child,
    this.maxWidth = 560,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: OutfitStyle.get(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 12), trailing!],
            ],
          ),
          if (description != null && description!.isNotEmpty) ...[
            const SizedBox(height: 3),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Text(
                description!,
                style: OutfitStyle.get(
                  fontSize: 13,
                  height: 1.4,
                  color: colors.textSecondary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: SizedBox(width: double.infinity, child: child),
            ),
          ),
        ],
      ),
    );
  }
}

/// A control row with the label on the left and a fixed-width control on the
/// right. Long labels wrap instead of squeezing the control; narrow panes stack
/// the control under the label.
class SettingsRow extends StatelessWidget {
  final String label;
  final String? description;
  final Widget control;
  final double controlMaxWidth;

  const SettingsRow({
    super.key,
    required this.label,
    this.description,
    required this.control,
    this.controlMaxWidth = 260,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final labelBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: OutfitStyle.get(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: colors.textPrimary,
          ),
        ),
        if (description != null && description!.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            description!,
            style: OutfitStyle.get(
              fontSize: 13,
              height: 1.4,
              color: colors.textSecondary,
            ),
          ),
        ],
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 520) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                labelBlock,
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: controlMaxWidth),
                    child: control,
                  ),
                ),
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: labelBlock),
              const SizedBox(width: 20),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: controlMaxWidth),
                child: control,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Stacked rows separated by hairlines. Use for switch lists and other
/// repeating controls so each row reads as one deliberate line.
class SettingsRows extends StatelessWidget {
  final List<Widget> children;

  const SettingsRows({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(Divider(height: 1, color: colors.divider));
      rows.add(children[i]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

/// Quiet explanatory line, not another bordered box.
class SettingsHint extends StatelessWidget {
  final String text;
  final IconData icon;

  const SettingsHint(
    this.text, {
    super.key,
    this.icon = Icons.info_outline_rounded,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: colors.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: OutfitStyle.get(
                fontSize: 13,
                height: 1.4,
                color: colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A left-rule notice for disabled or security-relevant state. This replaces
/// the old bordered cards that made every warning look like a panel.
class SettingsNotice extends StatelessWidget {
  final String text;
  final Color? color;

  const SettingsNotice(this.text, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = color ?? colors.goldPrimary;
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: accent.withAlpha(context.isDark ? 20 : 12),
        border: Border(left: BorderSide(color: accent, width: 2)),
      ),
      child: Text(
        text,
        style: OutfitStyle.get(
          fontSize: 12.5,
          height: 1.4,
          color: colors.textPrimary,
        ),
      ),
    );
  }
}

/// A number and its caption, used for library totals.
class SettingsStat extends StatelessWidget {
  final String value;
  final String label;

  const SettingsStat({super.key, required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: OutfitStyle.get(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: OutfitStyle.get(fontSize: 12.5, color: colors.textSecondary),
        ),
      ],
    );
  }
}
