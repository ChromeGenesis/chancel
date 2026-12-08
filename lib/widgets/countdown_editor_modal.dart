import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/theme_service.dart';
import 'glass_widgets.dart';

/// Modal dialog for creating and editing countdown presets and custom timers.
class CountdownEditorModal extends StatefulWidget {
  final CountdownItem initialItem;
  final bool isNew;

  /// Persists the edit without changing what is on air. Null disables the
  /// "Save" action and leaves "Broadcast Live" as the only way out.
  final ValueChanged<CountdownItem>? onSave;

  /// Persists the edit and puts the countdown on air.
  final ValueChanged<CountdownItem> onSaveAndBroadcast;

  const CountdownEditorModal({
    super.key,
    required this.initialItem,
    required this.isNew,
    required this.onSaveAndBroadcast,
    this.onSave,
  });

  static Future<void> show(
    BuildContext context, {
    CountdownItem? initial,
    required ValueChanged<CountdownItem> onSaveAndBroadcast,
    ValueChanged<CountdownItem>? onSave,
  }) {
    final isNew = initial == null;
    final item =
        initial ??
        CountdownItem(
          id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
          title: 'Sunday Service',
          subtitle: 'Service Starts In',
          totalSeconds: 300,
          style: 'glow',
        );

    return showDialog(
      context: context,
      barrierColor: Colors.black.withAlpha(180),
      builder: (ctx) => CountdownEditorModal(
        initialItem: item,
        isNew: isNew,
        onSave: onSave,
        onSaveAndBroadcast: onSaveAndBroadcast,
      ),
    );
  }

  @override
  State<CountdownEditorModal> createState() => _CountdownEditorModalState();
}

enum CountdownMode { duration, targetTime }

