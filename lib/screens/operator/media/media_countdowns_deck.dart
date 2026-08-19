import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/countdown_editor_modal.dart';
import '../../../widgets/glass_widgets.dart';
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
      id: 'pre_service_5m',
      title: 'Mcfan Outreach Sunday Worship',
      subtitle: 'Service Begins In',
      totalSeconds: 300,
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
      id: 'fellowship_10m',
      title: 'Mcfan Outreach Welcome & Fellowship',
      subtitle: 'Gathering In',
      totalSeconds: 600,
      style: 'ring',
      endMessage: 'Welcome to Grace Family',
    ),
    CountdownItem(
      id: 'prelude_15m',
      title: 'Mcfan Outreach Sanctuary Prelude',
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
    final remaining = item.totalSeconds;
    final targetEpoch = autoStart
        ? DateTime.now().millisecondsSinceEpoch + (remaining * 1000)
        : 0;

    final readyItem = item.copyWith(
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
          'Broadcasting "${item.title}" live (${item.totalSeconds ~/ 60}m).',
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
    final colors = context.colors;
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
        crossAxisAlignment: CrossAxisAlignment.start,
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
          Text(
            'SERVICE COUNTDOWN PRESETS',
            style: GoogleFonts.outfit(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
              color: colors.textSecondary,
            ),
          ),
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

              return CountdownPresetCard(
                preset: preset,
                isCurrent: isCurrent,
                onTap: () => _broadcastCountdown(preset, autoStart: true),
                onEdit: () => _openCountdownEditor(initial: preset),
              );
            },
          ),
        ],
      ),
    );
  }
}
