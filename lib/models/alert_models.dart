/// Alert-related data models (AlertItem, AlertCategoryOption, AlertStyleOption, AlertThemeColors).
library;

import 'package:flutter/material.dart';

import 'app_enums.dart';

class AlertItem {
  final String id;
  final String text;
  final String category;
  final String iconName;
  final String style;
  final String speed;
  final int loopCount; // 0 = continuous / infinite, 1 = 1x, 2 = 2x, 3 = 3x, 5 = 5x
  final bool isLive;
  final int createdAtEpochMs;

  AlertItem({
    required this.id,
    required this.text,
    this.category = 'Notice',
    this.iconName = 'campaign',
    this.style = 'amber',
    this.speed = 'normal',
    this.loopCount = 0,
    this.isLive = true,
    int? createdAtEpochMs,
  }) : createdAtEpochMs =
           createdAtEpochMs ?? DateTime.now().millisecondsSinceEpoch;

  AlertCategory get categoryEnum => AlertCategory.fromString(category);
  AlertStyle get styleEnum => AlertStyle.fromString(style);
  AlertSpeed get speedEnum => AlertSpeed.fromString(speed);

  AlertItem copyWith({
    String? id,
    String? text,
    String? category,
    String? iconName,
    String? style,
    String? speed,
    int? loopCount,
    bool? isLive,
    int? createdAtEpochMs,
    AlertCategory? categoryEnum,
    AlertStyle? styleEnum,
    AlertSpeed? speedEnum,
  }) {
    return AlertItem(
      id: id ?? this.id,
      text: text ?? this.text,
      category: categoryEnum?.label ?? category ?? this.category,
      iconName: iconName ?? this.iconName,
      style: styleEnum?.id ?? style ?? this.style,
      speed: speedEnum?.id ?? speed ?? this.speed,
      loopCount: loopCount ?? this.loopCount,
      isLive: isLive ?? this.isLive,
      createdAtEpochMs: createdAtEpochMs ?? this.createdAtEpochMs,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'category': category,
    'iconName': iconName,
    'style': style,
    'speed': speed,
    'loopCount': loopCount,
    'isLive': isLive,
    'createdAtEpochMs': createdAtEpochMs,
  };

  factory AlertItem.fromJson(Map<String, dynamic> json) => AlertItem(
    id: json['id'] ?? '',
    text: json['text'] ?? '',
    category: json['category'] ?? 'Notice',
    iconName: json['iconName'] ?? 'campaign',
    style: json['style'] ?? 'amber',
    speed: json['speed'] ?? 'normal',
    loopCount: json['loopCount'] ?? 0,
    isLive: json['isLive'] ?? true,
    createdAtEpochMs: json['createdAtEpochMs'] ?? 0,
  );

  // ── Presentation helpers ────────────────────────────────────────────────

  /// Maps [iconName] strings (as stored in JSON / model) to Material [IconData].
  /// Single source of truth — previously duplicated in AlertPresetCard view.
  static IconData iconForName(String iconName) {
    switch (iconName.toLowerCase()) {
      case 'child_care':
      case 'nursery':
        return Icons.child_care;
      case 'directions_car':
      case 'car':
      case 'vehicle':
        return Icons.directions_car;
      case 'notifications_active':
      case 'urgent':
        return Icons.notifications_active;
      case 'volunteer_activism':
      case 'giving':
        return Icons.volunteer_activism;
      case 'favorite':
      case 'welcome':
        return Icons.favorite;
      case 'info':
      case 'info_outline':
        return Icons.info_outline;
      case 'campaign':
      default:
        return Icons.campaign;
    }
  }

  /// Maps [style] strings to a display accent [Color].
  /// Single source of truth — previously duplicated in AlertPresetCard view.
  static Color colorForStyle(String style) {
    switch (style.toLowerCase()) {
      case 'crimson':
      case 'urgent':
      case 'red':
        return const Color(0xFFEF4444);
      case 'emerald':
      case 'green':
        return const Color(0xFF10B981);
      case 'midnight':
      case 'blue':
        return const Color(0xFF38BDF8);
      case 'purple':
        return const Color(0xFFA855F7);
      case 'amber':
      case 'gold':
      default:
        return const Color(0xFFF59E0B);
    }
  }

  /// Standard preset categories available in the alert editor and quick-fire bar.
  static const List<AlertCategoryOption> defaultCategories = [
    AlertCategoryOption(name: 'Notice', icon: 'campaign', style: 'amber'),
    AlertCategoryOption(name: 'Nursery', icon: 'child_care', style: 'amber'),
    AlertCategoryOption(name: 'Vehicle', icon: 'directions_car', style: 'crimson'),
    AlertCategoryOption(name: 'Urgent', icon: 'notifications_active', style: 'crimson'),
    AlertCategoryOption(name: 'Giving', icon: 'volunteer_activism', style: 'emerald'),
    AlertCategoryOption(name: 'Welcome', icon: 'favorite', style: 'purple'),
    AlertCategoryOption(name: 'General', icon: 'info', style: 'amber'),
  ];

  /// Standard preset color themes available for alerts.
  static const List<AlertStyleOption> defaultStyles = [
    AlertStyleOption(id: 'amber', name: 'Amber Gold', color: Color(0xFFF59E0B)),
    AlertStyleOption(id: 'crimson', name: 'Crimson Red', color: Color(0xFFEF4444)),
    AlertStyleOption(id: 'emerald', name: 'Emerald Green', color: Color(0xFF10B981)),
    AlertStyleOption(id: 'midnight', name: 'Midnight Cyan', color: Color(0xFF38BDF8)),
    AlertStyleOption(id: 'purple', name: 'Royal Purple', color: Color(0xFFA855F7)),
  ];
}

class AlertCategoryOption {
  final String name;
  final String icon;
  final String style;