class _CountdownEditorModalState extends State<CountdownEditorModal> {
  late final TextEditingController _titleController;
  late final TextEditingController _subtitleController;
  late final TextEditingController _endMsgController;
  late int _minutes;
  late int _seconds;
  late String _selectedStyle;
  late bool _countUp;
  late CountdownMode _mode;
  late TimeOfDay _targetTime;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialItem.title);
    _subtitleController = TextEditingController(
      text: widget.initialItem.subtitle,
    );
    _endMsgController = TextEditingController(
      text: widget.initialItem.endMessage,
    );
    _minutes = widget.initialItem.totalSeconds ~/ 60;
    _seconds = widget.initialItem.totalSeconds % 60;
    _selectedStyle = widget.initialItem.style;
    _countUp = widget.initialItem.countUpWhenFinished;

    final now = DateTime.now();
    // If targetTime string is present, parse it, otherwise default to next round hour
    if (widget.initialItem.targetTime != null) {
      _mode = CountdownMode.targetTime;
      _targetTime =
          _parseTimeOfDay(widget.initialItem.targetTime!) ??
          TimeOfDay(hour: (now.hour + 1) % 24, minute: 0);
    } else {
      _mode = CountdownMode.duration;
      _targetTime = TimeOfDay(hour: (now.hour + 1) % 24, minute: 0);
    }
  }

  TimeOfDay? _parseTimeOfDay(String str) {
    try {
      final parts = str.split(':');
      if (parts.length >= 2) {
        final hour = int.parse(parts[0].trim());
        final minPart = parts[1].trim().split(' ')[0];
        final minute = int.parse(minPart);
        final isPm = str.toUpperCase().contains('PM');
        final isAm = str.toUpperCase().contains('AM');
        int actualHour = hour;
        if (isPm && actualHour < 12) actualHour += 12;
        if (isAm && actualHour == 12) actualHour = 0;
        return TimeOfDay(hour: actualHour, minute: minute);
      }
    } catch (_) {}
    return null;
  }

  String _formatTimeOfDay(TimeOfDay tod) {
    final hour = tod.hourOfPeriod == 0 ? 12 : tod.hourOfPeriod;
    final minute = tod.minute.toString().padLeft(2, '0');
    final period = tod.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$minute $period';
  }

  int _calculateSecondsFromTarget() {
    return CountdownItem.secondsUntilTime(_targetTime.hour, _targetTime.minute);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _subtitleController.dispose();
    _endMsgController.dispose();
    super.dispose();
  }

  Widget _buildStyleCard({
    required String id,
    required String title,
    required String description,
    required IconData icon,
  }) {
    final isSelected = id == _selectedStyle;
    final colors = context.colors;
    final isDark = context.isDark;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => setState(() => _selectedStyle = id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected
                ? colors.primary.withAlpha(isDark ? 45 : 35)
                : colors.surface.withAlpha(isDark ? 110 : 160),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected
                  ? colors.primary
                  : colors.border.withAlpha(isDark ? 30 : 20),
              width: isSelected ? 1.4 : 1.0,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: colors.goldGlow,
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: isSelected
                      ? colors.primary.withAlpha(isDark ? 50 : 40)
                      : colors.surfaceVariant,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(
                  icon,
                  size: 15,
                  color: isSelected ? colors.primary : colors.textSecondary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: OutfitStyle.get(
                        fontSize: 11.5,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.w600,
                        color: isSelected ? colors.primary : colors.textPrimary,
                      ),
                    ),
                    Text(
                      description,
                      style: OutfitStyle.get(
                        fontSize: 9.5,
                        color: colors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (isSelected) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.check_circle_rounded,
                  size: 14,
                  color: colors.primary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Builds the edited preset, or null when the inputs are not usable.
  CountdownItem? _buildDraft() {
    final int totalSec;
    final String? targetTimeStr;

    if (_mode == CountdownMode.targetTime) {
      totalSec = _calculateSecondsFromTarget();
      targetTimeStr = _formatTimeOfDay(_targetTime);
    } else {
      totalSec = (_minutes * 60) + _seconds;
      targetTimeStr = null;
    }

    if (totalSec <= 0) return null;

    return widget.initialItem.copyWith(
      title: _titleController.text.trim(),
      subtitle: _subtitleController.text.trim(),
      totalSeconds: totalSec,
      remainingSeconds: totalSec,
      style: _selectedStyle,
      endMessage: _endMsgController.text.trim(),
      countUpWhenFinished: _countUp,
      targetTime: targetTimeStr,
      clearTargetTime: _mode == CountdownMode.duration,
    );
  }

  /// Persists the edit without putting anything on air.
  void _saveOnly() {
    final updated = _buildDraft();
    if (updated == null) return;
    Navigator.of(context).pop();
    widget.onSave?.call(updated);
  }

  /// Persists the edit AND puts it on air. The caller owns persistence for both
  /// actions, so this deliberately fires only [onSaveAndBroadcast] — calling
  /// [onSave] here too would write the same row twice.
  void _submit() {
    final updated = _buildDraft();
    if (updated == null) return;
    Navigator.of(context).pop();
    widget.onSaveAndBroadcast(updated);
  }

  Future<void> _selectTargetTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _targetTime,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            timePickerTheme: TimePickerThemeData(
              backgroundColor: context.colors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
    if (picked != null) {
      setState(() => _targetTime = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    final targetSecRemaining = _calculateSecondsFromTarget();
    final targetMins = targetSecRemaining ~/ 60;
    final targetSecs = targetSecRemaining % 60;

    return GlassModalShell(
      width: 520,
      icon: Icon(Icons.timer_outlined, color: colors.goldPrimary, size: 18),
      title: widget.isNew ? 'Create Countdown' : 'Edit Countdown',
      actions: [
        GlassButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 8),
        // Only offered when the caller supplied a persist path. Callers that
        // just want to put a countdown on air (the deck-wide "Custom
        // Countdown" FAB) leave it null and keep the single broadcast action.
        if (widget.onSave != null)
          GlassButton(
            label: 'Save',
            icon: const Icon(Icons.save_outlined, size: 15),
            onPressed: _saveOnly,
          ),
        if (widget.onSave != null) const SizedBox(width: 8),
        GlassButton(
          label: 'Broadcast Live',
          isPrimary: true,
          icon: const Icon(Icons.play_arrow, size: 15),
          onPressed: _submit,
        ),
      ],
      body: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title
            const SectionLabel(
              'Countdown Title',
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 0,
              isUppercase: false,
            ),
            const SizedBox(height: 5),
            TextField(
              controller: _titleController,
              style: OutfitStyle.get(fontSize: 13, color: colors.textPrimary),
              decoration: glassInputDecoration(
                context: context,
                hintText: 'e.g. Pre-Service Welcome',
              ),
            ),
            const SizedBox(height: 12),

            // Subtitle
            const SectionLabel(
              'Subtitle / Caption',
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 0,
              isUppercase: false,
            ),
            const SizedBox(height: 5),
            TextField(
              controller: _subtitleController,
              style: OutfitStyle.get(fontSize: 13, color: colors.textPrimary),
              decoration: glassInputDecoration(
                context: context,
                hintText: 'e.g. Service Begins In',
              ),
            ),
            const SizedBox(height: 14),

            // Mode Selector: Duration vs Target Time
            const SectionLabel(
              'Countdown Method',
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 0,
              isUppercase: false,
            ),
            const SizedBox(height: 6),
            GlassSegmentedControl<CountdownMode>(
              selectedValue: _mode,
              onValueChanged: (val) => setState(() => _mode = val),
              children: {
                CountdownMode.duration: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 2,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.timelapse_rounded, size: 14),
                      const SizedBox(width: 6),
                      Text(
                        'Fixed Duration',
                        style: OutfitStyle.get(fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                CountdownMode.targetTime: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 2,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.alarm_rounded, size: 14),
                      const SizedBox(width: 6),
                      Text(
                        'Target Clock Time',
                        style: OutfitStyle.get(fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              },
            ),
            const SizedBox(height: 14),

            // Conditional Mode Inputs
            if (_mode == CountdownMode.duration) ...[
              // Duration Stepper (Minutes & Seconds)
              const SectionLabel(
                'Duration (Minutes : Seconds)',
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0,
                isUppercase: false,
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: GlassNumberStepper(
                      label: 'Minutes',
                      value: _minutes,
                      min: 0,
                      max: 99,
                      step: 1,
                      onChanged: (v) => setState(() => _minutes = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: GlassNumberStepper(
                      label: 'Seconds',
                      value: _seconds,
                      min: 0,
                      max: 55,
                      step: 5,
                      onChanged: (v) => setState(() => _seconds = v),
                    ),
                  ),
                ],
              ),
            ] else ...[
              // Target Time Picker & Quick Presets
              const SectionLabel(
                'Target Clock Time (Service Start)',
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0,
                isUppercase: false,
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surface.withAlpha(isDark ? 140 : 180),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: colors.border.withAlpha(isDark ? 30 : 20),
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.schedule_rounded,
                              size: 20,
                              color: colors.goldPrimary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _formatTimeOfDay(_targetTime),
                              style: OutfitStyle.get(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: colors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        GlassButton(
                          label: 'Change Time',
                          icon: const Icon(
                            Icons.edit_calendar_outlined,
                            size: 14,
                          ),
                          onPressed: _selectTargetTime,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Quick chips for common service start times
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final time in const [
                          TimeOfDay(hour: 8, minute: 0),
                          TimeOfDay(hour: 9, minute: 0),
                          TimeOfDay(hour: 9, minute: 30),
                          TimeOfDay(hour: 10, minute: 0),
                          TimeOfDay(hour: 11, minute: 0),
                          TimeOfDay(hour: 18, minute: 0),
                        ])
                          GlassChip(
                            label: _formatTimeOfDay(time),
                            isSelected:
                                _targetTime.hour == time.hour &&
                                _targetTime.minute == time.minute,
                            onTap: () => setState(() => _targetTime = time),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: colors.goldPrimary.withAlpha(isDark ? 25 : 15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 14,
                            color: colors.goldPrimary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Countdown will run for ${targetMins}m ${targetSecs}s from right now.',
                              style: OutfitStyle.get(
                                fontSize: 11,
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),

            // Visual Style Selector
            const SectionLabel(
              'Display Progress Style',
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 0,
              isUppercase: false,
            ),
            const SizedBox(height: 6),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 2.8,
              children: CountdownItem.defaultStyles.map((st) {
                return _buildStyleCard(
                  id: st.id,
                  title: st.title,
                  description: st.description,
                  icon: st.icon,
                );
              }).toList(),
            ),
            const SizedBox(height: 14),

            // End Message
            const SectionLabel(
              'Completion Message',
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 0,
              isUppercase: false,
            ),
            const SizedBox(height: 5),
            TextField(
              controller: _endMsgController,
              style: OutfitStyle.get(fontSize: 13, color: colors.textPrimary),
              decoration: glassInputDecoration(
                context: context,
                hintText: 'e.g. Welcome to Sanctuary',
              ),
            ),
            const SizedBox(height: 12),

            // Overtime toggle
            Row(
              children: [
                Checkbox(
                  value: _countUp,
                  activeColor: colors.primary,
                  onChanged: (v) => setState(() => _countUp = v ?? true),
                ),
                Text(
                  'Count up in red (+00:01) if timer runs over',
                  style: OutfitStyle.get(
                    fontSize: 11.5,
                    color: colors.textSecondary,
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
