/// Display state and theme configuration models.
library;

import 'alert_models.dart';
import 'app_enums.dart';
import 'bible_models.dart';
import 'countdown_models.dart';
import 'giving_models.dart';
import 'media_models.dart';
import 'song_models.dart';

/// Backdrop for a display that has never had its theme set.
///
/// Vantablack, deliberately: it is the house look, and a fresh install
/// should open on it. This only fills the *unset* case (new config, or a
/// saved config with no preset key). A preset the operator picks is
/// persisted in the saved display state and always wins over this default —
/// including an explicit Midnight Gold, which must never be clobbered back.
const String kDefaultDisplayPreset = 'vantablack';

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

  /// Max lyric rows per song slide before a long section paginates into
  /// sub-slides ("CHORUS 1/3" …). Persisted with the rest of the theme.
  /// Defaults to the pagination model's own cap so the two never drift.
  final int slideLines;

  /// Persisted as `lyricAlignment` for compatibility with the original
  /// song-only setting; it now drives all projected text.
  final String lyricAlignment;

  DisplayThemeConfig({
    this.layout = 'fullscreen',
    this.preset = kDefaultDisplayPreset,
    this.fontSize = 'max',
    this.headerSize = 'auto',
    this.fontFamily = 'segoe',
    this.customBg = '',
    this.showTranslation = true,
    this.transitionType = 'fade',
    this.transitionDurationMs = 400,
    this.slideLines = LiveSongSlidePayload.defaultMaxLinesPerSlide,
    this.lyricAlignment = 'center',
  });

  DisplayFontScale get fontScaleEnum => DisplayFontScale.fromString(fontSize);
  DisplayHeaderSize get headerSizeEnum =>
      DisplayHeaderSize.fromString(headerSize);
  DisplayFontFamily get fontFamilyEnum =>
      DisplayFontFamily.fromString(fontFamily);
  DisplayTransitionType get transitionTypeEnum =>
      DisplayTransitionType.fromString(transitionType);
  DisplayTextAlignment get textAlignmentEnum =>
      DisplayTextAlignment.fromString(lyricAlignment);

  DisplayThemeConfig copyWith({
    String? layout,
    String? preset,
    String? customBg,
    bool? showTranslation,
    int? transitionDurationMs,
    int? slideLines,
    DisplayTextAlignment? textAlignmentEnum,
    DisplayFontScale? fontScaleEnum,
    DisplayHeaderSize? headerSizeEnum,
    DisplayFontFamily? fontFamilyEnum,
    DisplayTransitionType? transitionTypeEnum,
  }) {
    return DisplayThemeConfig(
      layout: layout ?? this.layout,
      preset: preset ?? this.preset,
      fontSize: fontScaleEnum?.id ?? this.fontSize,
      headerSize: headerSizeEnum?.id ?? this.headerSize,
      fontFamily: fontFamilyEnum?.id ?? this.fontFamily,
      customBg: customBg ?? this.customBg,
      showTranslation: showTranslation ?? this.showTranslation,
      transitionType: transitionTypeEnum?.id ?? this.transitionType,
      transitionDurationMs: transitionDurationMs ?? this.transitionDurationMs,
      slideLines: slideLines ?? this.slideLines,
      lyricAlignment: textAlignmentEnum?.id ?? this.lyricAlignment,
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
    'slideLines': slideLines,
    'lyricAlignment': lyricAlignment,
  };

  factory DisplayThemeConfig.fromJson(Map<String, dynamic> json) =>
      DisplayThemeConfig(
        layout: json['layout'] ?? 'fullscreen',
        preset: json['preset'] ?? kDefaultDisplayPreset,
        fontSize: json['fontSize'] ?? 'max',
        headerSize: json['headerSize'] ?? 'auto',
        fontFamily: json['fontFamily'] ?? 'segoe',
        customBg: json['customBg'] ?? '',
        showTranslation: json['showTranslation'] ?? true,
        transitionType: json['transitionType'] ?? 'fade',
        transitionDurationMs: json['transitionDurationMs'] ?? 400,
        slideLines:
            (json['slideLines'] as num?)?.toInt() ??
            LiveSongSlidePayload.defaultMaxLinesPerSlide,
        lyricAlignment: json['lyricAlignment'] ?? 'center',
      );
}

