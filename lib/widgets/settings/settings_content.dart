import 'package:flutter/material.dart';

import '../../services/theme_service.dart';
import '../glass_widgets.dart';

/// Shared content language for settings panes.
///
/// The old panes mixed raw [Text], [SectionLabel] and bare controls at 9–11px,
/// so a full-height dialog still read like a dense form. Every pane now gets
/// the same rhythm: a named group, a plain-language description, generous
/// padding and controls that keep their labels visible.
class SettingsGroup extends StatelessWidget {
  final String title;
  final String? description;
  final Widget child;

  const SettingsGroup({
    super.key,
    required this.title,
    this.description,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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
          const SizedBox(height: 5),
          Text(
            description!,
            style: OutfitStyle.get(fontSize: 12.5, color: colors.textSecondary),
          ),
        ],
        const SizedBox(height: 8),
        Container(width: 40, height: 2, color: colors.primary.withAlpha(140)),
        const SizedBox(height: 14),
        child,
      ],
    );
  }
}

/// A field with the label ABOVE the control. Settings labels are often long;
/// a left column forces truncation, and a placeholder is not a durable label.
class SettingsField extends StatelessWidget {
  final String label;
  final String? description;
  final Widget child;

  const SettingsField({
    super.key,
    required this.label,
    this.description,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: OutfitStyle.get(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          if (description != null && description!.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              description!,
              style: OutfitStyle.get(fontSize: 12, color: colors.textSecondary),
            ),
            const SizedBox(height: 8),
          ] else
            const SizedBox(height: 7),
          child,
        ],
      ),
    );
  }
}

/// A control row with a name and a short purpose line. Used instead of
/// unlabelled fields and 10px helper text scattered under inputs.
class SettingsRow extends StatelessWidget {
  final String label;
  final String? description;
  final Widget control;

  const SettingsRow({
    super.key,
    required this.label,
    this.description,
    required this.control,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: OutfitStyle.get(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                if (description != null && description!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    description!,
                    style: OutfitStyle.get(
                      fontSize: 11.5,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: control,
          ),
        ],
      ),
    );
  }
}

/// Visible caption above a text field — placeholders are never the label.
class SettingsFieldLabel extends StatelessWidget {
  final String text;
  const SettingsFieldLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: OutfitStyle.get(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: context.colors.textSecondary,
      ),
    ),
  );
}
