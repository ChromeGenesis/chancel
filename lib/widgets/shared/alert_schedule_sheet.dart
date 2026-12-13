import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/alert_scheduler_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';

/// Picks when an alert should go on the ticker by itself.
class AlertScheduleSheet extends StatefulWidget {
  final AlertItem alert;

  const AlertScheduleSheet({super.key, required this.alert});

  /// Opens the sheet and, on confirmation, files the schedule. Returns the
  /// scheduled alert (or null when dismissed).
  static Future<ScheduledAlert?> show(
    BuildContext context, {
    required AlertItem alert,
  }) {
    return showDialog<ScheduledAlert>(
      context: context,
      barrierColor: ChancelColors.modalBarrier,
      builder: (_) => AlertScheduleSheet(alert: alert),
    );
  }

  @override
  State<AlertScheduleSheet> createState() => _AlertScheduleSheetState();
}

class _AlertScheduleSheetState extends State<AlertScheduleSheet> {
  final TextEditingController _timeController = TextEditingController();
  final AlertSchedulerService _scheduler = AlertSchedulerService.instance;
  String? _error;

  @override
  void dispose() {
    _timeController.dispose();
    super.dispose();
  }

  Future<void> _scheduleAt(DateTime when) async {
    final scheduled = await _scheduler.schedule(widget.alert, when);
    if (!mounted) return;
    Navigator.of(context).pop(scheduled);
  }

  void _scheduleTypedTime() {
    var parsed = parseAlertClockTime(_timeController.text);
    if (parsed == null) {
      setState(() => _error = 'Enter a time like 11:20 or 1120');
      return;
    }
    // A time that has already passed today means tomorrow's service.
    if (!parsed.isAfter(DateTime.now())) {
      parsed = parsed.add(const Duration(days: 1));
    }
    _scheduleAt(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return GlassModalShell(
      width: 460,
      maxHeight: 560,
      icon: Icon(
        Icons.schedule_send_outlined,
        color: colors.goldPrimary,
        size: 20,
      ),
      title: 'Schedule Alert',
      subtitle: widget.alert.text,
      actions: [
        GlassButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel('IN A FEW MINUTES'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final minutes in AlertSchedulerService.quickOffsets)
                GlassChip(
                  label: '+${minutes}m',
                  isSelected: false,
                  onTap: () => _scheduleAt(
                    DateTime.now().add(Duration(minutes: minutes)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          const SectionLabel('AT A SET TIME'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: GlassInput(
                  controller: _timeController,
                  placeholder: '11:20',
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                ),
              ),
              const SizedBox(width: 8),
              GlassButton(
                label: 'Schedule',
                isPrimary: true,
                icon: const Icon(Icons.check, size: 14),
                onPressed: _scheduleTypedTime,
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 6),
            Text(
              _error!,
              style: OutfitStyle.get(fontSize: 11, color: colors.roseDanger),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'Times already past today roll to tomorrow. A schedule that comes '
            'due while the app is closed is dropped rather than fired late.',
            style: OutfitStyle.get(fontSize: 10.5, color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// Parses "11:20", "1120", "11 20" or "8:5" into today's [DateTime], or null.
///
/// Public and pure so the sheet and its tests share one parser: the operator
/// types whatever the run sheet says, and a bare "1120" is the common case on
/// a numeric keypad.
DateTime? parseAlertClockTime(String raw, {DateTime? now}) {
  final base = now ?? DateTime.now();
  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty || digits.length > 4) return null;

  int hour;
  int minute;
  if (digits.length <= 2) {
    hour = int.parse(digits);
    minute = 0;
  } else if (digits.length == 3) {
    hour = int.parse(digits.substring(0, 1));
    minute = int.parse(digits.substring(1));
  } else {
    hour = int.parse(digits.substring(0, 2));
    minute = int.parse(digits.substring(2));
  }
  if (hour > 23 || minute > 59) return null;
  return DateTime(base.year, base.month, base.day, hour, minute);
}

/// Pending schedules: what is coming, how long until it fires, and a way out.
class ScheduledAlertsStrip extends StatefulWidget {
  const ScheduledAlertsStrip({super.key});

  @override
  State<ScheduledAlertsStrip> createState() => _ScheduledAlertsStripState();
}

class _ScheduledAlertsStripState extends State<ScheduledAlertsStrip> {
  final AlertSchedulerService _scheduler = AlertSchedulerService.instance;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _scheduler.addListener(_onChanged);
    _syncTicker();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _scheduler.removeListener(_onChanged);
    super.dispose();
  }

  /// One-second tick only while something is actually scheduled. A periodic
  /// timer for the whole session woke the isolate 3,600 times an hour with an
  /// empty queue.
  void _syncTicker() {
    final hasPending = _scheduler.pending.isNotEmpty;
    if (!hasPending) {
      _ticker?.cancel();
      _ticker = null;
      return;
    }
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_scheduler.pending.isEmpty) {
        _ticker?.cancel();
        _ticker = null;
        return;
      }
      setState(() {});
    });
  }

  void _onChanged() {
    if (!mounted) return;
    _syncTicker();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final pending = _scheduler.pending;
    if (pending.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.goldPrimary.withAlpha(context.isDark ? 22 : 16),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.goldPrimary.withAlpha(90)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.schedule_rounded, size: 12, color: colors.goldPrimary),
              const SizedBox(width: 6),
              Expanded(
                child: SectionLabel(
                  'SCHEDULED (${pending.length})',
                  fontSize: 9.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final scheduled in pending) _buildRow(context, scheduled),
        ],
      ),
    );
  }

  Widget _buildRow(BuildContext context, ScheduledAlert scheduled) {
    final colors = context.colors;
    final remaining = _scheduler.timeUntil(scheduled);
    final label = remaining.isNegative
        ? 'now'
        : remaining.inHours >= 1
        ? '${remaining.inHours}h ${remaining.inMinutes.remainder(60)}m'
        : remaining.inMinutes >= 1
        ? '${remaining.inMinutes}m'
        : '${remaining.inSeconds}s';

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(
            AlertItem.iconForName(scheduled.alert.iconName),
            size: 12,
            color: AlertItem.colorForStyle(scheduled.alert.style),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              scheduled.alert.text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: OutfitStyle.get(fontSize: 11, color: colors.textPrimary),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: OutfitStyle.get(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: colors.goldPrimary,
            ),
          ),
          const SizedBox(width: 4),
          Tooltip(
            message: 'Cancel this schedule',
            child: InkWell(
              onTap: () => _scheduler.cancel(scheduled.id),
              borderRadius: BorderRadius.circular(5),
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Icon(
                  Icons.close_rounded,
                  size: 12,
                  color: colors.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
