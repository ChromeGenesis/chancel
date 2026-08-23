import 'package:flutter/material.dart';

import '../models/models.dart';
import '../screens/tv/tv_alert_ticker.dart';
import '../services/theme_service.dart';
import 'glass_widgets.dart';

class AlertEditorModal extends StatefulWidget {
  final AlertItem initialItem;
  final bool isNew;
  final ValueChanged<AlertItem>? onSave;
  final ValueChanged<AlertItem>? onSaveAndBroadcast;

  const AlertEditorModal({
    super.key,
    required this.initialItem,
    required this.isNew,
    this.onSave,
    this.onSaveAndBroadcast,
  });

  static Future<void> show(
    BuildContext context, {
    AlertItem? initial,
    ValueChanged<AlertItem>? onSave,
    ValueChanged<AlertItem>? onSaveAndBroadcast,
  }) {
    final isNew = initial == null;
    final item =
        initial ??
        AlertItem(
          id: 'alert_${DateTime.now().millisecondsSinceEpoch}',
          text:
              'Welcome to Mcfan Outreach — Please ensure all mobile devices are silenced during service.',
          category: 'Notice',
          iconName: 'campaign',
          style: 'amber',
          speed: 'normal',
          loopCount: 0,
        );

    return showDialog(
      context: context,
      barrierColor: Colors.black.withAlpha(180),
      builder: (ctx) => AlertEditorModal(
        initialItem: item,
        isNew: isNew,
        onSave: onSave,
        onSaveAndBroadcast: onSaveAndBroadcast,
      ),
    );
  }

  @override
  State<AlertEditorModal> createState() => _AlertEditorModalState();
}

