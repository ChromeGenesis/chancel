import 'dart:async';

import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// The run-sheet's live clock: what time it is, and what time the service is on
/// course to finish.
///
/// The finish estimate is recomputed from the *remaining* planned minutes on
/// every tick, so ticking a cue off shortens it immediately — that is the whole
/// point of the readout (it answers "are we running late?" at a glance), and it
/// is why the remaining minutes arrive as a plain number rather than a plan.
///
/// The ticker lives here rather than in the view so a second passing repaints a
/// 40-character clock instead of the whole run-sheet and inspector.
class ServiceRunClock extends StatefulWidget {
  /// Planned minutes still ahead — [ServicePlan.remainingDurationMinutes].
  final int remainingMinutes;

  /// Test seam: production leaves this null and the clock reads the wall.
  final DateTime Function()? clock;

  const ServiceRunClock({
    super.key,
    required this.remainingMinutes,
    this.clock,
  });

  @override
  State<ServiceRunClock> createState() => ServiceRunClockState();
}

class ServiceRunClockState extends State<ServiceRunClock> {
  Timer? _ticker;
  late DateTime _now = widget.clock?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _tick() {
    if (!mounted) return;
    // A covered subtree (an inactive tab in the operator console) keeps its
    // timer armed but does no work while it is muted.
    if (!TickerMode.valuesOf(context).enabled) return;

    final now = widget.clock?.call() ?? DateTime.now();
    // The readout is minute resolution, so 59 of every 60 ticks would repaint
    // identical text — the ticker stays cheap and only the minute roll rebuilds.
    if (now.hour == _now.hour && now.minute == _now.minute) return;
    setState(() => _now = now);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.schedule_rounded, size: 13, color: colors.primary),
        const SizedBox(width: 5),
        Text(
          formatClockHm(_now),
          style: OutfitStyle.get(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: colors.foreground,
          ),
        ),
        const SizedBox(width: 10),
        Container(width: 1, height: 12, color: colors.border.withAlpha(60)),
        const SizedBox(width: 10),
        Icon(Icons.flag_outlined, size: 13, color: colors.goldPrimary),
        const SizedBox(width: 5),
        Text(
          'Ends ~${formatProjectedFinish(_now, widget.remainingMinutes)}',
          style: OutfitStyle.get(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: colors.textSecondary,
          ),
        ),
      ],
    );
  }
}
