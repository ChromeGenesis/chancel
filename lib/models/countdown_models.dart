/// Countdown-related data models (CountdownItem, OverlayTimer, options).
library;

import 'package:flutter/material.dart';

/// Upper bound on any countdown length (24 h). The single clamp behind every
/// ±nudge, so the full-screen timer and the corner overlay cannot drift apart.
const int kMaxCountdownSeconds = 86400;

/// Seconds left on a wall-clock timer, or [fallback] when the timer is not
/// running (or has no target). SSOT for the `targetEpochMs - now` maths that
/// [CountdownItem] and [OverlayTimer] both need — the two used to carry
/// identical copies of this formula.
int liveRemainingSeconds({
  required bool isRunning,
  required int targetEpochMs,
  required int fallback,
  int? nowMs,
}) {
  if (!isRunning || targetEpochMs <= 0) return fallback;
  final diffMs =
      targetEpochMs - (nowMs ?? DateTime.now().millisecondsSinceEpoch);
  return (diffMs / 1000).ceil();
}

/// The epoch a countdown holding [remainingSeconds] must target to keep
/// ticking. SSOT for the `now + remaining` conversion every start/resume/nudge
/// path needs.
int countdownTargetEpochMs({required int remainingSeconds, int? nowMs}) =>
    (nowMs ?? DateTime.now().millisecondsSinceEpoch) + remainingSeconds * 1000;

/// The three numbers every pause/resume/nudge path reads and writes: whether
/// the clock runs, the remainder it holds while paused, and the target that
/// only means anything while running.
typedef CountdownTransport = ({
  bool isRunning,
  int remainingSeconds,
  int targetEpochMs,
});

/// A countdown whose clock can be running — the read-only surface a live
/// readout needs, nothing more.
///
/// Implemented by both [CountdownItem] (the full-screen timer) and
/// [OverlayTimer] (the corner one) so a single renderer/ticker can drive
/// either, instead of every surface growing its own copy of the same
/// "is it running, has the digits changed, is it finished" loop.
abstract interface class LiveCountdown {
  /// Identifies *which* countdown is displayed; a change means a different
  /// clock, not a different value of the same one.
  String get id;
  int get totalSeconds;

  /// The remainder held while paused.
  int get remainingSeconds;
  bool get isRunning;

  /// Target epoch while running; 0 while paused.
  int get targetEpochMs;

  /// Whether the readout keeps counting past zero instead of stopping.
  bool get countUpWhenFinished;

  /// Seconds left now, or the held remainder while paused. [nowMs] is the test
  /// seam for injecting a clock.
  int calculateRemainingSeconds({int? nowMs});
}

/// Pause ⇄ resume, shared by [CountdownItem] and [OverlayTimer].
///
/// Both carry the same [CountdownTransport] triple and both used to
/// re-implement the same two branches; keeping it here means pausing can never
/// work one way for the slide and another way for the corner.
/// Pausing freezes the live remainder and drops the target, so a later resume
/// re-arms from that remainder instead of resurrecting the old deadline.
CountdownTransport toggledCountdownTransport({
  required bool isRunning,
  required int remainingSeconds,
  required int targetEpochMs,
  int? nowMs,
}) {
  final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
  if (!isRunning) {
    return (
      isRunning: true,
      remainingSeconds: remainingSeconds,
      targetEpochMs: countdownTargetEpochMs(
        remainingSeconds: remainingSeconds,
        nowMs: now,
      ),
    );
  }
  return (
    isRunning: false,
    remainingSeconds: liveRemainingSeconds(
      isRunning: true,
      targetEpochMs: targetEpochMs,
      fallback: remainingSeconds,
      nowMs: now,
    ),
    targetEpochMs: 0,
  );
}

