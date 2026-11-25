import 'dart:async';

import 'package:flutter/material.dart';

import '../../../services/bible_engine.dart';
import '../../../services/extension_service.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/shared/text_style_cache.dart';

class SidebarTranslationSelector extends StatefulWidget {
  final String activeTranslation;
  final ValueChanged<String>? onSelectTranslation;

  const SidebarTranslationSelector({
    super.key,
    required this.activeTranslation,
    this.onSelectTranslation,
  });

  @override
  State<SidebarTranslationSelector> createState() =>
      _SidebarTranslationSelectorState();
}

class _SidebarTranslationSelectorState
    extends State<SidebarTranslationSelector> {
  static const _builtinLabels = {
    'NLT': 'New Living Translation',
    'NIV': 'New International Version',
    'KJV': 'King James Version',
    'KJV S': 'KJV w/ Strong\'s Numbers',
    'NKJV': 'New King James Version',
    'AMP': 'Amplified Bible',
    'MSG': 'The Message',
    'BSB': 'Berean Standard Bible',
    'ASV': 'American Standard Version',
    'ESV': 'English Standard Version',
    'WEB': 'World English Bible',
  };

  List<({String code, String label, String badge})> _items = [
    for (final entry in _builtinLabels.entries)
      (
        code: entry.key,
        label: entry.value,
        badge: BibleEngine.offlineTranslations.contains(entry.key) ||
                entry.key == 'KJV S'
            ? 'Offline'
            : 'Online',
      ),
  ];

  final ExtensionService _extensions = ExtensionService.instance;

  @override
  void initState() {
    super.initState();
    _extensions.addListener(_onExtensionsChanged);
    unawaited(_loadTranslations());
  }

  void _onExtensionsChanged() {
    unawaited(_loadTranslations());
  }

  @override
  void dispose() {
    _extensions.removeListener(_onExtensionsChanged);
    super.dispose();
  }

  Future<void> _loadTranslations() async {
    final summaries = await ExtensionService.instance.translations();
    final extensionLabels = {
      for (final summary in summaries)
        summary.id.toUpperCase(): summary.name,
    };
    final codes = await BibleEngine.availableTranslations();
    if (!mounted) return;
    setState(() {
      _items = codes
          .map((code) {
            final extensionLabel = extensionLabels[code.toUpperCase()];
            return (
              code: code,
              label: extensionLabel ?? _builtinLabels[code] ?? code,
              badge: extensionLabel != null
                  ? 'Extension'
                  : BibleEngine.offlineTranslations.contains(code) ||
                          code == 'KJV S'
                      ? 'Offline'
                      : 'Online',
            );
          })
          .toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Theme(
      data: Theme.of(context).copyWith(
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
      ),
      child: PopupMenuButton<String>(
        tooltip: '',
        offset: const Offset(0, -220),
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: colors.border.withAlpha(context.isDark ? 25 : 15),
          ),
        ),
        onSelected: widget.onSelectTranslation,
        itemBuilder: (ctx) => [
          for (final item in _items)
            _buildTranslationItem(
              ctx,
              item.code,
              item.label,
              item.badge,
            ),
        ],
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: colors.scaffoldBackground.withAlpha(
                context.isDark ? 100 : 20,
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: colors.primary.withAlpha(context.isDark ? 70 : 110),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.bolt, size: 13, color: colors.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Bible: ${widget.activeTranslation}',
                    style: OutfitStyle.get(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: colors.primary,
                    ),
                  ),
                ),
                Icon(Icons.unfold_more, size: 13, color: colors.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  PopupMenuItem<String> _buildTranslationItem(
    BuildContext context,
    String code,
    String label,
    String badge,
  ) {
    final isSelected = widget.activeTranslation == code;
    final colors = context.colors;

    return PopupMenuItem<String>(
      value: code,
      height: 36,
      child: Row(
        children: [
          Icon(
            isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 13,
            color: isSelected
                ? colors.primary
                : colors.border.withAlpha(context.isDark ? 30 : 26),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  code,
                  style: OutfitStyle.get(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                    color: isSelected ? colors.primary : colors.foreground,
                  ),
                ),
                Text(
                  label,
                  style: OutfitStyle.get(
                    fontSize: 9,
                    color: colors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
            decoration: BoxDecoration(
              color: badge == 'Offline'
                  ? colors.emeraldLive.withAlpha(30)
                  : colors.border.withAlpha(context.isDark ? 15 : 10),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              badge,
              style: OutfitStyle.get(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: badge == 'Offline'
                    ? colors.emeraldLive
                    : colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
