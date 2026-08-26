import 'package:flutter/material.dart';

import 'app_enums.dart';
export 'app_enums.dart';
export 'service_order_models.dart';

class VerseItem {
  final String reference;
  final String book;
  final int chapter;
  final int verse;
  final String text;
  final String translation;

  VerseItem({
    required this.reference,
    required this.book,
    required this.chapter,
    required this.verse,
    required this.text,
    this.translation = 'KJV',
  });

  Map<String, dynamic> toJson() => {
    'reference': reference,
    'book': book,
    'chapter': chapter,
    'verse': verse,
    'text': text,
    'translation': translation,
  };

  factory VerseItem.fromJson(Map<String, dynamic> json) => VerseItem(
    reference: json['reference'] ?? '',
    book: json['book'] ?? '',
    chapter: json['chapter'] ?? 1,
    verse: json['verse'] ?? 1,
    text: json['text'] ?? '',
    translation: json['translation'] ?? 'KJV',
  );
}

class DetectedCitation {
  final String id;
  final String reference;
  final String text;
  final String time;
  final String matchedText;
  final String translation;

  DetectedCitation({
    required this.id,
    required this.reference,
    required this.text,
    required this.time,
    required this.matchedText,
    this.translation = 'KJV',
  });
}

class SongSection {
  final String name;
  final List<String> lines;

  const SongSection({required this.name, required this.lines});

  Map<String, dynamic> toJson() => {'name': name, 'lines': lines};

  factory SongSection.fromJson(Map<String, dynamic> json) => SongSection(
    name: json['name'] ?? '',
    lines:
        (json['lines'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
        [],
  );
}

/// Structured representation of a single song lyric line with optional translation.
class ParsedLyricLine {
  final String original;
  final String primary;
  final String? translation;

  const ParsedLyricLine({
    required this.original,
    required this.primary,
    this.translation,
  });

  bool get hasTranslation => translation != null && translation!.isNotEmpty;

  static ParsedLyricLine parse(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      return const ParsedLyricLine(original: '', primary: '');
    }

    // Pattern 1: Slashes "Original // Translation"
    if (trimmed.contains('//')) {
      final parts = trimmed.split('//');
      final p = parts[0].trim();
      final t = parts.sublist(1).join('//').trim();
      if (p.isNotEmpty && t.isNotEmpty) {
        return ParsedLyricLine(original: trimmed, primary: p, translation: t);
      }
    }

    // Pattern 2: Trailing parentheses: "Obata obie okwu m (When God arrives...)"
    final parenMatch = RegExp(r'^(.*?)\s*\(([^)]+)\)\s*$').firstMatch(trimmed);
    if (parenMatch != null) {
      final p = (parenMatch.group(1) ?? '').trim();
      final t = (parenMatch.group(2) ?? '').trim();
      if (p.isNotEmpty && t.isNotEmpty) {
        return ParsedLyricLine(original: trimmed, primary: p, translation: t);
      }
    }

    // Pattern 3: Trailing square brackets (not a header): "Obata obie okwu m [When God arrives...]"
    final bracketMatch = RegExp(r'^(.*?)\s*\[([^\]]+)\]\s*$').firstMatch(trimmed);
    if (bracketMatch != null) {
      final p = (bracketMatch.group(1) ?? '').trim();
      final t = (bracketMatch.group(2) ?? '').trim();
      if (p.isNotEmpty && t.isNotEmpty) {
        return ParsedLyricLine(original: trimmed, primary: p, translation: t);
      }
    }

    return ParsedLyricLine(original: trimmed, primary: trimmed);
  }
}

class SongItem {
  final String id;
  final String title;
  final String artist;
  final String key;
  final String ccli;
  final String category;
  final List<SongSection> sections;

