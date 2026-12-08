import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/alert_scheduler_service.dart';
import '../../../services/alert_templates.dart';
import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/alert_editor_modal.dart';
import '../../../widgets/glass_widgets.dart';
import '../../../widgets/shared/alert_schedule_sheet.dart';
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
  final AlertTemplateStore _store = AlertTemplateStore.instance;
  final AlertSchedulerService _scheduler = AlertSchedulerService.instance;
  final TextEditingController _quickTextController = TextEditingController();
  String _quickCategory = 'Notice';
  String _quickIcon = 'campaign';
  String _quickStyle = 'amber';
  int _quickLoopCount = 0; // 0 = continuous

  @override
  void initState() {
    super.initState();
    _displaySync.addListener(_onSyncChange);
    _store.addListener(_onStoreChanged);
    _scheduler.addListener(_onStoreChanged);
    _scheduler.init();
  }

  void _onSyncChange() {
    if (mounted) setState(() {});
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _displaySync.removeListener(_onSyncChange);
    _store.removeListener(_onStoreChanged);
    _scheduler.removeListener(_onStoreChanged);
    _quickTextController.dispose();
    super.dispose();
  }

  /// Files an alert to go live on its own later.
  Future<void> _scheduleAlert(AlertItem alert) async {
    final scheduled = await AlertScheduleSheet.show(context, alert: alert);
    if (scheduled == null || !mounted) return;
    final when = scheduled.fireAt;
    final time =
        '${when.hour.toString().padLeft(2, '0')}:'
        '${when.minute.toString().padLeft(2, '0')}';
    GlassSnackbar.show(
      context,
      type: SnackType.success,
      title: 'Alert Scheduled',
      message: '"${alert.text}" goes live at $time.',
    );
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

  /// Both editor actions persist. "Broadcast Live" additionally puts the alert
  /// on air — but whatever was just edited is still saved.
  Future<void> _openAlertEditor({AlertItem? initial}) async {
    await AlertEditorModal.show(
      context,
      initial: initial,
      onSave: (savedItem) async {
        await _store.updateTemplate(savedItem);
        if (!mounted) return;
        GlassSnackbar.show(
          context,
          type: SnackType.success,
          title: 'Template Saved',
          message: 'Alert template "${savedItem.category}" saved.',
        );
      },
      onSaveAndBroadcast: (item) async {
        await _store.updateTemplate(item);
        _broadcastAlert(item);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Templates arrive from SQLite, so the first frame has none. Gating on
    // isLoaded avoids flashing an empty preset grid on every launch —
    // MediaSplashDeck does the same.
    if (!_store.isLoaded) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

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
                          hintText:
                              'Type instant alert (e.g. "Parent of Child #204 to Nursery", "License plate ABC-123 lights on")...',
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
          // Schedules waiting to fire: what is coming, when, and a way out.
          const ScheduledAlertsStrip(),
          const SizedBox(height: 16),

          // ── 3. Preset Library Section Header ──────────────────────────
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
            itemCount: _store.templates.length,
            itemBuilder: (context, index) {
              final preset = _store.templates[index];
              final isCurrent = isAlertLive && activeAlert.id == preset.id;

              final card = AlertPresetCard(
                preset: preset,
                isCurrent: isCurrent,
                onTap: () => _broadcastAlert(preset),
                onEdit: () => _openAlertEditor(initial: preset),
                onSchedule: () => _scheduleAlert(preset),
                isScheduled: _scheduler.pending.any(
                  (s) => s.alert.text == preset.text,
                ),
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
