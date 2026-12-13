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
    _lastSyncSignature = _syncSignature();
  }

  // Only the fields this deck renders. DisplaySync notifies for every slide,
  // alert, zoom and transport change; rebuilding the whole preset grid for all
  // of them (even while hidden) was pure waste.
  String _lastSyncSignature = '';

  String _syncSignature() {
    final s = _displaySync.state;
    final a = s.activeAlert;
    return '${s.contentType.name}|${s.isLive}|${s.isClear}|'
        '${a?.id}|${a?.text}|${a?.category}|${a?.style}|'
        '${a?.loopCount}|${a?.isLive}';
  }

  void _onSyncChange() {
    final sig = _syncSignature();
    if (sig == _lastSyncSignature) return;
    _lastSyncSignature = sig;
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
    final time = formatClockHm(when);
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

  AlertCategoryOption get _selectedCategory {
    for (final category in AlertItem.defaultCategories) {
      if (category.name == _quickCategory) return category;
    }
    return AlertItem.defaultCategories.first;
  }

  void _selectCategory(AlertCategoryOption category) {
    setState(() {
      _quickCategory = category.name;
      _quickIcon = category.icon;
      _quickStyle = category.style;
    });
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
    // One snapshot per build: the pending getter allocated a fresh
    // unmodifiable list for every card, every rebuild.
    final scheduledTexts = {for (final s in _scheduler.pending) s.alert.text};

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Live transport stays first when an alert is on air; it is the
          // one thing the operator must be able to stop without scrolling.
          if (isAlertLive) ...[
            LiveAlertTransportStrip(
              activeAlert: activeAlert,
              displaySync: _displaySync,
              onEdit: () => _openAlertEditor(initial: activeAlert),
            ),
            const SizedBox(height: 12),
          ],

          // One-row composer. The category and loop pickers are menus, not
          // seven chips and a second row, so the whole control is 56px tall
          // and the presets keep the rest of the pane.
          _quickFireComposer(context, isDark),
          const ScheduledAlertsStrip(),
          const SizedBox(height: 18),

          LayoutBuilder(
            builder: (context, constraints) {
              final showHint = constraints.maxWidth >= 560;
              return Row(
                children: [
                  const SectionLabel('ALERT PRESETS'),
                  if (showHint) ...[
                    const Spacer(),
                    Text(
                      'Tap a card to broadcast',
                      style: OutfitStyle.get(
                        fontSize: 10.5,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 10),

          LayoutBuilder(
            builder: (context, constraints) {
              // Give cards more width before squeezing another column in:
              // alert copy is a full sentence, not a two-word title. A fixed
              // row height keeps the grid dense — an aspect ratio made the
              // cards grow into empty space on a wide deck.
              final columns = (constraints.maxWidth / 260).floor().clamp(1, 4);
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  mainAxisExtent: 168,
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
                    isScheduled: scheduledTexts.contains(preset.text),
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
              );
            },
          ),
          const SizedBox(height: 72),
        ],
      ),
    );
  }

  Widget _quickFireComposer(BuildContext context, bool isDark) {
    final colors = context.colors;
    final category = _selectedCategory;
    final accent = AlertItem.colorForStyle(category.style);

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: colors.surface.withAlpha(isDark ? 110 : 150),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colors.border.withAlpha(isDark ? 40 : 25),
          width: 1.0,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 620;
          return Row(
            children: [
              PopupMenuButton<AlertCategoryOption>(
                tooltip: 'Alert category',
                onSelected: _selectCategory,
                itemBuilder: (context) => [
                  for (final option in AlertItem.defaultCategories)
                    PopupMenuItem<AlertCategoryOption>(
                      value: option,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            AlertItem.iconForName(option.icon),
                            size: 15,
                            color: AlertItem.colorForStyle(option.style),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            option.name,
                            style: OutfitStyle.get(
                              fontSize: 12,
                              color: colors.textPrimary,
                            ),
                          ),
                          if (option.name == category.name) ...[
                            const SizedBox(width: 8),
                            Icon(
                              Icons.check_rounded,
                              size: 14,
                              color: colors.goldPrimary,
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
                child: Container(
                  height: 40,
                  padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10),
                  decoration: BoxDecoration(
                    color: accent.withAlpha(isDark ? 26 : 20),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: accent.withAlpha(isDark ? 90 : 60),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        AlertItem.iconForName(category.icon),
                        size: 15,
                        color: accent,
                      ),
                      if (!compact) ...[
                        const SizedBox(width: 6),
                        Text(
                          category.name,
                          style: OutfitStyle.get(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                        ),
                      ],
                      const SizedBox(width: 2),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 15,
                        color: colors.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _quickTextController,
                  focusNode: widget.searchFocusNode,
                  onSubmitted: (_) => _fireQuickAlert(),
                  textInputAction: TextInputAction.send,
                  style: OutfitStyle.get(
                    fontSize: 12.5,
                    color: colors.foreground,
                  ),
                  decoration: glassInputDecoration(
                    context: context,
                    hintText:
                        'Instant alert: parent to nursery, car lights on, ...',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<int>(
                tooltip: 'Repeat count',
                initialValue: _quickLoopCount,
                onSelected: (value) => setState(() => _quickLoopCount = value),
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 0,
                    child: _loopMenuRow(
                      context,
                      'Continuous',
                      Icons.all_inclusive_rounded,
                    ),
                  ),
                  PopupMenuItem(
                    value: 1,
                    child: _loopMenuRow(
                      context,
                      'Once',
                      Icons.repeat_one_rounded,
                    ),
                  ),
                  PopupMenuItem(
                    value: 2,
                    child: _loopMenuRow(
                      context,
                      '2 loops',
                      Icons.repeat_rounded,
                    ),
                  ),
                  PopupMenuItem(
                    value: 3,
                    child: _loopMenuRow(
                      context,
                      '3 loops',
                      Icons.repeat_rounded,
                    ),
                  ),
                ],
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: colors.surface.withAlpha(isDark ? 80 : 120),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.border.withAlpha(50)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.repeat_rounded,
                        size: 14,
                        color: colors.textSecondary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _quickLoopCount == 0 ? '∞' : '${_quickLoopCount}x',
                        style: OutfitStyle.get(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GlassButton(
                icon: const Icon(Icons.bolt, size: 15),
                label: 'GO LIVE',
                isPrimary: true,
                tooltip: 'Broadcast this alert now',
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                onPressed: _fireQuickAlert,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _loopMenuRow(BuildContext context, String label, IconData icon) {
    final colors = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: colors.textSecondary),
        const SizedBox(width: 8),
        Text(
          label,
          style: OutfitStyle.get(fontSize: 12, color: colors.textPrimary),
        ),
      ],
    );
  }
}