  const SongItem({
    required this.id,
    required this.title,
    required this.artist,
    this.key = 'C',
    this.ccli = '',
    this.category = 'Worship',
    required this.sections,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'key': key,
    'ccli': ccli,
    'category': category,
    'sections': sections.map((s) => s.toJson()).toList(),
  };

  factory SongItem.fromJson(Map<String, dynamic> json) => SongItem(
    id: json['id'] ?? '',
    title: json['title'] ?? '',
    artist: json['artist'] ?? '',
    key: json['key'] ?? 'C',
    ccli: json['ccli'] ?? '',
    category: json['category'] ?? 'Worship',
    sections:
        (json['sections'] as List<dynamic>?)
            ?.map((e) => SongSection.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [],
  );
}

class LiveSongSlidePayload {
  final String songId;
  final String songTitle;
  final String songArtist;
  final String sectionName;
  final List<String> lines;
  final int slideIndex;
  final int totalSlides;

  LiveSongSlidePayload({
    required this.songId,
    required this.songTitle,
    required this.songArtist,
    required this.sectionName,
    required this.lines,
    required this.slideIndex,
    required this.totalSlides,
  });

  Map<String, dynamic> toJson() => {
    'songId': songId,
    'songTitle': songTitle,
    'songArtist': songArtist,
    'sectionName': sectionName,
    'lines': lines,
    'slideIndex': slideIndex,
    'totalSlides': totalSlides,
  };

  factory LiveSongSlidePayload.fromJson(Map<String, dynamic> json) =>
      LiveSongSlidePayload(
        songId: json['songId'] ?? '',
        songTitle: json['songTitle'] ?? '',
        songArtist: json['songArtist'] ?? '',
        sectionName: json['sectionName'] ?? '',
        lines:
            (json['lines'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            [],
        slideIndex: json['slideIndex'] ?? 0,
        totalSlides: json['totalSlides'] ?? 1,
      );
}

class MediaItem {
  final String id;
  final String title;
  final String category;
  final String type;
  final String? titleText;
  final String? subtitleText;
  final String? cssBackground;
  final String? imagePath;
  final String thumb;

  MediaItem({
    required this.id,
    required this.title,
    required this.category,
    required this.type,
    this.titleText,
    this.subtitleText,
    this.cssBackground,
    this.imagePath,
    this.thumb = 'amber',
  });

  MediaType get typeEnum => MediaType.fromString(type);

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'category': category,
    'type': type,
    'titleText': titleText,
    'subtitleText': subtitleText,
    'cssBackground': cssBackground,
    'imagePath': imagePath,
    'thumb': thumb,
  };

  factory MediaItem.fromJson(Map<String, dynamic> json) => MediaItem(
    id: json['id'] ?? '',
    title: json['title'] ?? '',
    category: json['category'] ?? 'Announcement',
    type: json['type'] ?? 'slide',
    titleText: json['titleText'],
    subtitleText: json['subtitleText'],
    cssBackground: json['cssBackground'],
    imagePath: json['imagePath'],
    thumb: json['thumb'] ?? 'amber',
  );
}

class ChurchSplashInfo {
  final String name;
  final String tagline;

  /// Id of the [LogoTemplate] used to render the logo screen.
  final String template;

  /// The emblem character shown by emblem-style templates (default 'R' for
  /// Rhema; the old default was the Greek rho 'Ρ', which reads as a "P").
  final String monogram;

  /// Absolute path to a user-supplied photo for the 'photo' template.
  /// Empty string means no photo is set.
  final String imagePath;

  /// Stable identifier for saved custom templates ('' for the shared config).
  final String id;

  ChurchSplashInfo({
    this.name = 'Mcfan Sanctuary',
    this.tagline = 'Magnitude of Christ For All Nations Outreach',
    this.template = 'clean',
    this.monogram = 'M',
    this.imagePath = '',
    this.id = '',
  });

  bool get hasPhoto => imagePath.isNotEmpty;

  ChurchSplashInfo copyWith({
    String? name,
    String? tagline,
    String? template,
    String? monogram,
    String? imagePath,
    String? id,
  }) {
    return ChurchSplashInfo(
      name: name ?? this.name,
      tagline: tagline ?? this.tagline,
      template: template ?? this.template,
      monogram: monogram ?? this.monogram,
      imagePath: imagePath ?? this.imagePath,
      id: id ?? this.id,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'tagline': tagline,
    'template': template,
    'monogram': monogram,
    'imagePath': imagePath,
    'id': id,
  };

  factory ChurchSplashInfo.fromJson(Map<String, dynamic> json) {
    var monogram = json['monogram'] as String? ?? 'M';
    if (monogram == 'Ρ' || monogram == 'R') monogram = 'M';
    var name = json['name'] as String? ?? 'Mcfan Sanctuary';
    if (name == 'Rhema Sanctuary') name = 'Mcfan Sanctuary';
    var tagline =
        json['tagline'] as String? ??
        'Magnitude of Christ For All Nations Outreach';
    if (tagline == 'Living Word of God') {
      tagline = 'Magnitude of Christ For All Nations Outreach';
    }
    return ChurchSplashInfo(
      name: name,
      tagline: tagline,
      template: json['template'] ?? 'clean',
      monogram: monogram,
      imagePath: json['imagePath'] ?? '',
      id: json['id'] ?? '',
    );
  }
}

typedef ChurchLogoInfo = ChurchSplashInfo;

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

class DisplayThemeConfig {
  final String layout; // 'fullscreen'
  final String preset;
  final String fontSize;
  final String headerSize;
  final String fontFamily;
  final String customBg;
  final bool showTranslation;
  final String transitionType;
  final int transitionDurationMs; // 0 to 1000 ms

  DisplayThemeConfig({
    this.layout = 'fullscreen',
    this.preset = 'midnight',
    this.fontSize = 'max',
    this.headerSize = 'auto',
    this.fontFamily = 'segoe',
    this.customBg = '',
    this.showTranslation = true,
    this.transitionType = 'fade',
    this.transitionDurationMs = 400,
  });

  DisplayPresetType get presetEnum => DisplayPresetType.fromString(preset);
  DisplayFontScale get fontScaleEnum => DisplayFontScale.fromString(fontSize);
  DisplayHeaderSize get headerSizeEnum => DisplayHeaderSize.fromString(headerSize);
  DisplayFontFamily get fontFamilyEnum => DisplayFontFamily.fromString(fontFamily);
  DisplayTransitionType get transitionTypeEnum => DisplayTransitionType.fromString(transitionType);

  DisplayThemeConfig copyWith({
    String? layout,
    String? preset,
    String? fontSize,
    String? headerSize,
    String? fontFamily,
    String? customBg,
    bool? showTranslation,
    String? transitionType,
    int? transitionDurationMs,
    DisplayPresetType? presetEnum,
    DisplayFontScale? fontScaleEnum,
    DisplayHeaderSize? headerSizeEnum,
    DisplayFontFamily? fontFamilyEnum,
    DisplayTransitionType? transitionTypeEnum,
  }) {
    return DisplayThemeConfig(
      layout: layout ?? this.layout,
      preset: presetEnum?.id ?? preset ?? this.preset,
      fontSize: fontScaleEnum?.id ?? fontSize ?? this.fontSize,
      headerSize: headerSizeEnum?.id ?? headerSize ?? this.headerSize,
      fontFamily: fontFamilyEnum?.id ?? fontFamily ?? this.fontFamily,
      customBg: customBg ?? this.customBg,
      showTranslation: showTranslation ?? this.showTranslation,
      transitionType: transitionTypeEnum?.id ?? transitionType ?? this.transitionType,
      transitionDurationMs: transitionDurationMs ?? this.transitionDurationMs,
    );
  }

  Map<String, dynamic> toJson() => {
    'layout': layout,
    'preset': preset,
    'fontSize': fontSize,
    'headerSize': headerSize,
    'fontFamily': fontFamily,
    'customBg': customBg,
    'showTranslation': showTranslation,
    'transitionType': transitionType,
    'transitionDurationMs': transitionDurationMs,
  };

  factory DisplayThemeConfig.fromJson(Map<String, dynamic> json) =>
      DisplayThemeConfig(
        layout: json['layout'] ?? 'fullscreen',
        preset: json['preset'] ?? 'midnight',
        fontSize: json['fontSize'] ?? 'max',
        headerSize: json['headerSize'] ?? 'auto',
        fontFamily: json['fontFamily'] ?? 'segoe',
        customBg: json['customBg'] ?? '',
        showTranslation: json['showTranslation'] ?? true,
        transitionType: json['transitionType'] ?? 'fade',
        transitionDurationMs: json['transitionDurationMs'] ?? 400,
      );
}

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

/// Serializable interlinear word data for display projection.
/// Distinct from [InterlinearWord] in bible_models.dart — this is a
/// lightweight DTO that travels through DisplayState JSON over IPC.
class InterlinearWordData {
  final String original;   // Hebrew/Greek text
  final String strongs;    // e.g. "H430", "G2316"
  final String english;    // English gloss
  final String definition; // Short Strong's definition (for projector spotlight)
  final String parsing;
  final bool isHebrew;

  const InterlinearWordData({
    required this.original,
    required this.strongs,
    required this.english,
    this.definition = '',
    this.parsing = '',
    this.isHebrew = true,
  });

  Map<String, dynamic> toJson() => {
    'original': original,
    'strongs': strongs,
    'english': english,
    'definition': definition,
    'parsing': parsing,
    'isHebrew': isHebrew,
  };

  factory InterlinearWordData.fromJson(Map<String, dynamic> json) =>
      InterlinearWordData(
        original: json['original'] ?? '',
        strongs: json['strongs'] ?? '',
        english: json['english'] ?? '',
        definition: json['definition'] ?? '',
        parsing: json['parsing'] ?? '',
        isHebrew: json['isHebrew'] ?? true,
      );
}

class DisplayState {
  final bool isLive;
  final bool isBlack;
  final bool isClear;
  final ContentType contentType;
  final VerseItem? activeScripture;
  final LiveSongSlidePayload? activeSongSlide;
  final MediaItem? activeMedia;
  final CountdownItem? activeCountdown;
  final AlertItem? activeAlert;
  final ChurchSplashInfo churchSplash;
  final DisplayThemeConfig theme;

  ChurchSplashInfo get churchLogo => churchSplash;

  /// Scale factor applied to the projected full-bleed image (Ctrl+/Ctrl− on
  /// the operator console). Only affects photo rendering.
  final double imageZoom;

  /// Absolute path to the currently-displayed photo (ContentType.photo).
  final String activePhotoPath;

  /// Absolute path to the currently-playing video (ContentType.video).
  final String activeVideoPath;

  /// Whether the currently-active video is playing (true) or paused (false).
  final bool isVideoPlaying;

  /// Whether the currently-active video loops automatically on completion.
  final bool isVideoLooping;

  /// Output audio volume for video playback (0.0 to 100.0).
  final double videoVolume;

  /// Whether video playback audio is muted.
  final bool isVideoMuted;

  /// Current video playback position in milliseconds.
  final int videoPositionMs;

  /// Total duration of the current video in milliseconds.
  final int videoDurationMs;

  /// When true, the TV projector renders interlinear (word-by-word)
  /// data beneath the scripture verse text.
  final bool showInterlinear;

  /// Interlinear word data for the currently live scripture verse.
  /// Populated by the operator when interlinear mode is on.
  final List<InterlinearWordData>? interlinearWords;

  /// Strong's number the operator tapped on the live interlinear verse
  /// (e.g. "G2316"). Empty when nothing is selected. The projector shows a
  /// lexicon spotlight for the matching word.
  final String activeStrongsId;

  DisplayState({
    this.isLive = false,
    this.isBlack = false,
    this.isClear = false,
    this.contentType = ContentType.splash,
    this.activeScripture,
    this.activeSongSlide,
    this.activeMedia,
    this.activeCountdown,
    this.activeAlert,
    this.imageZoom = 1.0,
    this.activePhotoPath = '',
    this.activeVideoPath = '',
    this.isVideoPlaying = true,
    this.isVideoLooping = true,
    this.videoVolume = 100.0,
    this.isVideoMuted = false,
    this.videoPositionMs = 0,
    this.videoDurationMs = 0,
    this.showInterlinear = false,
    this.interlinearWords,
    this.activeStrongsId = '',
    ChurchSplashInfo? churchSplash,
    ChurchSplashInfo? churchLogo,
    DisplayThemeConfig? theme,
  }) : churchSplash = churchSplash ?? churchLogo ?? ChurchSplashInfo(),
       theme = theme ?? DisplayThemeConfig();

  DisplayState copyWith({
    bool? isLive,
    bool? isBlack,
    bool? isClear,
    ContentType? contentType,
    VerseItem? activeScripture,
    LiveSongSlidePayload? activeSongSlide,
    MediaItem? activeMedia,
    CountdownItem? activeCountdown,
    AlertItem? activeAlert,
    bool clearAlert = false,
    double? imageZoom,
    String? activePhotoPath,
    String? activeVideoPath,
    bool? isVideoPlaying,
    bool? isVideoLooping,
    double? videoVolume,
    bool? isVideoMuted,
    int? videoPositionMs,
    int? videoDurationMs,
    bool? showInterlinear,
    List<InterlinearWordData>? interlinearWords,
    bool clearInterlinear = false,
    String? activeStrongsId,
    bool clearStrongs = false,
    ChurchSplashInfo? churchSplash,
    ChurchSplashInfo? churchLogo,
    DisplayThemeConfig? theme,
  }) {
    return DisplayState(
      isLive: isLive ?? this.isLive,
      isBlack: isBlack ?? this.isBlack,
      isClear: isClear ?? this.isClear,
      contentType: contentType ?? this.contentType,
      activeScripture: activeScripture ?? this.activeScripture,
      activeSongSlide: activeSongSlide ?? this.activeSongSlide,
      activeMedia: activeMedia ?? this.activeMedia,
      activeCountdown: activeCountdown ?? this.activeCountdown,
      activeAlert: clearAlert ? null : (activeAlert ?? this.activeAlert),
      imageZoom: imageZoom ?? this.imageZoom,
      activePhotoPath: activePhotoPath ?? this.activePhotoPath,
      activeVideoPath: activeVideoPath ?? this.activeVideoPath,
      isVideoPlaying: isVideoPlaying ?? this.isVideoPlaying,
      isVideoLooping: isVideoLooping ?? this.isVideoLooping,
      videoVolume: videoVolume ?? this.videoVolume,
      isVideoMuted: isVideoMuted ?? this.isVideoMuted,
      videoPositionMs: videoPositionMs ?? this.videoPositionMs,
      videoDurationMs: videoDurationMs ?? this.videoDurationMs,
      showInterlinear: showInterlinear ?? this.showInterlinear,
      interlinearWords: clearInterlinear ? null : (interlinearWords ?? this.interlinearWords),
      activeStrongsId: clearStrongs ? '' : (activeStrongsId ?? this.activeStrongsId),
      churchSplash: churchSplash ?? churchLogo ?? this.churchSplash,
      theme: theme ?? this.theme,
    );
  }

  Map<String, dynamic> toJson() => {
    'isLive': isLive,
    'isBlack': isBlack,
    'isClear': isClear,
    'contentType': contentType.name,
    'activeScripture': activeScripture?.toJson(),
    'activeSongSlide': activeSongSlide?.toJson(),
    'activeMedia': activeMedia?.toJson(),
    'activeCountdown': activeCountdown != null
        ? (activeCountdown!.isRunning
            ? activeCountdown!.copyWith(
                isRunning: false,
                remainingSeconds: activeCountdown!.calculateRemainingSeconds().clamp(0, activeCountdown!.totalSeconds),
                targetEpochMs: 0,
              ).toJson()
            : activeCountdown!.toJson())
        : null,
    'activeAlert': activeAlert?.toJson(),
    'imageZoom': imageZoom,
    'activePhotoPath': activePhotoPath,
    'activeVideoPath': activeVideoPath,
    'isVideoPlaying': isVideoPlaying,
    'isVideoLooping': isVideoLooping,
    'videoVolume': videoVolume,
    'isVideoMuted': isVideoMuted,
    'videoPositionMs': videoPositionMs,
    'videoDurationMs': videoDurationMs,
    'showInterlinear': showInterlinear,
    'interlinearWords': interlinearWords?.map((w) => w.toJson()).toList(),
    'activeStrongsId': activeStrongsId,
    'churchSplash': churchSplash.toJson(),
    'churchLogo': churchSplash.toJson(),
    'theme': theme.toJson(),
  };

  factory DisplayState.fromJson(Map<String, dynamic> json) => DisplayState(
    isLive: json['isLive'] ?? false,
    isBlack: json['isBlack'] ?? false,
    isClear: json['isClear'] ?? false,
    contentType: ContentType.fromString(json['contentType']),
    activeScripture: json['activeScripture'] != null
        ? VerseItem.fromJson(json['activeScripture'])
        : null,
    activeSongSlide: json['activeSongSlide'] != null
        ? LiveSongSlidePayload.fromJson(json['activeSongSlide'])
        : null,
    activeMedia: json['activeMedia'] != null
        ? MediaItem.fromJson(json['activeMedia'])
        : null,
    activeCountdown: json['activeCountdown'] != null
        ? CountdownItem.fromJson(json['activeCountdown'])
        : null,
    activeAlert: json['activeAlert'] != null
        ? AlertItem.fromJson(json['activeAlert'])
        : null,
    imageZoom: (json['imageZoom'] as num?)?.toDouble() ?? 1.0,
    activePhotoPath: json['activePhotoPath'] ?? '',
    activeVideoPath: json['activeVideoPath'] ?? '',
    isVideoPlaying: json['isVideoPlaying'] ?? true,
    isVideoLooping: json['isVideoLooping'] ?? true,
    videoVolume: (json['videoVolume'] as num?)?.toDouble() ?? 100.0,
    isVideoMuted: json['isVideoMuted'] ?? false,
    videoPositionMs: json['videoPositionMs'] ?? 0,
    videoDurationMs: json['videoDurationMs'] ?? 0,
    showInterlinear: json['showInterlinear'] ?? false,
    interlinearWords: (json['interlinearWords'] as List<dynamic>?)
        ?.map((e) => InterlinearWordData.fromJson(e as Map<String, dynamic>))
        .toList(),
    activeStrongsId: json['activeStrongsId'] ?? '',
    churchSplash: (json['churchSplash'] ?? json['churchLogo']) != null
        ? ChurchSplashInfo.fromJson(json['churchSplash'] ?? json['churchLogo'])
        : ChurchSplashInfo(),
    theme: json['theme'] != null
        ? DisplayThemeConfig.fromJson(json['theme'])
        : DisplayThemeConfig(),
  );
}

/// Formats milliseconds into a standard HH:MM:SS or MM:SS string (SSOT).
String formatDurationMs(int ms) {
  if (ms <= 0) return '00:00';
  final d = Duration(milliseconds: ms);
  final min = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final sec = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  if (d.inHours > 0) {
    return '${d.inHours}:$min:$sec';
  }
  return '$min:$sec';
}
