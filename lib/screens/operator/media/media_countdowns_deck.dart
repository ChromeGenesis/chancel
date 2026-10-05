import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../widgets/countdown_editor_modal.dart';
import '../../../widgets/glass_widgets.dart';
import '../../../widgets/shared/schedule_drag_feedback.dart';
import 'countdown_preset_card.dart';

/// Studio countdown deck: preset library, live transport control & countdown editor.
///
/// There is deliberately no delivery selector here. Each preset card states its
/// two actions itself — tapping the card replaces the slide, the dock icon
/// starts a corner timer — and the card running a docked timer carries that
/// timer's own controls. An earlier version had a "Full Screen / Overlay / This
/// Item" row whose selected mode silently changed what a card tap did, plus a
/// transport strip inserted above the grid whenever a timer started, which
/// pushed every card down mid-service. Both are gone: nothing in this deck
/// appears from nowhere or restructures the layout while the operator is
/// working.
class MediaCountdownsDeck extends StatefulWidget {
  const MediaCountdownsDeck({super.key});

  @override
  State<MediaCountdownsDeck> createState() => _MediaCountdownsDeckState();
}

class _MediaCountdownsDeckState extends State<MediaCountdownsDeck> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;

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
  }

  void _onSyncChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _displaySync.removeListener(_onSyncChange);
    super.dispose();
  }

  /// Total run time for [item], resolving a wall-clock `targetTime` ("08:00
  /// AM") into seconds from now. SSOT for both delivery paths — the overlay
  /// used to be able to start a preset whose "8 AM target" was silently
  /// ignored because only the full-screen path did this maths.
  int _resolvedTotalSeconds(CountdownItem item) {
    var totalSec = item.totalSeconds;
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
    return totalSec;
  }

  /// Starts [item] as a corner overlay instead of a full-screen countdown.
  ///
  /// The card's dock button always starts a persistent timer. Binding it to
  /// the current item is available from the running card's overflow menu, which
  /// is the point at which the operator actually wants it — mid-service — so it
  /// no longer needs a mode chosen up front in a selector.
  void _startAsOverlay(CountdownItem item) {
    // Only the run time is resolved here: the service arms the clock itself
    // (`autoStart`), so this path must not pre-bake a deadline that the
    // service would then overwrite — one place computes `now + remaining`.
    _displaySync.startOverlayTimer(
      item.copyWith(totalSeconds: _resolvedTotalSeconds(item)),
    );
    // Read the corner back off the live overlay rather than assuming one: the
    // service reuses the previous corner, and this keeps the confirmation
    // honest about where the clock actually landed.
    final corner = _displaySync.state.overlayTimer?.corner.label;
    GlassSnackbar.show(
      context,
      type: SnackType.success,
      title: 'Corner Timer Started',
      message: corner == null
          ? '"${item.title}" is counting down over the live content.'
          : '"${item.title}" is counting down in the $corner corner over '
                'the live content.',
    );
  }

  void _broadcastCountdown(CountdownItem item, {bool autoStart = true}) {
    final totalSec = _resolvedTotalSeconds(item);

    final readyItem = item.copyWith(
      totalSeconds: totalSec,
      remainingSeconds: totalSec,
      isRunning: autoStart,
      targetEpochMs: autoStart
          ? countdownTargetEpochMs(remainingSeconds: totalSec)
          : 0,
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
      // The editor's broadcast button replaces the slide, matching a card tap.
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

    final overlay = state.overlayTimer;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Preset Library Section Header — the deck's only fixed chrome, so
          //    the grid never moves when a timer starts or stops.
          const SectionLabel('SERVICE COUNTDOWN PRESETS'),
          const SizedBox(height: 10),

          // 2. Presets Grid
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
              // Lit for whichever way this preset is on air — full-screen or
              // as the corner overlay.
              final isCurrent =
                  (isCdLive && activeCd.id == preset.id) ||
                  (overlay != null && overlay.id == preset.id);

              final card = CountdownPresetCard(
                preset: preset,
                isCurrent: isCurrent,
                // A card tap always replaces the slide; the dock icon beside it
                // is the corner timer. Two named actions, no mode to remember.
                onTap: () => _broadcastCountdown(preset, autoStart: true),
                onEdit: () => _openCountdownEditor(initial: preset),
                onDock: () => _startAsOverlay(preset),
                isDocked: overlay != null && overlay.id == preset.id,
                overlay: overlay != null && overlay.id == preset.id
                    ? overlay
                    : null,
                displaySync: _displaySync,
              );

              return Draggable<CountdownItem>(
                data: preset,
                dragAnchorStrategy: ScheduleDragFeedback.anchorBelowPointer,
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
