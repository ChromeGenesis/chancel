import 'package:flutter/material.dart';

import 'display_models.dart';

/// Categories of service cues in the Order of Service run-sheet.
enum ServiceCueType {
  song,
  scripture,
  countdown,
  media,
  alert,
  splash,
  header;

  static const ServiceCueType logo = ServiceCueType.splash;

  String get label {
    switch (this) {
      case ServiceCueType.song:
        return 'Song';
      case ServiceCueType.scripture:
        return 'Scripture';
      case ServiceCueType.countdown:
        return 'Countdown';
      case ServiceCueType.media:
        return 'Media';
      case ServiceCueType.alert:
        return 'Alert';
      case ServiceCueType.splash:
        return 'Splash';
      case ServiceCueType.header:
        return 'Stage Cue';
    }
  }

  IconData get icon {
    switch (this) {
      case ServiceCueType.song:
        return Icons.library_music_outlined;
      case ServiceCueType.scripture:
        return Icons.menu_book_outlined;
      case ServiceCueType.countdown:
        return Icons.timer_outlined;
      case ServiceCueType.media:
        return Icons.perm_media_outlined;
      case ServiceCueType.alert:
        return Icons.campaign_outlined;
      case ServiceCueType.splash:
        return Icons.flare_outlined;
      case ServiceCueType.header:
        return Icons.flag_outlined;
    }
  }

  Color get color {
    switch (this) {
      case ServiceCueType.song:
        return const Color(0xFF38BDF8); // Cyan
      case ServiceCueType.scripture:
        return const Color(0xFFF59E0B); // Amber
      case ServiceCueType.countdown:
        return const Color(0xFFA855F7); // Purple
      case ServiceCueType.media:
        return const Color(0xFFEC4899); // Pink
      case ServiceCueType.alert:
        return const Color(0xFFEF4444); // Crimson
      case ServiceCueType.splash:
        return const Color(0xFF10B981); // Emerald
      case ServiceCueType.header:
        return const Color(0xFF94A3B8); // Slate
    }
  }

  static final Map<String, ServiceCueType> _nameMap = {
    for (final type in ServiceCueType.values) type.name: type,
    'logo': ServiceCueType.splash,
  };

  static ServiceCueType fromString(String? value) {
    if (value == null) return ServiceCueType.header;
    return _nameMap[value] ?? ServiceCueType.header;
  }
}

/// Represents a single item/cue in the Order of Service run-sheet.
class ServiceCueItem {
  final String id;
  final ServiceCueType type;
  final String title;
  final String subtitle;
  final int durationMinutes;
  final String notes;
  final bool isCompleted;
  final Map<String, dynamic> payload;

  const ServiceCueItem({
    required this.id,
    required this.type,
    required this.title,
    this.subtitle = '',
    this.durationMinutes = 5,
    this.notes = '',
    this.isCompleted = false,
    this.payload = const {},
  });

  // Convenience payload getters
  String? get songId => payload['songId'] as String?;
  String? get scriptureRef => payload['scriptureRef'] as String?;
  String? get translation => payload['translation'] as String? ?? 'KJV';
  String? get mediaId => payload['mediaId'] as String?;
  String? get mediaPath => payload['mediaPath'] as String?;

  /// What the cue was stored as ('video' or 'photo'). Older cues have none;
  /// fall back to the path suffix.
  String? get mediaType => payload['mediaType'] as String?;
  String? get countdownId => payload['countdownId'] as String?;
  int? get countdownSeconds => payload['countdownSeconds'] as int?;
  String? get alertText => payload['alertText'] as String?;
  String? get splashId => (payload['splashId'] ?? payload['logoId']) as String?;
  String? get splashTemplateId =>
      (payload['splashTemplateId'] ?? payload['logoTemplateId']) as String?;
  String? get logoTemplateId => splashTemplateId;

  ServiceCueItem copyWith({
    String? id,
    ServiceCueType? type,
    String? title,
    String? subtitle,
    int? durationMinutes,
    String? notes,
    bool? isCompleted,
    Map<String, dynamic>? payload,
  }) {
    return ServiceCueItem(
      id: id ?? this.id,
      type: type ?? this.type,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      notes: notes ?? this.notes,
      isCompleted: isCompleted ?? this.isCompleted,
      payload: payload ?? this.payload,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'title': title,
    'subtitle': subtitle,
    'durationMinutes': durationMinutes,
    'notes': notes,
    'isCompleted': isCompleted,
    'payload': payload,
  };

  factory ServiceCueItem.fromJson(Map<String, dynamic> json) => ServiceCueItem(
    id: json['id'] ?? '',
    type: ServiceCueType.fromString(json['type']),
    title: json['title'] ?? '',
    subtitle: json['subtitle'] ?? '',
    durationMinutes: json['durationMinutes'] ?? 5,
    notes: json['notes'] ?? '',
    isCompleted: json['isCompleted'] ?? false,
    payload: (json['payload'] as Map<String, dynamic>?) ?? {},
  );
}

/// A complete Order of Service run-sheet plan.
class ServicePlan {
  final String id;
  final String title;
  final String theme;
  final String leader;
  final String date;
  final List<ServiceCueItem> items;
  final int createdAtEpochMs;
  final int updatedAtEpochMs;