/// ±[deltaSeconds] on a running or paused countdown, shared by
/// [CountdownItem] and [OverlayTimer].
///
/// A running clock is nudged from its *live* remainder and re-armed; a paused
/// one just moves its held value. Clamped to `0 … `[kMaxCountdownSeconds].
({int remainingSeconds, int targetEpochMs}) nudgedCountdownTransport({
  required bool isRunning,
  required int remainingSeconds,
  required int targetEpochMs,
  required int deltaSeconds,
  int? nowMs,
}) {
  final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
  final held = isRunning
      ? liveRemainingSeconds(
          isRunning: true,
          targetEpochMs: targetEpochMs,
          fallback: remainingSeconds,
          nowMs: now,
        )
      : remainingSeconds;
  final next = (held + deltaSeconds).clamp(0, kMaxCountdownSeconds);
  return (
    remainingSeconds: next,
    targetEpochMs: isRunning
        ? countdownTargetEpochMs(remainingSeconds: next, nowMs: now)
        : 0,
  );
}

/// Back-to-the-start transport, shared by [CountdownItem] (the full-screen
/// timer) and [OverlayTimer] (the corner one).
///
/// Held *paused* on purpose: a reset is the "put it back" gesture an operator
/// makes right before restarting, and a clock that leapt straight back into
/// counting would give them no chance to check the length they just restored.
CountdownTransport resetCountdownTransport({required int totalSeconds}) =>
    (isRunning: false, remainingSeconds: totalSeconds, targetEpochMs: 0);

class CountdownItem implements LiveCountdown {
  @override
  final String id;
  final String title;
  final String subtitle;
  @override
  final int totalSeconds;
  @override
  final int remainingSeconds;
  @override
  final bool isRunning;
  final String style;
  final String endMessage;
  @override
  final bool countUpWhenFinished;
  @override
  final int targetEpochMs;

  final String? targetTime; // e.g. "08:00 AM" or "20:00"

  CountdownItem({
    required this.id,
    required this.title,
    this.subtitle = 'Service Starting Soon',
    required this.totalSeconds,
    int? remainingSeconds,
    this.isRunning = false,
    this.style = 'glow',
    this.endMessage = 'Welcome to Sanctuary',
    this.countUpWhenFinished = true,
    this.targetEpochMs = 0,
    this.targetTime,
  }) : remainingSeconds = remainingSeconds ?? totalSeconds;

  /// Calculate seconds remaining from [now] until the next occurrence of [hour]:[minute].
  static int secondsUntilTime(int hour, int minute, {DateTime? from}) {
    final now = from ?? DateTime.now();
    var target = DateTime(now.year, now.month, now.day, hour, minute);
    if (target.isBefore(now)) {
      target = target.add(const Duration(days: 1));
    }
    return target.difference(now).inSeconds;
  }

  @override
  int calculateRemainingSeconds({int? nowMs}) => liveRemainingSeconds(
    isRunning: isRunning,
    targetEpochMs: targetEpochMs,
    fallback: remainingSeconds,
    nowMs: nowMs,
  );

  CountdownItem copyWith({
    String? id,
    String? title,
    String? subtitle,
    int? totalSeconds,
    int? remainingSeconds,
    bool? isRunning,
    String? style,
    String? endMessage,
    bool? countUpWhenFinished,
    int? targetEpochMs,
    String? targetTime,
    bool clearTargetTime = false,
  }) {
    return CountdownItem(
      id: id ?? this.id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      totalSeconds: totalSeconds ?? this.totalSeconds,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      isRunning: isRunning ?? this.isRunning,
      style: style ?? this.style,
      endMessage: endMessage ?? this.endMessage,
      countUpWhenFinished: countUpWhenFinished ?? this.countUpWhenFinished,
      targetEpochMs: targetEpochMs ?? this.targetEpochMs,
      targetTime: clearTargetTime ? null : (targetTime ?? this.targetTime),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'subtitle': subtitle,
    'totalSeconds': totalSeconds,
    'remainingSeconds': remainingSeconds,
    'isRunning': isRunning,
    'style': style,
    'endMessage': endMessage,
    'countUpWhenFinished': countUpWhenFinished,
    'targetEpochMs': targetEpochMs,
    if (targetTime != null) 'targetTime': targetTime,
  };

  factory CountdownItem.fromJson(Map<String, dynamic> json) => CountdownItem(
    id: json['id'] ?? '',
    title: json['title'] ?? 'Pre-Service Countdown',
    subtitle: json['subtitle'] ?? 'Service Starting Soon',
    totalSeconds: json['totalSeconds'] ?? 300,
    remainingSeconds: json['remainingSeconds'] ?? 300,
    isRunning: json['isRunning'] ?? false,
    style: json['style'] ?? 'glow',
    endMessage: json['endMessage'] ?? 'Welcome to Sanctuary',
    countUpWhenFinished: json['countUpWhenFinished'] ?? true,
    targetEpochMs: json['targetEpochMs'] ?? 0,
    targetTime: json['targetTime'] as String?,
  );

  static const List<CountdownStyleOption> defaultStyles = [
    CountdownStyleOption(
      id: 'ring',
      title: 'Circular Ring',
      description: 'Circular gauge (Debates & Timers)',
      icon: Icons.timelapse_outlined,
    ),
    CountdownStyleOption(
      id: 'glow',
      title: 'Linear Glow',
      description: 'Horizontal neon bar (Broadcast)',
      icon: Icons.linear_scale,
    ),
    CountdownStyleOption(
      id: 'sanctuary',
      title: 'Linear Royal',
      description: 'Serif gradient bar (Church)',
      icon: Icons.church_outlined,
    ),
    CountdownStyleOption(
      id: 'minimal',
      title: 'Minimal Clean',
      description: 'Text-only timer display',
      icon: Icons.hourglass_empty_outlined,
    ),
  ];
}

class CountdownStyleOption {
  final String id;
  final String title;
  final String description;
  final IconData icon;

