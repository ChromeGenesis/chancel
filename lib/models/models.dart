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

  SongSection({required this.name, required this.lines});

  Map<String, dynamic> toJson() => {'name': name, 'lines': lines};

  factory SongSection.fromJson(Map<String, dynamic> json) => SongSection(
    name: json['name'] ?? '',
    lines:
        (json['lines'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
        [],
  );
}

class SongItem {
  final String id;
  final String title;
  final String artist;
  final String key;
  final String ccli;
  final String category;
  final List<SongSection> sections;

  SongItem({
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
  final String type; // 'gradient-art', 'slide', 'image'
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

class ChurchLogoInfo {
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

  ChurchLogoInfo({
    this.name = 'Rhema Sanctuary',
    this.tagline = 'Living Word of God',
    this.template = 'emblem',
    this.monogram = 'R',
    this.imagePath = '',
    this.id = '',
  });

  bool get hasPhoto => imagePath.isNotEmpty;

  ChurchLogoInfo copyWith({
    String? name,
    String? tagline,
    String? template,
    String? monogram,
    String? imagePath,
    String? id,
  }) {
    return ChurchLogoInfo(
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

  factory ChurchLogoInfo.fromJson(Map<String, dynamic> json) {
    // Migrate the old default (Greek rho 'Ρ', which renders as a "P") to the
    // app letter so saved logos stop showing a P everywhere.
    var monogram = json['monogram'] as String? ?? 'R';
    if (monogram == 'Ρ') monogram = 'R';
    return ChurchLogoInfo(
      name: json['name'] ?? 'Rhema Sanctuary',
      tagline: json['tagline'] ?? 'Living Word of God',
      template: json['template'] ?? 'emblem',
      monogram: monogram,
      imagePath: json['imagePath'] ?? '',
      id: json['id'] ?? '',
    );
  }
}

class CountdownItem {
  final String id;
  final String title;
  final String subtitle;
  final int totalSeconds;
  final int remainingSeconds;
  final bool isRunning;
  final String style; // 'glow', 'minimal', 'ring', 'sanctuary'
  final String endMessage;
  final bool countUpWhenFinished;
  final int targetEpochMs;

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
  }) : remainingSeconds = remainingSeconds ?? totalSeconds;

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
  );
}

class DisplayThemeConfig {
  final String layout; // 'fullscreen'
  final String
  preset; // 'midnight', 'navy', 'emerald', 'crimson', 'transparent', 'vantablack'
  final String fontSize; // 'large', 'xlarge', 'huge', 'massive'
  final String headerSize; // 'auto', 'small', 'medium', 'large', 'xlarge'
  final String fontFamily; // 'segoe', 'georgia'
  final String customBg;
  final bool showTranslation;
  final String transitionType; // 'fade', 'slide', 'rise', 'zoom', 'zoom_out', 'cut'
  final int transitionDurationMs; // 0 to 1000 ms

  DisplayThemeConfig({
    this.layout = 'fullscreen',
    this.preset = 'midnight',
    this.fontSize = 'huge',
    this.headerSize = 'auto',
    this.fontFamily = 'segoe',
    this.customBg = '',
    this.showTranslation = true,
    this.transitionType = 'fade',
    this.transitionDurationMs = 400,
  });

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
  }) {
    return DisplayThemeConfig(
      layout: layout ?? this.layout,
      preset: preset ?? this.preset,
      fontSize: fontSize ?? this.fontSize,
      headerSize: headerSize ?? this.headerSize,
      fontFamily: fontFamily ?? this.fontFamily,
      customBg: customBg ?? this.customBg,
      showTranslation: showTranslation ?? this.showTranslation,
      transitionType: transitionType ?? this.transitionType,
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
        fontSize: json['fontSize'] ?? 'huge',
        headerSize: json['headerSize'] ?? 'auto',
        fontFamily: json['fontFamily'] ?? 'segoe',
        customBg: json['customBg'] ?? '',
        showTranslation: json['showTranslation'] ?? true,
        transitionType: json['transitionType'] ?? 'fade',
        transitionDurationMs: json['transitionDurationMs'] ?? 400,
      );
}

enum ContentType { scripture, song, media, logo, photo, video, countdown }

class DisplayState {
  final bool isLive;
  final bool isBlack;
  final bool isClear;
  final ContentType contentType;
  final VerseItem? activeScripture;
  final LiveSongSlidePayload? activeSongSlide;
  final MediaItem? activeMedia;
  final CountdownItem? activeCountdown;
  final ChurchLogoInfo churchLogo;
  final DisplayThemeConfig theme;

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

  DisplayState({
    this.isLive = false,
    this.isBlack = false,
    this.isClear = false,
    this.contentType = ContentType.logo,
    this.activeScripture,
    this.activeSongSlide,
    this.activeMedia,
    this.activeCountdown,
    this.imageZoom = 1.0,
    this.activePhotoPath = '',
    this.activeVideoPath = '',
    this.isVideoPlaying = true,
    this.isVideoLooping = true,
    this.videoVolume = 100.0,
    this.isVideoMuted = false,
    this.videoPositionMs = 0,
    this.videoDurationMs = 0,
    ChurchLogoInfo? churchLogo,
    DisplayThemeConfig? theme,
  }) : churchLogo = churchLogo ?? ChurchLogoInfo(),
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
    double? imageZoom,
    String? activePhotoPath,
    String? activeVideoPath,
    bool? isVideoPlaying,
    bool? isVideoLooping,
    double? videoVolume,
    bool? isVideoMuted,
    int? videoPositionMs,
    int? videoDurationMs,
    ChurchLogoInfo? churchLogo,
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
      imageZoom: imageZoom ?? this.imageZoom,
      activePhotoPath: activePhotoPath ?? this.activePhotoPath,
      activeVideoPath: activeVideoPath ?? this.activeVideoPath,
      isVideoPlaying: isVideoPlaying ?? this.isVideoPlaying,
      isVideoLooping: isVideoLooping ?? this.isVideoLooping,
      videoVolume: videoVolume ?? this.videoVolume,
      isVideoMuted: isVideoMuted ?? this.isVideoMuted,
      videoPositionMs: videoPositionMs ?? this.videoPositionMs,
      videoDurationMs: videoDurationMs ?? this.videoDurationMs,
      churchLogo: churchLogo ?? this.churchLogo,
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
    'activeCountdown': activeCountdown?.toJson(),
    'imageZoom': imageZoom,
    'activePhotoPath': activePhotoPath,
    'activeVideoPath': activeVideoPath,
    'isVideoPlaying': isVideoPlaying,
    'isVideoLooping': isVideoLooping,
    'videoVolume': videoVolume,
    'isVideoMuted': isVideoMuted,
    'videoPositionMs': videoPositionMs,
    'videoDurationMs': videoDurationMs,
    'churchLogo': churchLogo.toJson(),
    'theme': theme.toJson(),
  };

  factory DisplayState.fromJson(Map<String, dynamic> json) => DisplayState(
    isLive: json['isLive'] ?? false,
    isBlack: json['isBlack'] ?? false,
    isClear: json['isClear'] ?? false,
    contentType: ContentType.values.firstWhere(
      (e) => e.name == json['contentType'],
      orElse: () => ContentType.logo,
    ),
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
    imageZoom: (json['imageZoom'] as num?)?.toDouble() ?? 1.0,
    activePhotoPath: json['activePhotoPath'] ?? '',
    activeVideoPath: json['activeVideoPath'] ?? '',
    isVideoPlaying: json['isVideoPlaying'] ?? true,
    isVideoLooping: json['isVideoLooping'] ?? true,
    videoVolume: (json['videoVolume'] as num?)?.toDouble() ?? 100.0,
    isVideoMuted: json['isVideoMuted'] ?? false,
    videoPositionMs: json['videoPositionMs'] ?? 0,
    videoDurationMs: json['videoDurationMs'] ?? 0,
    churchLogo: json['churchLogo'] != null
        ? ChurchLogoInfo.fromJson(json['churchLogo'])
        : ChurchLogoInfo(),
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
