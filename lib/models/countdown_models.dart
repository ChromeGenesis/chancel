/// Countdown-related data models (CountdownItem, CountdownStyleOption).
library;

import 'package:flutter/material.dart';

import 'app_enums.dart';

class CountdownItem {
  final String id;
  final String title;
  final String subtitle;
  final int totalSeconds;
  final int remainingSeconds;
  final bool isRunning;
  final String style;
  final String endMessage;
  final bool countUpWhenFinished;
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

  CountdownStyle get styleEnum => CountdownStyle.fromString(style);

  /// Calculate seconds remaining from [now] until the next occurrence of [hour]:[minute].
  static int secondsUntilTime(int hour, int minute, {DateTime? from}) {
    final now = from ?? DateTime.now();
    var target = DateTime(now.year, now.month, now.day, hour, minute);
    if (target.isBefore(now)) {
      target = target.add(const Duration(days: 1));
    }
    return target.difference(now).inSeconds;
  }

  int calculateRemainingSeconds() {
    if (!isRunning || targetEpochMs <= 0) return remainingSeconds;
    final now = DateTime.now().millisecondsSinceEpoch;
    final diffMs = targetEpochMs - now;
    return (diffMs / 1000).ceil();
  }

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
    CountdownStyle? styleEnum,
  }) {
    return CountdownItem(
      id: id ?? this.id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      totalSeconds: totalSeconds ?? this.totalSeconds,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      isRunning: isRunning ?? this.isRunning,
      style: styleEnum?.id ?? style ?? this.style,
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