  const CountdownStyleOption({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
  });
}

/// Where an overlay timer docks on the projected screen.
///
/// Corners only, and deliberately so: the overlay must never land over the
/// middle band of the slide, which is where scripture text, song lyrics and
/// the countdown ring live. Every corner is also outside the projector's
/// 56/40 px content padding, so the overlay is painted over empty margin
/// instead of displacing anything.
enum OverlayCorner {
  topRight('top_right', 'Top Right'),
  topLeft('top_left', 'Top Left'),
  bottomLeft('bottom_left', 'Bottom Left'),
  bottomRight('bottom_right', 'Bottom Right');

  final String id;
  final String label;
  const OverlayCorner(this.id, this.label);

  OverlayCorner get next =>
      OverlayCorner.values[(index + 1) % OverlayCorner.values.length];

  /// Bottom corners share pixels with the live alert lower-third, so the
  /// projector lifts the overlay by the ticker height when one is on air.
  bool get isBottom => this == bottomLeft || this == bottomRight;

  static OverlayCorner fromString(String? val) {
    switch (val) {
      case 'top_left':
        return OverlayCorner.topLeft;
      case 'bottom_left':
        return OverlayCorner.bottomLeft;
      case 'bottom_right':
        return OverlayCorner.bottomRight;
      case 'top_right':
      default:
        return OverlayCorner.topRight;
    }
  }
}

/// Visual treatment of the overlay timer.
///
/// `scrim` is the default: a translucent dark panel behind the digits so they
/// stay legible over a full-bleed photo or a light lyric slide. `minimal`
/// drops the panel and keeps only the digits with their outline shadow, for
/// operators who want the timer to read as part of the slide.
enum OverlayTimerStyle {
  scrim('scrim', 'Scrim Panel', Icons.blur_on_outlined),
  minimal('minimal', 'Digits Only', Icons.text_fields);

  final String id;
  final String label;
  final IconData icon;
  const OverlayTimerStyle(this.id, this.label, this.icon);

  static OverlayTimerStyle fromString(String? val) {
    switch (val) {
      case 'minimal':
        return OverlayTimerStyle.minimal;
      case 'scrim':
      default:
        return OverlayTimerStyle.scrim;
    }
  }
}

/// A countdown that runs *over* whatever is on air instead of replacing it.
///
/// Two scopes, one model:
///  * **Persistent / global** — [boundContentKey] is empty. The timer keeps
///    running across arbitrary content transitions (verse → verse → song …)
///    because it rides outside the content slot in [DisplayState].
///  * **Item-specific** — [boundContentKey] holds the content key of one
///    scripture, slide, photo or video. The timer is dropped the moment the
///    projector moves to a different item, so it can never outlive the slide
///    it was started for.
class OverlayTimer implements LiveCountdown {
  @override
  final String id;
  final String title;
  @override
  final int totalSeconds;
  @override
  final int remainingSeconds;
  @override
  final bool isRunning;
  @override
  final int targetEpochMs;
  final OverlayCorner corner;
  final OverlayTimerStyle style;
  @override
  final bool countUpWhenFinished;