class ChurchSplashInfo {
  final String name;
  final String tagline;

  /// Id of the [LogoTemplate] used to render the logo screen.
  final String template;

  /// Legacy one-letter emblem.
  ///
  /// Splash layouts now draw a liturgical cross or their own ornament, so this
  /// value is no longer shown or edited. It is kept in the serialized shape so
  /// existing saved templates and the SQLite schema keep round-tripping; new
  /// templates inherit whatever was already stored.
  final String monogram;

  /// Absolute path to a user-supplied photo for the 'photo' template.
  /// Empty string means no photo is set.
  final String imagePath;

  /// Stable identifier for saved custom templates ('' for the shared config).
  final String id;

  /// Motion style id for the splash animation (see SplashMotionStyle).
  /// Empty string means the default (emblem pulse).
  final String animation;

  /// Motion amplitude multiplier: 0 = static, 1 = reference amplitude,
  /// up to 2.2 at "Max" (see the splash deck's Amount scale). Defaults to
  /// 0 (animation OFF) — the operator's last choice wins after that via
  /// DisplaySync persistence.
  final double animationIntensity;

  ChurchSplashInfo({
    this.name = 'Mcfan Sanctuary',
    this.tagline = 'Magnitude of Christ For All Nations Outreach',
    this.template = 'horizon',
    this.monogram = 'M',
    this.imagePath = '',
    this.id = '',
    this.animation = 'emblem_pulse',
    this.animationIntensity = 0.0,
  });

  bool get hasPhoto => imagePath.isNotEmpty;