class _AlertEditorModalState extends State<AlertEditorModal> {
  late final TextEditingController _textController;
  late String _selectedCategory;
  late String _selectedIcon;
  late String _selectedStyle;
  late String _selectedSpeed;
  late int _selectedLoopCount;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.initialItem.text);
    _selectedCategory = widget.initialItem.category;
    _selectedIcon = widget.initialItem.iconName;
    _selectedStyle = widget.initialItem.style;
    _selectedSpeed = widget.initialItem.speed;
    _selectedLoopCount = widget.initialItem.loopCount;
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  AlertItem _buildCurrentItem({bool isLive = true}) {
    return widget.initialItem.copyWith(
      text: _textController.text.trim().isEmpty
          ? 'Alert notice text preview...'
          : _textController.text.trim(),
      category: _selectedCategory,
      iconName: _selectedIcon,
      style: _selectedStyle,
      speed: _selectedSpeed,
      loopCount: _selectedLoopCount,
      isLive: isLive,
    );
  }

  void _savePresetOnly() {
    final item = _buildCurrentItem(isLive: false);
    Navigator.of(context).pop();
    if (widget.onSave != null) {
      widget.onSave!(item);
    } else if (widget.onSaveAndBroadcast != null) {
      widget.onSaveAndBroadcast!(item);
    }
  }

  void _saveAndBroadcast() {
    final item = _buildCurrentItem(isLive: true);
    Navigator.of(context).pop();
    widget.onSaveAndBroadcast?.call(item);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return GlassModalShell(
      width: 620,
      maxHeight: 700,
      icon: Icon(Icons.campaign_outlined, color: colors.primary, size: 20),
      title: widget.isNew ? 'New Alert Preset' : 'Edit Alert Preset',
      subtitle: 'Configure scrolling lower-third marquee banner for projection',
      actions: [
        GlassButton(
          label: 'Cancel',
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 8),
        GlassButton(
          icon: const Icon(Icons.bookmark_outline, size: 14),
          label: 'Save Template',
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          onPressed: _savePresetOnly,
        ),
        if (widget.onSaveAndBroadcast != null) ...[
          const SizedBox(width: 8),
          GlassButton(
            icon: const Icon(Icons.bolt, size: 14),
            label: 'Broadcast Live',
            isPrimary: true,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            onPressed: _saveAndBroadcast,
          ),
        ],
      ],
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Live Ticker Preview
            const SectionLabel('LIVE MARQUEE PREVIEW'),
            const SizedBox(height: 8),
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: colors.border.withAlpha(isDark ? 40 : 25),
                ),
              ),
              child: TvAlertTicker(
                key: ValueKey(
                  'preview_${_selectedCategory}_${_selectedStyle}_${_selectedSpeed}_${_textController.text}',
                ),
                alert: _buildCurrentItem(),
                isPreview: true,
              ),
            ),
            const SizedBox(height: 18),

            // Message Text Input
            const SectionLabel('ALERT MESSAGE'),
            const SizedBox(height: 8),
            TextField(
              controller: _textController,
              maxLines: 2,
              onChanged: (_) => setState(() {}),
              style: OutfitStyle.get(
                fontSize: 13,
                color: colors.foreground,
              ),
              decoration: InputDecoration(
                hintText:
                    'Type alert text (e.g. Parent of Child #302 to Nursery, License Plate ABC-123...)',
                hintStyle: OutfitStyle.get(
                  fontSize: 12,
                  color: colors.textMuted,
                ),
                filled: true,
                fillColor: colors.surface.withAlpha(isDark ? 100 : 160),
                contentPadding: const EdgeInsets.all(12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(
                    color: colors.border.withAlpha(60),
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(
                    color: colors.primary,
                    width: 1.5,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Category Pill Selector
            const SectionLabel('ALERT CATEGORY & ICON'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: AlertItem.defaultCategories.map((cat) {
                final isSelected = _selectedCategory == cat.name;
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedCategory = cat.name;
                      _selectedIcon = cat.icon;
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? colors.primary.withAlpha(isDark ? 50 : 60)
                          : colors.surface.withAlpha(isDark ? 90 : 130),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected
                            ? colors.primary
                            : colors.border.withAlpha(40),
                        width: isSelected ? 1.4 : 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          cat.name,
                          style: OutfitStyle.get(
                            fontSize: 11.5,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.w600,
                            color: isSelected
                                ? colors.primary
                                : colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),

            // Theme Color Styles
            const SectionLabel('BANNER COLOR THEME'),
            const SizedBox(height: 8),
            Row(
              children: AlertItem.defaultStyles.map((st) {
                final isSelected = _selectedStyle == st.id;
                final color = st.color;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedStyle = st.id),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      padding: const EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? color.withAlpha(40)
                            : colors.surface.withAlpha(isDark ? 80 : 120),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isSelected
                              ? color
                              : colors.border.withAlpha(30),
                          width: isSelected ? 1.5 : 1.0,
                        ),
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            st.name,
                            textAlign: TextAlign.center,
                            style: OutfitStyle.get(
                              fontSize: 10,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: isSelected ? color : colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),

            // Speed & Loop Count
            Row(
              children: [
                // Speed
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionLabel('SCROLL SPEED'),
                      const SizedBox(height: 8),
                      Row(
                        children: ['slow', 'normal', 'fast'].map((spd) {
                          final isSel = _selectedSpeed == spd;
                          return Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() => _selectedSpeed = spd),
                              child: Container(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: isSel
                                      ? colors.primary.withAlpha(
                                          isDark ? 50 : 60,
                                        )
                                      : colors.surface.withAlpha(
                                          isDark ? 80 : 120,
                                        ),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: isSel
                                        ? colors.primary
                                        : colors.border.withAlpha(30),
                                    width: isSel ? 1.4 : 1.0,
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    spd.toUpperCase(),
                                    style: OutfitStyle.get(
                                      fontSize: 10.5,
                                      fontWeight: isSel
                                          ? FontWeight.bold
                                          : FontWeight.w600,
                                      color: isSel
                                          ? colors.primary
                                          : colors.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),

                // Loops
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionLabel('REPEAT LOOPS'),
                      const SizedBox(height: 8),
                      Row(
                        children:
                            [
                              {'label': '1x', 'val': 1},
                              {'label': '2x', 'val': 2},
                              {'label': '3x', 'val': 3},
                              {'label': 'Loop ∞', 'val': 0},
                            ].map((lp) {
                              final isSel = _selectedLoopCount == lp['val'];
                              return Expanded(
                                child: GestureDetector(
                                  onTap: () => setState(
                                    () => _selectedLoopCount = lp['val'] as int,
                                  ),
                                  child: Container(
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSel
                                          ? colors.primary.withAlpha(
                                              isDark ? 50 : 60,
                                            )
                                          : colors.surface.withAlpha(
                                              isDark ? 80 : 120,
                                            ),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: isSel
                                            ? colors.primary
                                            : colors.border.withAlpha(30),
                                        width: isSel ? 1.4 : 1.0,
                                      ),
                                    ),
                                    child: Center(
                                      child: Text(
                                        lp['label'] as String,
                                        style: OutfitStyle.get(
                                          fontSize: 10.5,
                                          fontWeight: isSel
                                              ? FontWeight.bold
                                              : FontWeight.w600,
                                          color: isSel
                                              ? colors.primary
                                              : colors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