  /// Content key this timer is bound to (see [DisplayState.contentKey]).
  /// Empty string = global/persistent.
  final String boundContentKey;

  const OverlayTimer({
    required this.id,
    required this.title,
    required this.totalSeconds,
    int? remainingSeconds,
    this.isRunning = false,
    this.targetEpochMs = 0,
    this.corner = OverlayCorner.topRight,
    this.style = OverlayTimerStyle.scrim,
    this.countUpWhenFinished = true,
    this.boundContentKey = '',
  }) : remainingSeconds = remainingSeconds ?? totalSeconds;

  bool get isGlobal => boundContentKey.isEmpty;
  bool get isItemBound => boundContentKey.isNotEmpty;

  /// Seconds left, or the held [remainingSeconds] while paused.
  ///
  /// [nowMs] is a test seam: the projector's own ticker injects its clock so
  /// the countdown can be asserted on without waiting real seconds out.
  @override
  int calculateRemainingSeconds({int? nowMs}) => liveRemainingSeconds(
    isRunning: isRunning,
    targetEpochMs: targetEpochMs,
    fallback: remainingSeconds,
    nowMs: nowMs,
  );

  /// Starts this timer from [totalSeconds] right now.
  OverlayTimer startNow() => copyWith(
    isRunning: true,
    remainingSeconds: totalSeconds,
    targetEpochMs: countdownTargetEpochMs(remainingSeconds: totalSeconds),
  );

  /// Promotes a full-screen [CountdownItem] into an overlay without the
  /// caller re-mapping every field.
  factory OverlayTimer.from(CountdownItem item) => OverlayTimer(
    id: item.id,
    title: item.title,
    totalSeconds: item.totalSeconds,
    remainingSeconds: item.remainingSeconds,
    isRunning: item.isRunning,
    targetEpochMs: item.targetEpochMs,
    countUpWhenFinished: item.countUpWhenFinished,
  );

  OverlayTimer copyWith({
    String? id,
    String? title,
    int? totalSeconds,
    int? remainingSeconds,
    bool? isRunning,
    int? targetEpochMs,
    OverlayCorner? corner,
    OverlayTimerStyle? style,
    bool? countUpWhenFinished,
    String? boundContentKey,
  }) {
    return OverlayTimer(
      id: id ?? this.id,
      title: title ?? this.title,
      totalSeconds: totalSeconds ?? this.totalSeconds,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      isRunning: isRunning ?? this.isRunning,
      targetEpochMs: targetEpochMs ?? this.targetEpochMs,
      corner: corner ?? this.corner,
      style: style ?? this.style,
      countUpWhenFinished: countUpWhenFinished ?? this.countUpWhenFinished,
      boundContentKey: boundContentKey ?? this.boundContentKey,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'totalSeconds': totalSeconds,
    'remainingSeconds': remainingSeconds,
    'isRunning': isRunning,
    'targetEpochMs': targetEpochMs,
    'corner': corner.id,
    'style': style.id,
    'countUpWhenFinished': countUpWhenFinished,
    'boundContentKey': boundContentKey,
  };

  factory OverlayTimer.fromJson(Map<String, dynamic> json) => OverlayTimer(
    id: json['id'] ?? '',
    title: json['title'] ?? 'Timer',
    totalSeconds: json['totalSeconds'] ?? 300,
    remainingSeconds: json['remainingSeconds'] ?? 300,
    isRunning: json['isRunning'] ?? false,
    targetEpochMs: json['targetEpochMs'] ?? 0,
    corner: OverlayCorner.fromString(json['corner'] as String?),
    style: OverlayTimerStyle.fromString(json['style'] as String?),
    countUpWhenFinished: json['countUpWhenFinished'] ?? true,
    boundContentKey: json['boundContentKey'] ?? '',
  );
}