  ChurchSplashInfo copyWith({
    String? name,
    String? tagline,
    String? template,
    String? monogram,
    String? imagePath,
    String? id,
    String? animation,
    double? animationIntensity,
  }) {
    return ChurchSplashInfo(
      name: name ?? this.name,
      tagline: tagline ?? this.tagline,
      template: template ?? this.template,
      monogram: monogram ?? this.monogram,
      imagePath: imagePath ?? this.imagePath,
      id: id ?? this.id,
      animation: animation ?? this.animation,
      animationIntensity: animationIntensity ?? this.animationIntensity,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'tagline': tagline,
    'template': template,
    'monogram': monogram,
    'imagePath': imagePath,
    'id': id,
    'animation': animation,
    'animationIntensity': animationIntensity,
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
    var template = json['template'] as String? ?? 'horizon';
    // Editorial was retired in favour of the line-drawn Facade family.
    if (template == 'clean') template = 'horizon';
    // A built-in template is identified by its layout. Older saves could
    // change the layout but keep the previous built-in id (for example
    // id `tpl-clean` with template `giving`), which made the editor open the
    // wrong layout. Repair that pair on load.
    var id = json['id'] as String? ?? '';
    if (id.startsWith('tpl-')) id = 'tpl-$template';
    return ChurchSplashInfo(
      name: name,
      tagline: tagline,
      template: template,
      monogram: monogram,
      imagePath: json['imagePath'] ?? '',
      id: id,
      animation: json['animation'] ?? 'emblem_pulse',
      animationIntensity:
          (json['animationIntensity'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

typedef ChurchLogoInfo = ChurchSplashInfo;

/// Serializable interlinear word data for display projection.
/// Distinct from [InterlinearWord] in bible_models.dart — this is a
/// lightweight DTO that travels through DisplayState JSON over IPC.
class InterlinearWordData {
  final String original; // Hebrew/Greek text
  final String transliteration; // Romanized form — readable on a projector
  final String strongs; // e.g. "H430", "G2316"
  final String english; // English gloss
  final String
  definition; // Short Strong's definition (for projector spotlight)
  final String parsing;

  const InterlinearWordData({
    required this.original,
    required this.strongs,
    required this.english,
    this.transliteration = '',
    this.definition = '',
    this.parsing = '',
  });

  /// Derivable from the Strong's id, never stored twice.
  bool get isHebrew => strongs.startsWith('H');

  factory InterlinearWordData.from(InterlinearWord word) => InterlinearWordData(
    original: word.original,
    transliteration: word.transliteration,
    strongs: word.strongs,
    english: word.english,
    definition: word.definition,
    parsing: word.parsing,
  );

  Map<String, dynamic> toJson() => {
    'original': original,
    'transliteration': transliteration,
    'strongs': strongs,
    'english': english,
    'definition': definition,
    'parsing': parsing,
    'isHebrew': isHebrew,
  };

  factory InterlinearWordData.fromJson(Map<String, dynamic> json) =>
      InterlinearWordData(
        original: json['original'] ?? '',
        transliteration: json['transliteration'] ?? '',
        strongs: json['strongs'] ?? '',
        english: json['english'] ?? '',
        definition: json['definition'] ?? '',
        parsing: json['parsing'] ?? '',
      );
}

/// Lightweight video transport snapshot (position/duration/playing) reported
/// by the projector at ~4 Hz. Lives in its own [ValueNotifier] on
/// DisplaySyncService instead of DisplayState so progress ticks never
/// re-serialize state, bump the generation, or notify the whole app.
class VideoProgress {
  final int positionMs;
  final int durationMs;
  final bool isPlaying;

  const VideoProgress({
    this.positionMs = 0,
    this.durationMs = 0,
    this.isPlaying = false,
  });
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

  /// A countdown running *over* the current content instead of replacing it.
  ///
  /// Kept out of [activeCountdown] on purpose: [toJson] ships
  /// [activeCountdown] only while the content type *is* a countdown, whereas
  /// this field is serialized unconditionally so a persistent overlay timer
  /// survives every content transition, projector restart and reload.
  final OverlayTimer? overlayTimer;
  final AlertItem? activeAlert;
  final ChurchSplashInfo churchSplash;
  final DisplayThemeConfig theme;

  ChurchSplashInfo get churchLogo => churchSplash;

  /// Whether the alert lower-third ticker owns the bottom band right now.
  ///
  /// SSOT for the predicate the projector, the confidence monitor and the
  /// monitor's alert deck all need before they paint (or dodge) the ticker; it
  /// had been re-typed at four call sites. A live alert paints even while the
  /// console is not "live" itself, which is why the alert's own flag counts.
  bool get isAlertOnAir =>
      activeAlert != null && (isLive || activeAlert!.isLive);

  /// Identity of the single item currently on air, used to bind item-specific
  /// overlay timers. One string, so both the projector and the operator agree
  /// on when "the slide changed" — SSOT for that question.
  ///
  /// Empty for splash/standby and for the full-screen countdown itself:
  /// nothing item-scoped is on air, so an item-bound timer is released.
  String get contentKey {
    switch (contentType) {
      case ContentType.scripture:
        final v = activeScripture;
        return v == null ? '' : 'scripture:${v.book} ${v.chapter}:${v.verse}';
      case ContentType.song:
        final s = activeSongSlide;
        return s == null ? '' : 'song:${s.songId}:${s.slideIndex}';
      case ContentType.media:
        final m = activeMedia;
        return m == null ? '' : 'media:${m.id}';
      case ContentType.photo:
        return activePhotoPath.isEmpty ? '' : 'photo:$activePhotoPath';
      case ContentType.video:
        return activeVideoPath.isEmpty ? '' : 'video:$activeVideoPath';
      case ContentType.splash:
      case ContentType.countdown:
        return '';
    }
  }

  /// Scale factor applied to the projected full-bleed image (Ctrl+/Ctrl− on
  /// the operator console). Applies to photos and videos.
  final double imageZoom;

  /// Crop focus for [imageZoom] and [MediaFitMode.fill], from -1 to 1 on
  /// each axis. (0, 0) is the centre; (0, 1) keeps the bottom edge.
  final double imageFocusX;
  final double imageFocusY;

  /// How the active photo or video fills the stage. Stored per media file in
  /// the library, and carried on the display state so every projector window
  /// renders the same framing without reading the library.
  final MediaFitMode mediaFit;

  /// The church's giving details, shown on the giving splash. Kept on the
  /// display state so a projector engine (which cannot read SharedPreferences)
  /// receives the full bank, link or crypto card with the rest of the state.
  final GivingDetails giving;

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
    this.overlayTimer,
    this.activeAlert,
    this.imageZoom = 1.0,
    this.imageFocusX = 0.0,
    this.imageFocusY = 0.0,
    this.mediaFit = MediaFitMode.smart,
    this.giving = const GivingDetails(),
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
    OverlayTimer? overlayTimer,
    bool clearOverlayTimer = false,
    AlertItem? activeAlert,
    bool clearAlert = false,
    double? imageZoom,
    double? imageFocusX,
    double? imageFocusY,
    MediaFitMode? mediaFit,
    GivingDetails? giving,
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
      overlayTimer: clearOverlayTimer
          ? null
          : (overlayTimer ?? this.overlayTimer),
      activeAlert: clearAlert ? null : (activeAlert ?? this.activeAlert),
      imageZoom: imageZoom ?? this.imageZoom,
      imageFocusX: imageFocusX ?? this.imageFocusX,
      imageFocusY: imageFocusY ?? this.imageFocusY,
      mediaFit: mediaFit ?? this.mediaFit,
      giving: giving ?? this.giving,
      activePhotoPath: activePhotoPath ?? this.activePhotoPath,
      activeVideoPath: activeVideoPath ?? this.activeVideoPath,
      isVideoPlaying: isVideoPlaying ?? this.isVideoPlaying,
      isVideoLooping: isVideoLooping ?? this.isVideoLooping,
      videoVolume: videoVolume ?? this.videoVolume,
      isVideoMuted: isVideoMuted ?? this.isVideoMuted,
      videoPositionMs: videoPositionMs ?? this.videoPositionMs,
      videoDurationMs: videoDurationMs ?? this.videoDurationMs,
      showInterlinear: showInterlinear ?? this.showInterlinear,
      interlinearWords: clearInterlinear
          ? null
          : (interlinearWords ?? this.interlinearWords),
      activeStrongsId: clearStrongs
          ? ''
          : (activeStrongsId ?? this.activeStrongsId),
      churchSplash: churchSplash ?? churchLogo ?? this.churchSplash,
      theme: theme ?? this.theme,
    );
  }

  Map<String, dynamic> toJson() {
    // Local for null-promotion inside the map literal below.
    final countdown = activeCountdown;
    // Ship only the payload belonging to the active content type. Stale
    // payloads (scripture + interlinear can reach 15–90 KB) otherwise ride
    // along on every IPC broadcast and disk persist forever.
    final scripture = contentType == ContentType.scripture
        ? activeScripture
        : null;
    final songSlide = contentType == ContentType.song ? activeSongSlide : null;
    final media = contentType == ContentType.media ? activeMedia : null;
    final liveCountdown = contentType == ContentType.countdown
        ? countdown
        : null;
    final interlinear = contentType == ContentType.scripture
        ? interlinearWords
        : null;
    return {
      'isLive': isLive,
      'isBlack': isBlack,
      'isClear': isClear,
      'contentType': contentType.name,
      'activeScripture': scripture?.toJson(),
      'activeSongSlide': songSlide?.toJson(),
      'activeMedia': media?.toJson(),
      'activeCountdown': liveCountdown?.toJson(),
      // Serialized unconditionally: this is what lets a persistent overlay
      // timer keep running while the content underneath changes (or while the
      // projector window is rebuilt from a broadcast/persisted payload).
      'overlayTimer': overlayTimer?.toJson(),
      'activeAlert': activeAlert?.toJson(),
      'imageZoom': imageZoom,
      'imageFocusX': imageFocusX,
      'imageFocusY': imageFocusY,
      'mediaFit': mediaFit.name,
      'giving': giving.toJson(),
      // Kept for one release so a display payload written by an older build
      // still lands on the church's giving link after an upgrade.
      'givingUrl': giving.link,
      'activePhotoPath': activePhotoPath,
      'activeVideoPath': activeVideoPath,
      'isVideoPlaying': isVideoPlaying,
      'isVideoLooping': isVideoLooping,
      'videoVolume': videoVolume,
      'isVideoMuted': isVideoMuted,
      'videoPositionMs': videoPositionMs,
      'videoDurationMs': videoDurationMs,
      'showInterlinear': showInterlinear,
      'interlinearWords': interlinear?.map((w) => w.toJson()).toList(),
      'activeStrongsId': activeStrongsId,
      'churchSplash': churchSplash.toJson(),
      // (#97) Serialized once — fromJson still accepts the legacy
      // 'churchLogo' key for read-compat with older payloads.
      'theme': theme.toJson(),
    };
  }

  factory DisplayState.fromJson(Map<String, dynamic> json) => DisplayState(
    isLive: json['isLive'] ?? false,
    isBlack: json['isBlack'] ?? false,
    isClear: json['isClear'] ?? false,
    contentType: ContentType.fromString(json['contentType']),
    activeScripture: json['activeScripture'] != null
        ? VerseItem.fromJson(json['activeScripture'] as Map<String, dynamic>)
        : null,
    activeSongSlide: json['activeSongSlide'] != null
        ? LiveSongSlidePayload.fromJson(
            json['activeSongSlide'] as Map<String, dynamic>,
          )
        : null,
    activeMedia: json['activeMedia'] != null
        ? MediaItem.fromJson(json['activeMedia'] as Map<String, dynamic>)
        : null,
    activeCountdown: json['activeCountdown'] != null
        ? CountdownItem.fromJson(
            json['activeCountdown'] as Map<String, dynamic>,
          )
        : null,
    overlayTimer: json['overlayTimer'] != null
        ? OverlayTimer.fromJson(json['overlayTimer'] as Map<String, dynamic>)
        : null,
    activeAlert: json['activeAlert'] != null
        ? AlertItem.fromJson(json['activeAlert'] as Map<String, dynamic>)
        : null,
    imageZoom: (json['imageZoom'] as num?)?.toDouble() ?? 1.0,
    imageFocusX: (json['imageFocusX'] as num?)?.toDouble() ?? 0.0,
    imageFocusY: (json['imageFocusY'] as num?)?.toDouble() ?? 0.0,
    mediaFit: MediaFitMode.fromStorage(json['mediaFit'] as String?),
    giving: json['giving'] is Map
        ? GivingDetails.fromJson(
            Map<String, dynamic>.from(json['giving'] as Map),
          )
        : (json['givingUrl'] as String? ?? '').trim().isEmpty
        ? const GivingDetails()
        : GivingDetails(
            method: GivingMethod.link,
            link: json['givingUrl'] as String,
          ),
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

/// Compact "how long ago" label for usage/recency badges: `now`, `12m`, `3h`,
/// `2d`, `5w`, `1y`.
///
/// Returns null for a zero (never-used) or nonsense timestamp so a caller can
/// hide its badge instead of rendering "56 years ago" for epoch 0. `now` is
/// injectable so tests do not race the clock.
String? formatRelativeAge(int epochMs, {DateTime? now}) {
  if (epochMs <= 0) return null;
  final delta = (now ?? DateTime.now()).difference(
    DateTime.fromMillisecondsSinceEpoch(epochMs),
  );
  if (delta.inSeconds < 60) return 'now';
  if (delta.inMinutes < 60) return '${delta.inMinutes}m';
  if (delta.inHours < 24) return '${delta.inHours}h';
  if (delta.inDays < 7) return '${delta.inDays}d';
  if (delta.inDays < 364) return '${(delta.inDays / 7).floor()}w';
  return '${(delta.inDays / 365).floor()}y';
}

/// Formats a timestamp as a local HH:mm:ss clock string (SSOT). Used for
/// citation/transcript timestamps; replaces the fragile
/// `DateTime.toString().substring(11, 19)` slice.
String formatClock(DateTime t) {
  final h = t.hour.toString().padLeft(2, '0');
  final m = t.minute.toString().padLeft(2, '0');
  final s = t.second.toString().padLeft(2, '0');
  return '$h:$m:$s';
}

/// Minute-resolution companion to [formatClock] (`HH:mm`) for readouts an
/// operator reads at a glance — "projected finish 11:20", not "11:20:00".
/// Trimmed from [formatClock] on purpose: one format string, one source.
String formatClockHm(DateTime t) => formatClock(t).substring(0, 5);
