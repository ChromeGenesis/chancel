import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/models.dart';

/// The one-second heartbeat behind every live [LiveCountdown] readout.
///
/// Four behaviours are needed by *every* surface that displays a counting
/// clock, and they are easy to get subtly wrong in each copy:
///
///  * tick only while the timer runs — a paused clock must not wake the
///    isolate once a second for the rest of the service;
///  * stop dead when a non-count-up timer finishes, since the digits can never
///    change again;
///  * rebuild only when the *rendered* value changes, so an idle overlay costs
///    nothing and a running one costs one rebuild per second;
///  * re-arm when the timer is swapped, resumed or re-targeted.
///
/// Three surfaces need exactly that — the full-screen countdown renderer, the
/// corner overlay (which also serves the confidence monitor and the fullscreen
/// preview), and the Service Deck's docked preset card — so it lives here once
/// instead of as three near-identical `State` classes that can drift apart.
///
/// [builder] receives the current remaining seconds — negative once past zero
/// while [LiveCountdown.countUpWhenFinished] is set — so all formatting and
/// styling stays with the caller. [clockMs] is a test seam: production leaves
/// it null and the ticker reads [DateTime.now].
class CountdownTicker extends StatefulWidget {
  final LiveCountdown timer;

  /// Renders the clock for [remainingSeconds]. Called on every rebuild the
  /// ticker schedules, and synchronously on any other rebuild of the subtree.
  final Widget Function(BuildContext context, int remainingSeconds) builder;

  final int Function()? clockMs;

  const CountdownTicker({
    super.key,
    required this.timer,
    required this.builder,
    this.clockMs,
  });

  @override
  State<CountdownTicker> createState() => _CountdownTickerState();
}

class _CountdownTickerState extends State<CountdownTicker> {
  Timer? _ticker;

  /// The value the last rebuild was based on, so a tick that would repaint the
  /// same digits can be skipped. Re-synced in [build] because the parent can
  /// rebuild us for reasons of its own (a nudge, a style change).
  int _lastRendered = 0;

  int _read() =>
      widget.timer.calculateRemainingSeconds(nowMs: widget.clockMs?.call());

  @override
  void initState() {
    super.initState();
    _startTicker();
  }

  @override
  void didUpdateWidget(covariant CountdownTicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.timer;
    final current = widget.timer;
    if (old.id != current.id ||
        old.isRunning != current.isRunning ||
        old.targetEpochMs != current.targetEpochMs) {
      _startTicker();
    }
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = null;
    if (!widget.timer.isRunning) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (!mounted) return;
    // A covered subtree (an inactive tab in the operator console) keeps its
    // timer armed but does no work while it is muted.
    if (!TickerMode.valuesOf(context).enabled) return;

    final remaining = _read();
    if (remaining <= 0 && !widget.timer.countUpWhenFinished) {
      _ticker?.cancel();
      _ticker = null;
    }
    if (remaining != _lastRendered) {
      setState(() => _lastRendered = remaining);
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final remaining = _read();
    _lastRendered = remaining;
    return widget.builder(context, remaining);
  }
}
