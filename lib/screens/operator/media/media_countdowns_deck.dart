import 'dart:async';
import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../widgets/countdown_editor_modal.dart';
import '../../../widgets/glass_widgets.dart';
import '../sidebar_schedule_tray.dart';
import 'countdown_preset_card.dart';
import 'live_countdown_transport_strip.dart';

/// Studio countdown deck: preset library, live transport control & countdown editor.
class MediaCountdownsDeck extends StatefulWidget {
  const MediaCountdownsDeck({super.key});

  @override
  State<MediaCountdownsDeck> createState() => _MediaCountdownsDeckState();
}

class _MediaCountdownsDeckState extends State<MediaCountdownsDeck> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  Timer? _liveTicker;

  final List<CountdownItem> _presets = [
    CountdownItem(
      id: 'pre_service_8am',
      title: 'Sunday Morning Service',
      subtitle: 'Service Begins In',
      totalSeconds: 300,
      targetTime: '08:00 AM',
      style: 'glow',
      endMessage: 'Welcome to Mcfan Outreach!',
    ),
    CountdownItem(
      id: 'debate_session_3m',
      title: 'Mcfan Outreach Debate',
      subtitle: 'Timed Presentation / Debate',
      totalSeconds: 180,
      style: 'ring',
      endMessage: "Time's Up! Next Speaker",
      countUpWhenFinished: true,
    ),
    CountdownItem(
      id: 'welcome_10m',
      title: 'Mcfan Outreach Welcome',
      subtitle: 'Starting In',
      totalSeconds: 600,
      style: 'ring',
      endMessage: 'Welcome to Grace Family',
    ),
    CountdownItem(
      id: 'prelude_15m',
      title: 'Mcfan Outreach Prelude',
      subtitle: 'Sunday Service Starting In',
      totalSeconds: 900,
      style: 'ring',
      endMessage: 'Let Us Worship',
    ),
    CountdownItem(
      id: 'sermon_30m',
      title: 'The Living Word',
      subtitle: 'Sermon Message Timer',
      totalSeconds: 1800,
      style: 'glow',
      endMessage: 'Glory to God',
    ),
    CountdownItem(
      id: 'giving_1m',
      title: 'Tithes & Offerings',
      subtitle: 'Giving With Joy',
      totalSeconds: 60,
      style: 'minimal',
      endMessage: 'God Bless You',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _displaySync.addListener(_onSyncChange);
    _checkLiveTicker();
  }

  void _onSyncChange() {
    if (mounted) {
      _checkLiveTicker();
      setState(() {});
    }
  }

  void _checkLiveTicker() {
    final active = _displaySync.state.activeCountdown;
    if (active != null && active.isRunning && _displaySync.state.isLive) {
      _liveTicker ??= Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _liveTicker?.cancel();
      _liveTicker = null;
    }
  }

  @override
  void dispose() {
    _displaySync.removeListener(_onSyncChange);
    _liveTicker?.cancel();
    super.dispose();
  }

  void _broadcastCountdown(CountdownItem item, {bool autoStart = true}) {
    int totalSec = item.totalSeconds;
    if (item.targetTime != null) {
      try {
        final parts = item.targetTime!.split(':');
        if (parts.length >= 2) {
          final hour = int.parse(parts[0].trim());
          final minPart = parts[1].trim().split(' ')[0];
          final minute = int.parse(minPart);
          final isPm = item.targetTime!.toUpperCase().contains('PM');
          final isAm = item.targetTime!.toUpperCase().contains('AM');
          int actualHour = hour;
          if (isPm && actualHour < 12) actualHour += 12;
          if (isAm && actualHour == 12) actualHour = 0;
          totalSec = CountdownItem.secondsUntilTime(actualHour, minute);
        }
      } catch (_) {}
    }

    final remaining = totalSec;
    final targetEpoch = autoStart
        ? DateTime.now().millisecondsSinceEpoch + (remaining * 1000)
        : 0;

    final readyItem = item.copyWith(
      totalSeconds: totalSec,
      remainingSeconds: remaining,
      isRunning: autoStart,
      targetEpochMs: targetEpoch,
    );

    _displaySync.setLiveCountdown(readyItem);
    GlassSnackbar.show(
      context,
      type: SnackType.success,
      title: 'Countdown Broadcast',
      message:
          'Broadcasting "${item.title}" live (${totalSec ~/ 60}m ${totalSec % 60}s).',
    );
  }

  Future<void> _openCountdownEditor({CountdownItem? initial}) async {
    await CountdownEditorModal.show(
      context,
      initial: initial,
      onSaveAndBroadcast: (item) => _broadcastCountdown(item, autoStart: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _displaySync.state;
    final activeCd = state.activeCountdown;
    final isCdLive =
        state.isLive &&
        !state.isClear &&
        state.contentType == ContentType.countdown &&
        activeCd != null;

    final remainingSec = activeCd?.calculateRemainingSeconds() ?? 0;
    final isRunning = activeCd?.isRunning ?? false;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Live Countdown Status & Master Transport Strip
          if (isCdLive) ...[
            LiveCountdownTransportStrip(
              activeCd: activeCd,
              isRunning: isRunning,
              remainingSec: remainingSec,
              displaySync: _displaySync,
            ),
            const SizedBox(height: 16),
          ],

          // 2. Preset Library Section Header
          const SectionLabel('SERVICE COUNTDOWN PRESETS'),
          const SizedBox(height: 10),

          // 3. Presets Grid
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
              final isCurrent = isCdLive && activeCd.id == preset.id;

              final card = CountdownPresetCard(
                preset: preset,
                isCurrent: isCurrent,
                onTap: () => _broadcastCountdown(preset, autoStart: true),
                onEdit: () => _openCountdownEditor(initial: preset),
              );

              return Draggable<CountdownItem>(
                data: preset,
                feedback: ScheduleDragFeedback(
                  icon: Icons.timer_outlined,
                  title: preset.title,
                  color: const Color(0xFFA855F7),
                ),
                childWhenDragging: Opacity(opacity: 0.4, child: card),
                child: card,
              );
            },
          ),
        ],
      ),
    );
  }
}