  const ServicePlan({
    required this.id,
    required this.title,
    this.theme = '',
    this.leader = '',
    this.date = '',
    this.items = const [],
    required this.createdAtEpochMs,
    required this.updatedAtEpochMs,
  });

  int get totalDurationMinutes =>
      items.fold(0, (sum, item) => sum + item.durationMinutes);

  int get completedCount =>
      items.fold(0, (count, i) => i.isCompleted ? count + 1 : count);

  /// Planned minutes still ahead: the sum of every cue not yet ticked off.
  ///
  /// Drives the run-sheet's projected finishing time — ticking a cue off must
  /// shorten the estimate immediately, which is the whole point of showing it.
  int get remainingDurationMinutes => items.fold(
    0,
    (sum, item) => item.isCompleted ? sum : sum + item.durationMinutes,
  );

  ServicePlan copyWith({
    String? id,
    String? title,
    String? theme,
    String? leader,
    String? date,
    List<ServiceCueItem>? items,
    int? createdAtEpochMs,
    int? updatedAtEpochMs,
  }) {
    return ServicePlan(
      id: id ?? this.id,
      title: title ?? this.title,
      theme: theme ?? this.theme,
      leader: leader ?? this.leader,
      date: date ?? this.date,
      items: items ?? this.items,
      createdAtEpochMs: createdAtEpochMs ?? this.createdAtEpochMs,
      updatedAtEpochMs: updatedAtEpochMs ?? this.updatedAtEpochMs,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'theme': theme,
    'leader': leader,
    'date': date,
    'items': items.map((i) => i.toJson()).toList(),
    'createdAtEpochMs': createdAtEpochMs,
    'updatedAtEpochMs': updatedAtEpochMs,
  };

  factory ServicePlan.fromJson(Map<String, dynamic> json) => ServicePlan(
    id: json['id'] ?? '',
    title: json['title'] ?? 'Untitled Service',
    theme: json['theme'] ?? '',
    leader: json['leader'] ?? '',
    date: json['date'] ?? '',
    items:
        (json['items'] as List<dynamic>?)
            ?.map((e) => ServiceCueItem.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [],
    createdAtEpochMs: json['createdAtEpochMs'] ?? 0,
    updatedAtEpochMs: json['updatedAtEpochMs'] ?? 0,
  );
}

/// `HH:mm` of the projected finish: [from] plus [remainingMinutes].
///
/// The remaining minutes are the caller's business (see
/// [ServicePlan.remainingDurationMinutes]) because the estimate follows the
/// run-sheet, not the wall clock.
String formatProjectedFinish(DateTime from, int remainingMinutes) {
  return formatClockHm(from.add(Duration(minutes: remainingMinutes)));
}

/// Represents a reusable template/preset stored in SQLite for pickers (stage cues, alerts, countdowns, branding).
class PresetTemplateItem {
  final String id;
  final ServiceCueType type;
  final String title;
  final String subtitle;
  final int durationMinutes;
  final String iconName;
  final Map<String, dynamic> payload;
  final int sortOrder;

  const PresetTemplateItem({
    required this.id,
    required this.type,
    required this.title,
    this.subtitle = '',
    this.durationMinutes = 5,
    this.iconName = '',
    this.payload = const {},
    this.sortOrder = 0,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'title': title,
    'subtitle': subtitle,
    'durationMinutes': durationMinutes,
    'iconName': iconName,
    'payload': payload,
    'sortOrder': sortOrder,
  };

  factory PresetTemplateItem.fromJson(Map<String, dynamic> json) =>
      PresetTemplateItem(
        id: json['id'] ?? '',
        type: ServiceCueType.fromString(json['type']),
        title: json['title'] ?? '',
        subtitle: json['subtitle'] ?? '',
        durationMinutes: json['durationMinutes'] ?? 5,
        iconName: json['iconName'] ?? '',
        payload: (json['payload'] as Map<String, dynamic>?) ?? {},
        sortOrder: json['sortOrder'] ?? 0,
      );
}
