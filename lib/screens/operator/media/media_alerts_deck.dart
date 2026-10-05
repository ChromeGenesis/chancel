import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/alert_editor_modal.dart';
import '../../../widgets/glass_widgets.dart';
import '../../../widgets/shared/schedule_drag_feedback.dart';
import 'alert_preset_card.dart';
import 'live_alert_transport_strip.dart';

/// Studio alerts deck: Quick-fire alert bar, preset library & live ticker transport controls.
class MediaAlertsDeck extends StatefulWidget {
  final FocusNode? searchFocusNode;

  const MediaAlertsDeck({super.key, this.searchFocusNode});

  @override
  State<MediaAlertsDeck> createState() => _MediaAlertsDeckState();
}

class _MediaAlertsDeckState extends State<MediaAlertsDeck> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  final TextEditingController _quickTextController = TextEditingController();
  String _quickCategory = 'Notice';
  String _quickIcon = 'campaign';
  String _quickStyle = 'amber';
  int _quickLoopCount = 0; // 0 = continuous

  final List<AlertItem> _presets = [
    AlertItem(
      id: 'nursery_call',
      text: 'Parent of Child #402 is requested in the nursery immediately.',
      category: 'Nursery',
      iconName: 'child_care',
      style: 'amber',
      speed: 'normal',
      loopCount: 0,
    ),
    AlertItem(
      id: 'vehicle_notice',
      text:
          'Vehicle with license plate [XYZ-9876] has headlights left on in the parking lot.',
      category: 'Vehicle',
      iconName: 'directions_car',
      style: 'crimson',
      speed: 'normal',
      loopCount: 3,
    ),
    AlertItem(
      id: 'tithes_giving',
      text:
          'Tithes & Offerings can be given securely online via Mcfan App, Church Center, or Sanctuary Giving Boxes.',
      category: 'Giving',
      iconName: 'volunteer_activism',
      style: 'emerald',
      speed: 'normal',
      loopCount: 2,
    ),
    AlertItem(
      id: 'sanctuary_notice',
      text:
          'Welcome to Mcfan Outreach — Please ensure all mobile devices and ringers are silenced during service.',
      category: 'Notice',
      iconName: 'notifications_active',
      style: 'midnight',
      speed: 'normal',
      loopCount: 2,
    ),
    AlertItem(
      id: 'ushers_meeting',
      text:
          'All Ministers, Ushers, and Media Team members please meet in Room 104 following the benediction.',
      category: 'Urgent',
      iconName: 'campaign',
      style: 'crimson',
      speed: 'fast',
      loopCount: 2,
    ),
    AlertItem(
      id: 'prayer_altar',
      text:
          'The Pastoral Prayer Ministry is available at the altar for prayer and anointing immediately following service.',
      category: 'Welcome',
      iconName: 'favorite',
      style: 'purple',
      speed: 'normal',
      loopCount: 2,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _displaySync.addListener(_onSyncChange);
  }

  void _onSyncChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _displaySync.removeListener(_onSyncChange);
    _quickTextController.dispose();
    super.dispose();
  }

  void _broadcastAlert(AlertItem alert) {
    _displaySync.setLiveAlert(alert);
    GlassSnackbar.show(
      context,
      type: SnackType.success,
      title: 'Alert Broadcast Live',
      message: 'Lower-third ticker is now scrolling on the live projection.',
    );
  }

  void _fireQuickAlert() {
    final text = _quickTextController.text.trim();
    if (text.isEmpty) {
      GlassSnackbar.show(
        context,
        type: SnackType.error,
        title: 'Empty Alert Message',
        message: 'Please enter a message before broadcasting.',
      );
      return;
    }

    final item = AlertItem(
      id: 'quick_${DateTime.now().millisecondsSinceEpoch}',
      text: text,
      category: _quickCategory,
      iconName: _quickIcon,
      style: _quickStyle,
      speed: 'normal',
      loopCount: _quickLoopCount,
      isLive: true,
    );

    _broadcastAlert(item);
  }

  Future<void> _openAlertEditor({AlertItem? initial}) async {
    await AlertEditorModal.show(
      context,
      initial: initial,
      onSave: (savedItem) {
        setState(() {
          final idx = _presets.indexWhere((p) => p.id == savedItem.id);
          if (idx >= 0) {
            _presets[idx] = savedItem;
          } else {
            _presets.insert(0, savedItem);
          }
        });
        GlassSnackbar.show(
          context,
          type: SnackType.success,
          title: 'Template Saved',
          message: 'Alert template "${savedItem.category}" updated successfully.',
        );
      },
      onSaveAndBroadcast: (item) {
        setState(() {
          final idx = _presets.indexWhere((p) => p.id == item.id);
          if (idx >= 0) {
            _presets[idx] = item;
          }
        });
        _broadcastAlert(item);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final activeAlert = _displaySync.state.activeAlert;
    final isAlertLive = activeAlert != null && activeAlert.isLive;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // â”€â”€ 1. Live Alert Status & Master Transport Strip â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          if (isAlertLive) ...[
            LiveAlertTransportStrip(
              activeAlert: activeAlert,
              displaySync: _displaySync,
              onEdit: () => _openAlertEditor(initial: activeAlert),
            ),
            const SizedBox(height: 16),
          ],

          // â”€â”€ 2. Quick-Fire Custom Alert Bar â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surface.withAlpha(isDark ? 110 : 150),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: colors.border.withAlpha(isDark ? 40 : 25),
                width: 1.0,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.flash_on, size: 15, color: colors.goldPrimary),
                    const SizedBox(width: 6),
                    const SectionLabel('QUICK-FIRE LIVE ALERT'),
                    const Spacer(),
                    // Quick Category Badges
                    ...AlertItem.defaultCategories.map((cat) {
                      final isSel = _quickCategory == cat.name;
                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            _quickCategory = cat.name;
                            _quickIcon = cat.icon;
                            _quickStyle = cat.style;
                          });
                        },
                        child: Container(
                          margin: const EdgeInsets.only(left: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: isSel
                                ? colors.primary.withAlpha(isDark ? 50 : 60)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isSel
                                  ? colors.primary
                                  : colors.border.withAlpha(25),
                            ),
                          ),
                          child: Text(
                            cat.name,
                            style: OutfitStyle.get(
                              fontSize: 10,
                              fontWeight: isSel
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: isSel
                                  ? colors.primary
                                  : colors.textSecondary,
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: 10),

                // Input + Broadcast Button Row
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _quickTextController,
                        focusNode: widget.searchFocusNode,
                        onSubmitted: (_) => _fireQuickAlert(),
                        style: OutfitStyle.get(
                          fontSize: 12.5,
                          color: colors.foreground,
                        ),
                        decoration: glassInputDecoration(
                          context: context,
                          hintText: 'Type instant alert (e.g. "Parent of Child #204 to Nursery", "License plate ABC-123 lights on")...',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Loops Selector (1x, 2x, âˆž)
                    PopupMenuButton<int>(
                      tooltip: 'Repeat Loop Count',
                      initialValue: _quickLoopCount,
                      onSelected: (val) =>
                          setState(() => _quickLoopCount = val),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surface.withAlpha(isDark ? 80 : 120),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: colors.border.withAlpha(50),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.repeat,
                              size: 14,
                              color: colors.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _quickLoopCount == 0
                                  ? 'Loop âˆž'
                                  : '${_quickLoopCount}x',
                              style: OutfitStyle.get(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      itemBuilder: (context) => [
                        const PopupMenuItem(value: 1, child: Text('1x Loop')),
                        const PopupMenuItem(value: 2, child: Text('2x Loops')),
                        const PopupMenuItem(value: 3, child: Text('3x Loops')),
                        const PopupMenuItem(
                          value: 0,
                          child: Text('Continuous (âˆž)'),
                        ),
                      ],
                    ),
                    const SizedBox(width: 8),

                    // Fire Button
                    GlassButton(
                      icon: const Icon(Icons.bolt, size: 14),
                      label: 'GO LIVE',
                      isPrimary: true,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      onPressed: _fireQuickAlert,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // â”€â”€ 3. Preset Library Section Header â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          const SectionLabel('CHURCH ALERT & NOTICE PRESETS'),
          const SizedBox(height: 10),

          // â”€â”€ 4. Presets Grid â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.45,
            ),
            itemCount: _presets.length,
            itemBuilder: (context, index) {
              final preset = _presets[index];
              final isCurrent = isAlertLive && activeAlert.id == preset.id;

              final card = AlertPresetCard(
                preset: preset,
                isCurrent: isCurrent,
                onTap: () => _broadcastAlert(preset),
                onEdit: () => _openAlertEditor(initial: preset),
              );

              return Draggable<AlertItem>(
                data: preset,
                dragAnchorStrategy: ScheduleDragFeedback.anchorBelowPointer,
                feedback: ScheduleDragFeedback(
                  icon: Icons.campaign_outlined,
                  title: preset.category,
                  color: const Color(0xFFEF4444),
                ),
                childWhenDragging: Opacity(opacity: 0.4, child: card),
                child: card,
              );
            },
          ),
          const SizedBox(height: 72),
        ],
      ),
    );
  }
}
