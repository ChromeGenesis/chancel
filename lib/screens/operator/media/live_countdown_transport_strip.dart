import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// Top control strip showing live countdown state, ticking time digits, and transport buttons.
class LiveCountdownTransportStrip extends StatefulWidget {
  final CountdownItem activeCd;
  final bool isRunning;
  final int remainingSec;
  final DisplaySyncService displaySync;

  const LiveCountdownTransportStrip({
    super.key,
    required this.activeCd,
    required this.isRunning,
    required this.remainingSec,
    required this.displaySync,
  });

  @override
  State<LiveCountdownTransportStrip> createState() =>
      _LiveCountdownTransportStripState();
}

class _LiveCountdownTransportStripState
    extends State<LiveCountdownTransportStrip> {
  int _adjustMinutes = 1;
  int _adjustSeconds = 30;

  late final TextEditingController _minController;
  late final TextEditingController _secController;
  late final FocusNode _minFocus;
  late final FocusNode _secFocus;

  @override
  void initState() {
    super.initState();
    _minController = TextEditingController(text: _adjustMinutes.toString());
    _secController = TextEditingController(text: _adjustSeconds.toString());
    _minFocus = FocusNode()
      ..addListener(() {
        if (!_minFocus.hasFocus) _commitMinutes(_minController.text);
      });
    _secFocus = FocusNode()
      ..addListener(() {
        if (!_secFocus.hasFocus) _commitSeconds(_secController.text);
      });
  }

  @override
  void dispose() {
    _minController.dispose();
    _secController.dispose();
    _minFocus.dispose();
    _secFocus.dispose();
    super.dispose();
  }

  void _commitMinutes(String raw) {
    final parsed = int.tryParse(raw);
    final clamped = (parsed ?? _adjustMinutes).clamp(1, 60);
    setState(() => _adjustMinutes = clamped);
    _minController.text = clamped.toString();
  }

  void _commitSeconds(String raw) {
    final parsed = int.tryParse(raw);
    final clamped = (parsed ?? _adjustSeconds).clamp(1, 59);
    setState(() => _adjustSeconds = clamped);
    _secController.text = clamped.toString();
  }

  Widget _buildQuickAdjustChip({
    required BuildContext context,
    required String label,
    required VoidCallback onTap,
    bool isPositive = true,
  }) {
    final colors = context.colors;
    final isDark = context.isDark;
    final color = isPositive ? colors.goldPrimary : colors.roseDanger;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: color.withAlpha(isDark ? 40 : 50),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withAlpha(100), width: 1.2),
        ),
        child: Text(
          label,
          style: FiraCodeStyle.get(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ),
    );
  }

  Widget _buildInlineUnitStepper({
    required BuildContext context,
    required String label,
    required int value,
    required TextEditingController controller,
    required FocusNode focusNode,
    required String Function(String) onCommit,
    required VoidCallback onAdd,
    required VoidCallback onSub,
  }) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: colors.surface.withAlpha(isDark ? 200 : 230),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.border.withAlpha(100), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(isDark ? 40 : 15),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Sub button (-)
            Tooltip(
              message: 'Subtract $value$label',
              child: Material(
                color: colors.roseDanger.withAlpha(isDark ? 45 : 30),
                child: InkWell(
                  onTap: onSub,
                  splashColor: colors.roseDanger.withAlpha(60),
                  highlightColor: colors.roseDanger.withAlpha(40),
                  child: SizedBox(
                    width: 32,
                    height: 36,
                    child: Icon(
                      Icons.remove_rounded,
                      size: 15,
                      color: colors.roseDanger,
                    ),
                  ),
                ),
              ),
            ),

            // Divider
            Container(width: 1, height: 36, color: colors.border.withAlpha(80)),

            // Mini entry — tap to type a value directly
            SizedBox(
              width: 52,
              height: 36,
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    SizedBox(
                      width: 30,
                      child: TextField(
                        controller: controller,
                        focusNode: focusNode,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        maxLength: 2,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        onSubmitted: (v) {
                          onCommit(v);
                          focusNode.unfocus();
                        },
                        onTap: () => controller.selection = TextSelection(
                          baseOffset: 0,
                          extentOffset: controller.text.length,
                        ),
                        style: FiraCodeStyle.get(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: colors.textPrimary,
                        ),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          counterText: '',
                        ),
                        cursorColor: colors.primary,
                        cursorWidth: 1.5,
                      ),
                    ),
                    Text(
                      label,
                      style: OutfitStyle.get(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: colors.goldPrimary,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Divider
            Container(width: 1, height: 36, color: colors.border.withAlpha(80)),

            // Add button (+)
            Tooltip(
              message: 'Add $value$label',
              child: Material(
                color: colors.goldPrimary.withAlpha(isDark ? 45 : 30),
                child: InkWell(
                  onTap: onAdd,
                  splashColor: colors.goldPrimary.withAlpha(60),
                  highlightColor: colors.goldPrimary.withAlpha(40),
                  child: SizedBox(
                    width: 32,
                    height: 36,
                    child: Icon(
                      Icons.add_rounded,
                      size: 15,
                      color: colors.goldPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final isRunning = widget.isRunning;
    final activeCd = widget.activeCd;
    final remainingSec = widget.remainingSec;
    final displaySync = widget.displaySync;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colors.primary.withAlpha(isDark ? 35 : 45),
            colors.surface.withAlpha(isDark ? 160 : 200),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.primary.withAlpha(120), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: colors.goldGlow,
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Row 1: Status badge + Title & Subtitle + Digital Clock ───────────
          Row(
            children: [
              LiveBadge(
                label: isRunning ? 'LIVE ON AIR' : 'PAUSED',
                color: isRunning ? colors.live : colors.goldPrimary,
                fontSize: 10,
                showDot: true,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                borderRadius: 5,
                margin: EdgeInsets.zero,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      activeCd.title,
                      style: OutfitStyle.get(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      activeCd.subtitle,
                      style: OutfitStyle.get(
                        fontSize: 10.5,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              // Time Digits — self-ticking widget so the deck's whole tree
              // doesn't rebuild 4×/s to move these.
              _CountdownDigits(
                activeCd: activeCd,
                initialRemainingSec: remainingSec,
              ),
            ],
          ),
          const SizedBox(height: 10),

          // ── Row 2: Transport & Inline Multi-Unit Controls ───────────────────
          Row(
            children: [
              // Play/Pause button
              ElevatedButton.icon(
                icon: Icon(
                  isRunning ? Icons.pause : Icons.play_arrow,
                  size: 15,
                ),
                label: Text(isRunning ? 'Pause' : 'Start'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isRunning
                      ? colors.surfaceVariant
                      : colors.primary,
                  foregroundColor: isRunning
                      ? colors.textPrimary
                      : colors.liveBadgeText,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: displaySync.toggleCountdownPlay,
              ),
              const SizedBox(width: 6),

              // Reset button
              OutlinedButton.icon(
                icon: const Icon(Icons.restart_alt, size: 14),
                label: const Text('Reset'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.textSecondary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 7,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: displaySync.resetCountdown,
              ),
              const SizedBox(width: 8),

              // Subtle divider
              Container(
                height: 20,
                width: 1,
                color: colors.border.withAlpha(40),
              ),
              const SizedBox(width: 8),

              // Minutes Stepper (- / +)
              _buildInlineUnitStepper(
                context: context,
                label: 'm',
                value: _adjustMinutes,
                controller: _minController,
                focusNode: _minFocus,
                onCommit: (v) {
                  _commitMinutes(v);
                  return v;
                },
                onSub: () =>
                    displaySync.adjustCountdownSeconds(-_adjustMinutes * 60),
                onAdd: () =>
                    displaySync.adjustCountdownSeconds(_adjustMinutes * 60),
              ),
              const SizedBox(width: 6),

              // Seconds Stepper (- / +)
              _buildInlineUnitStepper(
                context: context,
                label: 's',
                value: _adjustSeconds,
                controller: _secController,
                focusNode: _secFocus,
                onCommit: (v) {
                  _commitSeconds(v);
                  return v;
                },
                onSub: () =>
                    displaySync.adjustCountdownSeconds(-_adjustSeconds),
                onAdd: () => displaySync.adjustCountdownSeconds(_adjustSeconds),
              ),
              const SizedBox(width: 8),

              // Quick Presets
              _buildQuickAdjustChip(
                context: context,
                label: '-5m',
                isPositive: false,
                onTap: () => displaySync.adjustCountdownSeconds(-300),
              ),
              const SizedBox(width: 4),
              _buildQuickAdjustChip(
                context: context,
                label: '+1m',
                isPositive: true,
                onTap: () => displaySync.adjustCountdownSeconds(60),
              ),
              const SizedBox(width: 4),
              _buildQuickAdjustChip(
                context: context,
                label: '+5m',
                isPositive: true,
                onTap: () => displaySync.adjustCountdownSeconds(300),
              ),
              const Spacer(),

              // End / Show Logo
              OutlinedButton.icon(
                icon: Icon(
                  Icons.stop_circle_outlined,
                  size: 14,
                  color: colors.roseDanger,
                ),
                label: Text(
                  'End Countdown',
                  style: OutfitStyle.get(
                    color: colors.roseDanger,
                    fontSize: 12,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: colors.roseDanger.withAlpha(120)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: displaySync.showLogo,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The ticking time digits as a standalone widget. The deck used to run a
/// 250 ms timer that setStated its whole tree (6 Draggable cards + transport
/// strip) while this strip was on screen — even hidden behind an IndexedStack
/// tab. This widget ticks at 1 s, rebuilds only when the remaining seconds
/// actually change, skips ticks while a TickerMode disables it, and stops
/// entirely once a non-count-up countdown finishes.
class _CountdownDigits extends StatefulWidget {
  final CountdownItem activeCd;
  final int initialRemainingSec;

  const _CountdownDigits({
    required this.activeCd,
    required this.initialRemainingSec,
  });

  @override
  State<_CountdownDigits> createState() => _CountdownDigitsState();
}

class _CountdownDigitsState extends State<_CountdownDigits> {
  Timer? _ticker;
  int _lastRemaining = 0;

  @override
  void initState() {
    super.initState();
    _lastRemaining = widget.initialRemainingSec;
    _startTicker();
  }

  @override
  void didUpdateWidget(covariant _CountdownDigits oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeCd.isRunning != widget.activeCd.isRunning ||
        oldWidget.activeCd.targetEpochMs != widget.activeCd.targetEpochMs) {
      _startTicker();
    }
  }

  void _startTicker() {
    _ticker?.cancel();
    if (widget.activeCd.isRunning) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    }
  }

  void _tick() {
    if (!mounted || !TickerMode.valuesOf(context).enabled) return;
    final cd = widget.activeCd;
    final remaining = cd.calculateRemainingSeconds();
    if (remaining <= 0 && !cd.countUpWhenFinished) {
      _ticker?.cancel();
    }
    if (remaining != _lastRemaining) {
      setState(() => _lastRemaining = remaining);
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final remaining = widget.activeCd.calculateRemainingSeconds();
    _lastRemaining = remaining;
    final colors = context.colors;

    return Text(
      formatDurationMs(remaining.abs() * 1000),
      style: OutfitStyle.get(
        fontSize: 26,
        fontWeight: FontWeight.w900,
        color: remaining < 0 ? colors.roseDanger : colors.primary,
        letterSpacing: 1.5,
      ),
    );
  }
}