  const AlertCategoryOption({
    required this.name,
    required this.icon,
    this.style = 'amber',
  });
}

class AlertStyleOption {
  final String id;
  final String name;
  final Color color;

  const AlertStyleOption({
    required this.id,
    required this.name,
    required this.color,
  });
}

/// Ticker rendering colors for live TV lower-third banners.
class AlertThemeColors {
  final Color bgStart;
  final Color bgEnd;
  final Color badgeBg;
  final Color badgeText;
  final Color border;
  final Color textColor;
  final Color glow;

  const AlertThemeColors({
    required this.bgStart,
    required this.bgEnd,
    required this.badgeBg,
    required this.badgeText,
    required this.border,
    required this.textColor,
    required this.glow,
  });

  static AlertThemeColors forStyle(String style) {
    switch (style.toLowerCase()) {
      case 'crimson':
      case 'urgent':
      case 'red':
        return const AlertThemeColors(
          bgStart: Color(0xE62A0808),
          bgEnd: Color(0xF0180404),
          badgeBg: Color(0xFFE53935),
          badgeText: Colors.white,
          border: Color(0x99EF5350),
          textColor: Color(0xFFFFF0F0),
          glow: Color(0x66E53935),
        );
      case 'emerald':
      case 'green':
        return const AlertThemeColors(
          bgStart: Color(0xE6052014),
          bgEnd: Color(0xF002120B),
          badgeBg: Color(0xFF10B981),
          badgeText: Color(0xFF021E12),
          border: Color(0x9934D399),
          textColor: Color(0xFFF0FDF4),
          glow: Color(0x6610B981),
        );
      case 'midnight':
      case 'blue':
        return const AlertThemeColors(
          bgStart: Color(0xE60A1428),
          bgEnd: Color(0xF0050A14),
          badgeBg: Color(0xFF38BDF8),
          badgeText: Color(0xFF041829),
          border: Color(0x9938BDF8),
          textColor: Color(0xFFF0F9FF),
          glow: Color(0x6638BDF8),
        );
      case 'purple':
        return const AlertThemeColors(
          bgStart: Color(0xE61E0B2B),
          bgEnd: Color(0xF0100518),
          badgeBg: Color(0xFFA855F7),
          badgeText: Colors.white,
          border: Color(0x99C084FC),
          textColor: Color(0xFFFAF5FF),
          glow: Color(0x66A855F7),
        );
      case 'amber':
      case 'gold':
      default:
        return const AlertThemeColors(
          bgStart: Color(0xE6241704),
          bgEnd: Color(0xF0140D02),
          badgeBg: Color(0xFFF59E0B),
          badgeText: Color(0xFF1A1002),
          border: Color(0x99FBBF24),
          textColor: Color(0xFFFFFBEB),
          glow: Color(0x66F59E0B),
        );
    }
  }
}
