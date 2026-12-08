import '../widgets/shared/text_style_cache.dart';
import 'package:flutter/material.dart';
import '../models/models.dart';
import 'css_gradient_parser.dart';

/// Strongly-typed theme preset descriptor for sanctuary projection.
class DisplayPreset {
  final String id;
  final String label;
  final String description;
  final BoxDecoration decoration;
  final Color primaryAccent;
  final Color headerColor;

  const DisplayPreset({
    required this.id,
    required this.label,
    required this.description,
    required this.decoration,
    required this.primaryAccent,
    required this.headerColor,
  });
}

class DisplayThemeRenderer {
  /// Preset Registry containing all official Sanctuary presets including Vantablack OLED.
  static const Map<String, DisplayPreset> presets = {
    'vantablack': DisplayPreset(
      id: 'vantablack',
      label: 'Vantablack',
      description: 'Pure Obsidian OLED with luminous gold/amber text contrast',
      decoration: BoxDecoration(
        color: Color(0xFF000000),
        gradient: RadialGradient(
          center: Alignment(0.0, -0.3),
          radius: 1.35,
          colors: [
            Color(0xFF111111), // Subtle center lift
            Color(0xFF050505),
            Color(0xFF000000), // Pure OLED black
          ],
          stops: [0.0, 0.45, 1.0],
        ),
      ),
      primaryAccent: Color(0xFFF59E0B),
      headerColor: Color(0xFFFDE68A),
    ),
    'midnight': DisplayPreset(
      id: 'midnight',
      label: 'Midnight Gold',
      description: 'Warm amber glow radiating into deep obsidian slate',
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0.0, -0.3),
          radius: 1.25,
          colors: [
            Color(0xFFD97706), // Amber-600
            Color(0xFF1F2937), // Gray-800
            Color(0xFF111827), // Gray-900
            Color(0xFF030712), // Gray-950
            Colors.black,
          ],
          stops: [0.0, 0.3, 0.6, 0.85, 1.0],
        ),
      ),
      primaryAccent: Color(0xFFF59E0B),
      headerColor: Color(0xFFFBBF24),
    ),
    'navy': DisplayPreset(
      id: 'navy',
      label: 'Navy Sanctuary',
      description: 'Deep sapphire radiating into midnight slate',
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0.0, -0.3),
          radius: 1.25,
          colors: [
            Color(0xFF1D4ED8), // Blue-700
            Color(0xFF1E293B), // Slate-800
            Color(0xFF0F172A), // Slate-900
            Color(0xFF020617), // Slate-950
          ],
          stops: [0.0, 0.4, 0.75, 1.0],
        ),
      ),
      primaryAccent: Color(0xFF60A5FA),
      headerColor: Color(0xFF93C5FD),
    ),
    'emerald': DisplayPreset(
      id: 'emerald',
      label: 'Emerald Grace',
      description: 'Living waters emerald radiating into deep forest',
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0.2, -0.3),
          radius: 1.25,
          colors: [
            Color(0xFF059669), // Emerald-600
            Color(0xFF065F46), // Emerald-800
            Color(0xFF022C22), // Emerald-950
            Color(0xFF01140E),
          ],
          stops: [0.0, 0.45, 0.8, 1.0],
        ),
      ),
      primaryAccent: Color(0xFF34D399),
      headerColor: Color(0xFF6EE7B7),
    ),
    'crimson': DisplayPreset(
      id: 'crimson',
      label: 'Crimson',
      description:
          'Luminous theatrical crimson stage spotlight blooming into deep obsidian slate',
      decoration: BoxDecoration(
        color: Color(0xFF030005),
        gradient: RadialGradient(
          center: Alignment(0.0, -0.4),
          radius: 1.15,
          colors: [
            Color(0xFFE11D48), // Vivid Rose Spotlight Center
            Color(0xFF9F1239), // Rose-800
            Color(0xFF4C0519), // Deep Burgundy
            Color(0xFF1A0208), // Atmospheric shadow falloff
            Color(0xFF040003), // Stage obsidian black
          ],
          stops: [0.0, 0.28, 0.58, 0.85, 1.0],
        ),
      ),
      primaryAccent: Color(0xFFFB7185),
      headerColor: Color(0xFFFECDD3),
    ),
    'transparent': DisplayPreset(
      id: 'transparent',
      label: 'Transparent (OBS)',
      description: 'Transparent alpha channel for ATEM / vMix broadcast keying',
      decoration: BoxDecoration(color: Colors.transparent),
      primaryAccent: Color(0xFFF59E0B),
      headerColor: Color(0xFFFBBF24),
    ),
  };

  /// Obtains the decoration for any media item using real CSS gradient parsing.
  static BoxDecoration getDecorationForMedia(MediaItem media) {
    if (media.cssBackground != null && media.cssBackground!.trim().isNotEmpty) {
      return CssGradientParser.parse(media.cssBackground!);
    }
    return presets[kDefaultDisplayPreset]!.decoration;
  }

  /// Obtains the decoration directly from a CSS string.
  static BoxDecoration getDecorationFromCss(String css) {
    return CssGradientParser.parse(css);
  }

  /// The background decoration a theme itself paints — custom CSS first,
  /// then the preset registry. Split out of [getBackgroundDecoration] so
  /// preview surfaces (splash template cards, editor previews) can show the
  /// exact backdrop the projector will use, without inheriting live-state
  /// gates such as blackout, which must never darken a gallery.
  static BoxDecoration getThemeDecoration(DisplayThemeConfig theme) {
    // 1. Custom Background (via Media tab or custom CSS string)
    if (theme.customBg.isNotEmpty) {
      return CssGradientParser.parse(theme.customBg);
    }

    // 2. Preset lookup from registry
    final presetKey = theme.preset.toLowerCase().trim();
    final preset = presets[presetKey] ?? presets[kDefaultDisplayPreset]!;
    return preset.decoration;
  }

  /// Obtains the active background decoration for the display state.
  static BoxDecoration getBackgroundDecoration(
    DisplayState state, {
    bool isPreview = false,
  }) {
    if (state.isBlack) {
      return const BoxDecoration(color: Colors.black);
    }

    return getThemeDecoration(state.theme);
  }

  /// SSOT for projected text alignment. Every stage renderer asks here so a
  /// future alignment mode cannot be fixed on one surface and missed on the
  /// live monitor or fullscreen preview.
  static TextAlign getTextAlign(DisplayThemeConfig theme) {
    return switch (theme.textAlignmentEnum) {
      DisplayTextAlignment.left => TextAlign.left,
      DisplayTextAlignment.right => TextAlign.right,
      DisplayTextAlignment.center => TextAlign.center,
    };
  }

  static CrossAxisAlignment getCrossAxisAlignment(DisplayThemeConfig theme) {
    return switch (theme.textAlignmentEnum) {
      DisplayTextAlignment.left => CrossAxisAlignment.start,
      DisplayTextAlignment.right => CrossAxisAlignment.end,
      DisplayTextAlignment.center => CrossAxisAlignment.center,
    };
  }

  /// Box alignment for headers that size themselves with [FittedBox] rather
  /// than a [Column], so right alignment lands on the same edge as the body.
  static Alignment getAlignment(DisplayThemeConfig theme) {
    return switch (theme.textAlignmentEnum) {
      DisplayTextAlignment.left => Alignment.centerLeft,
      DisplayTextAlignment.right => Alignment.centerRight,
      DisplayTextAlignment.center => Alignment.center,
    };
  }

  static double getBaseFontSize(String sizeKey, {bool isPreview = false}) {
    final scale = isPreview ? 0.38 : 1.0;
    final fontScale = DisplayFontScale.fromString(sizeKey);
    switch (fontScale) {
      case DisplayFontScale.standard:
        return 56.0 * scale;
      case DisplayFontScale.large:
        return 82.0 * scale;
      case DisplayFontScale.max:
        return 118.0 * scale;
    }
  }

  static double getHeaderFontSize(
    String headerSizeKey,
    double baseSize, {
    bool isPreview = false,
  }) {
    final scale = isPreview ? 0.38 : 1.0;
    switch (headerSizeKey.toLowerCase()) {
      case 'small':
        return 28.0 * scale;
      case 'medium':
        return 40.0 * scale;
      case 'large':
        return 56.0 * scale;
      case 'xlarge':
        return 72.0 * scale;
      case 'auto':
      default:
        return (baseSize * 0.72).clamp(24.0 * scale, 90.0 * scale);
    }
  }

  /// Font size for the label attached to a slide's identity — the scripture
  /// translation badge ("NLT", "KJV S") beside the reference, and the song
  /// section heading ("CHORUS") above the lyrics.
  ///
  /// Sized against the slide's REFERENCE line, not its body: these are the
  /// labels the congregation needs to read from the back rows ("which
  /// translation am I hearing?"), so they track the scale the operator
  /// picked for the reference and never fall below a legibility floor. The
  /// scripture badge used to be headerSize * 0.5 — about 20 px on a 1080 px
  /// screen, i.e. invisible from the pews.
  static double getSlideLabelSize(double headerSize, {bool isPreview = false}) {
    final ratio = isPreview ? 0.85 : 0.9;
    final floor = isPreview ? 11.0 : 30.0;
    final ceiling = isPreview ? 34.0 : 96.0;
    return (headerSize * ratio).clamp(floor, ceiling);
  }

  /// How much smaller than the reference's slide-label scale the scripture
  /// translation label ("(KJV)") is rendered.
  ///
  /// Brackets already mark it as a qualifier, so it reads as secondary to
  /// the reference — ~28 % smaller keeps it legible from the back rows
  /// without competing with "Genesis 1:3" itself.
  static const double translationLabelScale = 0.72;

  /// Font size for the "×N" count on a collapsed, repeated lyric row.
  ///
  /// Sized off the lyric body it sits beside: it reads as a footnote to the
  /// line, not a boxed badge. No container — just the count itself, set
  /// large enough to read from the back rows and spaced well clear of the
  /// lyric. Was body * 0.42 clamped to 40 px, then 0.6 — both still read as
  /// a footnote that vanished on a screen-fill theme.
  static double getRepeatBadgeSize(double bodySize, {bool isPreview = false}) {
    final floor = isPreview ? 11.0 : 32.0;
    final ceiling = isPreview ? 28.0 : 96.0;
    return (bodySize * 0.75).clamp(floor, ceiling);
  }

  /// Font size for the "Song • Artist" footer on a song slide.
  ///
  /// Was a flat 15 px regardless of the slide's type scale — on a 1080p
  /// projector that is roughly 1.4 % of the screen height, so the
  /// congregation had no way to tell which song was up. Scaled off the
  /// lyric body so it shrinks with dense slides instead of vanishing.
  static double getSongFooterSize(double bodySize, {bool isPreview = false}) {
    final floor = isPreview ? 7.0 : 24.0;
    final ceiling = isPreview ? 26.0 : 68.0;
    return (bodySize * 0.6).clamp(floor, ceiling);
  }

  /// Font size for the translated lyric line rendered under a song's primary
  /// line. Reads as a caption only in name — from the back of a sanctuary it
  /// needs to be close to the lyric itself, so it sits at 0.72x the primary
  /// (was 0.58, which rendered ~32 px against a 56 px lyric and washed out
  /// under projector gamma).
  static double getLyricTranslationSize(
    double bodySize, {
    bool isPreview = false,
  }) {
    final floor = isPreview ? 7.0 : 22.0;
    final ceiling = isPreview ? 24.0 : 72.0;
    return (bodySize * 0.72).clamp(floor, ceiling);
  }

  /// Auto-shrink multiplier for long scripture text.
  /// Generously preserves large typography while preventing overflow.
  static double getScriptureScale(String text, {bool isPreview = false}) {
    final len = text.length;
    if (isPreview) {
      if (len <= 80) return 1.0;
      if (len <= 140) return 0.90;
      if (len <= 220) return 0.80;
      if (len <= 320) return 0.70;
      if (len <= 450) return 0.60;
      return 0.52;
    }
    if (len <= 140) return 1.0;
    if (len <= 240) return 0.95;
    if (len <= 360) return 0.88;
    if (len <= 500) return 0.80;
    return 0.72;
  }

  // (#92) Parse lyric lines once per slide payload: getSongScale and the TV
  // song renderer both need the parsed lines. Broadcasts decode a NEW list of
  // lines for the same slide, so an identity key always missed and re-ran the
  // regexes on every tap. Key on content instead; the list is a handful of
  // short strings, so the signature is far cheaper than re-parsing.
  static final Map<String, List<ParsedLyricLine>> _parsedLyricsByContent = {};
  static String _lyricSignature(List<String> lines) => lines.join('\u0001');

  static List<ParsedLyricLine> parseLyricLines(List<String> lines) {
    final key = _lyricSignature(lines);
    final cached = _parsedLyricsByContent[key];
    if (cached != null) return cached;
    final parsed = List.generate(
      lines.length,
      (i) => ParsedLyricLine.parse(lines[i]),
      growable: false,
    );
    if (_parsedLyricsByContent.length >= 24) {
      _parsedLyricsByContent.remove(_parsedLyricsByContent.keys.first);
    }
    _parsedLyricsByContent[key] = parsed;
    return parsed;
  }

  // The projector and the operator's live-monitor preview render the same
  // collapsed lyric rows, and both need the primary/translation split. They
  // used to call ParsedLyricLine.parse themselves (despite comments
  // claiming a shared memo), so the two surfaces could drift apart. One
  // identity-keyed collapse+parse keeps them in lockstep and runs the
  // trailing-paren/bracket regexes once per payload instead of once per
  // row per rebuild.
  static final Map<
    String,
    List<({String line, int count, ParsedLyricLine parsed})>
  >
  _runsByContent = {};

  /// Collapses consecutive duplicate lyric lines and parses each survivor
  /// into its primary/translation parts — exactly what a song slide shows.
  static List<({String line, int count, ParsedLyricLine parsed})>
  collapseAndParseLyrics(List<String> lines) {
    final key = _lyricSignature(lines);
    final cached = _runsByContent[key];
    if (cached != null) return cached;
    final runs = SongSection.collapseRuns(lines);
    final parsed = List.generate(
      runs.length,
      (i) => (
        line: runs[i].line,
        count: runs[i].count,
        parsed: ParsedLyricLine.parse(runs[i].line),
      ),
      growable: false,
    );
    if (_runsByContent.length >= 24) {
      _runsByContent.remove(_runsByContent.keys.first);
    }
    _runsByContent[key] = parsed;
    return parsed;
  }

  /// Auto-shrink multiplier for song slides, based on line count and the
  /// longest primary line. Same preview/projector split as [getScriptureScale].
  static double getSongScale(
    List<String> lines, {
    bool isPreview = false,
    bool showTranslation = true,
  }) {
    final parsedLines = parseLyricLines(lines);
    final count = parsedLines.length;
    var maxLen = 0;
    var hasTranslations = false;

    for (final parsed in parsedLines) {
      final len = (showTranslation && parsed.hasTranslation)
          ? (parsed.primary.length > (parsed.translation?.length ?? 0)
                    ? parsed.primary.length
                    : (parsed.translation?.length ?? 0) * 0.75)
                .round()
          : parsed.primary.length;
      if (len > maxLen) maxLen = len;
      if (parsed.hasTranslation) hasTranslations = true;
    }

    // If translations are present and shown, effectively double line density
    final effectiveCount = (showTranslation && hasTranslations)
        ? count * 1.5
        : count.toDouble();

    if (isPreview) {
      if (effectiveCount <= 3 && maxLen <= 40) return 1.0;
      if (effectiveCount <= 5 && maxLen <= 50) return 0.90;
      if (effectiveCount <= 7) return 0.80;
      return 0.70;
    }
    if (effectiveCount <= 4 && maxLen <= 45) return 1.0;
    if (effectiveCount <= 6 && maxLen <= 55) return 0.92;
    if (effectiveCount <= 8) return 0.82;
    return 0.72;
  }

  static Color getHeaderColor(DisplayState state) {
    final preset = presets[state.theme.preset];
    return preset?.headerColor ?? const Color(0xFFFBBF24);
  }

  static Color getPrimaryAccent(DisplayState state) {
    final preset = presets[state.theme.preset];
    return preset?.primaryAccent ?? const Color(0xFFF59E0B);
  }

  static TextStyle getTextStyle({
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
    required String fontFamily,
    double lineHeight = 1.35,
    bool isPreview = false,
  }) {
    final shadows = isPreview
        ? [
            Shadow(
              offset: const Offset(0, 1),
              blurRadius: 4.0,
              color: Colors.black.withAlpha(220),
            ),
          ]
        : [
            Shadow(
              offset: const Offset(0, 4),
              blurRadius: 16.0,
              color: Colors.black.withAlpha(230),
            ),
            Shadow(
              offset: const Offset(0, 2),
              blurRadius: 6.0,
              color: Colors.black.withAlpha(242),
            ),
          ];

    final normalizedFamily = fontFamily.toLowerCase();

    if (normalizedFamily == 'georgia' || normalizedFamily == 'serif') {
      // Shadows are part of the cache key (see FontStyleCache.get) — the old
      // .copyWith(shadows:) here rebuilt a TextStyle per Text per build and
      // defeated the cache entirely.
      return MerriweatherStyle.get(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: lineHeight,
        shadows: shadows,
      );
    }

    if (normalizedFamily == 'inter') {
      return InterStyle.get(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: lineHeight,
        shadows: shadows,
      );
    }

    if (normalizedFamily == 'roboto') {
      return RobotoStyle.get(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: lineHeight,
        shadows: shadows,
      );
    }

    if (normalizedFamily == 'montserrat') {
      return MontserratStyle.get(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: lineHeight,
        shadows: shadows,
      );
    }

    return OutfitStyle.get(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: lineHeight,
      shadows: shadows,
    );
  }

  /// Builds the animated transition based on the configured transition type.
  ///
  /// [isPreview] amplifies slide/zoom offsets so they remain visible in the
  /// small live-monitor preview pane (where 4 % movement is imperceptible).
  static Widget buildTransition({
    required Widget child,
    required Animation<double> animation,
    required String transitionType,
    bool isPreview = false,
  }) {
    switch (transitionType.toLowerCase()) {
      case 'slide':
        // Preview needs a bigger push to be visible at thumbnail scale.
        final dx = isPreview ? 0.18 : 0.06;
        return SlideTransition(
          position: Tween<Offset>(begin: Offset(dx, 0), end: Offset.zero)
              .animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
              ),
          child: FadeTransition(opacity: animation, child: child),
        );
      case 'zoom':
        // Preview needs a larger scale delta to be perceptible.
        final begin = isPreview ? 0.82 : 0.94;
        return ScaleTransition(
          scale: Tween<double>(begin: begin, end: 1.0).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
          ),
          child: FadeTransition(opacity: animation, child: child),
        );
      case 'rise':
      case 'slide_up':
        // Smooth upward glide from bottom
        final dy = isPreview ? 0.22 : 0.08;
        return SlideTransition(
          position: Tween<Offset>(begin: Offset(0, dy), end: Offset.zero)
              .animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
              ),
          child: FadeTransition(opacity: animation, child: child),
        );
      case 'zoom_out':
      case 'settle':
        // Starts slightly oversized and settles into sharp position
        final beginScale = isPreview ? 1.20 : 1.07;
        return ScaleTransition(
          scale: Tween<double>(begin: beginScale, end: 1.0).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
          ),
          child: FadeTransition(opacity: animation, child: child),
        );
      case 'cut':
        return child;
      case 'fade':
      default:
        // True optical cross-dissolve: smooth S-curve prevents the mid-transition
        // luminance drop, so the new slide dissolves seamlessly over the old one
        // without fading to black.
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: Curves.easeInOutCubic,
          ),
          child: child,
        );
    }
  }

  /// Obtains the duration for per-slide transitions based on theme config.
  static Duration getTransitionDuration(DisplayThemeConfig theme) {
    if (theme.transitionType.toLowerCase() == 'cut') return Duration.zero;
    final ms = theme.transitionDurationMs.clamp(50, 2000);
    return Duration(milliseconds: ms);
  }
}
