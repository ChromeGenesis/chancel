import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/models.dart';
import '../screens/tv/tv_alert_ticker.dart';
import '../services/theme_service.dart';
import 'glass_widgets.dart';

class AlertEditorModal extends StatefulWidget {
  final AlertItem initialItem;
  final bool isNew;
  final ValueChanged<AlertItem> onSaveAndBroadcast;

  const AlertEditorModal({
    super.key,
    required this.initialItem,
    required this.isNew,
    required this.onSaveAndBroadcast,
  });

  static Future<void> show(
    BuildContext context, {
    AlertItem? initial,
    required ValueChanged<AlertItem> onSaveAndBroadcast,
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

  final List<Map<String, String>> _categories = [
    {'name': 'Notice', 'icon': 'campaign'},
    {'name': 'Nursery', 'icon': 'child_care'},
    {'name': 'Vehicle', 'icon': 'directions_car'},
    {'name': 'Urgent', 'icon': 'notifications_active'},
    {'name': 'Giving', 'icon': 'volunteer_activism'},
    {'name': 'Welcome', 'icon': 'favorite'},
    {'name': 'General', 'icon': 'info'},
  ];

  final List<Map<String, dynamic>> _styles = [
    {'id': 'amber', 'name': 'Amber Gold', 'color': Color(0xFFF59E0B)},
    {'id': 'crimson', 'name': 'Crimson Red', 'color': Color(0xFFEF4444)},
    {'id': 'emerald', 'name': 'Emerald Green', 'color': Color(0xFF10B981)},
    {'id': 'midnight', 'name': 'Midnight Cyan', 'color': Color(0xFF38BDF8)},
    {'id': 'purple', 'name': 'Royal Purple', 'color': Color(0xFFA855F7)},
  ];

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

  AlertItem _buildCurrentItem() {
    return widget.initialItem.copyWith(
      text: _textController.text.trim().isEmpty
          ? 'Alert notice text preview...'
          : _textController.text.trim(),
      category: _selectedCategory,
      iconName: _selectedIcon,
      style: _selectedStyle,
      speed: _selectedSpeed,
      loopCount: _selectedLoopCount,
      isLive: true,
    );
  }

  void _save() {
    final item = _buildCurrentItem();
    widget.onSaveAndBroadcast(item);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Container(
        width: 620,
        constraints: const BoxConstraints(maxHeight: 700),
        decoration: BoxDecoration(
          color: colors.surface.withAlpha(isDark ? 235 : 245),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: colors.border.withAlpha(isDark ? 60 : 40),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(160),
              blurRadius: 32,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── 1. Header ───────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: colors.primary.withAlpha(30),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.primary.withAlpha(80)),
                    ),
                    child: Icon(
                      Icons.campaign_outlined,
                      size: 20,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.isNew ? 'New Live Alert' : 'Edit Alert Preset',
                          style: GoogleFonts.outfit(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: colors.foreground,
                          ),
                        ),
                        Text(
                          'Configure scrolling lower-third marquee banner for projection',
                          style: GoogleFonts.outfit(
                            fontSize: 11,
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    color: colors.textSecondary,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // ── 2. Scrollable Body ──────────────────────────────────────
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Live Ticker Preview
                    Text(
                      'LIVE MARQUEE PREVIEW',
                      style: GoogleFonts.outfit(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                        color: colors.textSecondary,
                      ),
                    ),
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
                    Text(
                      'ALERT MESSAGE',
                      style: GoogleFonts.outfit(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _textController,
                      maxLines: 2,
                      onChanged: (_) => setState(() {}),
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        color: colors.foreground,
                      ),
                      decoration: InputDecoration(
                        hintText:
                            'Type alert text (e.g. Parent of Child #302 to Nursery, License Plate ABC-123...)',
                        hintStyle: GoogleFonts.outfit(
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
                    Text(
                      'ALERT CATEGORY & ICON',
                      style: GoogleFonts.outfit(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _categories.map((cat) {
                        final isSelected = _selectedCategory == cat['name'];
                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedCategory = cat['name']!;
                              _selectedIcon = cat['icon']!;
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
                                  cat['name']!,
                                  style: GoogleFonts.outfit(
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
                    Text(
                      'BANNER COLOR THEME',
                      style: GoogleFonts.outfit(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: _styles.map((st) {
                        final isSelected = _selectedStyle == st['id'];
                        final color = st['color'] as Color;
                        return Expanded(
                          child: GestureDetector(
                            onTap: () =>
                                setState(() => _selectedStyle = st['id']),
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              padding: const EdgeInsets.symmetric(
                                vertical: 8,
                                horizontal: 4,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? color.withAlpha(40)
                                    : colors.surface.withAlpha(
                                        isDark ? 80 : 120,
                                      ),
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
                                    st['name'] as String,
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.outfit(
                                      fontSize: 10,
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                      color: isSelected
                                          ? color
                                          : colors.textSecondary,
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
                              Text(
                                'SCROLL SPEED',
                                style: GoogleFonts.outfit(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.0,
                                  color: colors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: ['slow', 'normal', 'fast'].map((spd) {
                                  final isSel = _selectedSpeed == spd;
                                  return Expanded(
                                    child: GestureDetector(
                                      onTap: () =>
                                          setState(() => _selectedSpeed = spd),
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
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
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
                                            style: GoogleFonts.outfit(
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
                              Text(
                                'REPEAT LOOPS',
                                style: GoogleFonts.outfit(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.0,
                                  color: colors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children:
                                    [
                                      {'label': '1x', 'val': 1},
                                      {'label': '2x', 'val': 2},
                                      {'label': '3x', 'val': 3},
                                      {'label': 'Loop ∞', 'val': 0},
                                    ].map((lp) {
                                      final isSel =
                                          _selectedLoopCount == lp['val'];
                                      return Expanded(
                                        child: GestureDetector(
                                          onTap: () => setState(
                                            () => _selectedLoopCount =
                                                lp['val'] as int,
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
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              border: Border.all(
                                                color: isSel
                                                    ? colors.primary
                                                    : colors.border.withAlpha(
                                                        30,
                                                      ),
                                                width: isSel ? 1.4 : 1.0,
                                              ),
                                            ),
                                            child: Center(
                                              child: Text(
                                                lp['label'] as String,
                                                style: GoogleFonts.outfit(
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
            ),
            const Divider(height: 1),

            // ── 3. Footer Actions ───────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  GlassButton(
                    label: 'Cancel',
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 10),
                  GlassButton(
                    icon: const Icon(Icons.bolt, size: 14),
                    label: 'Broadcast Alert Live',
                    isPrimary: true,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 9,
                    ),
                    onPressed: _save,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
