/// Font scale tiers for live projection.
enum DisplayFontScale {
  standard('standard', 'Standard (56px)'),
  large('large', 'Large (82px)'),
  max('max', 'Max (Screen Fill)');

  final String id;
  final String label;
  const DisplayFontScale(this.id, this.label);

  static DisplayFontScale fromString(String? val) {
    if (val == null) return DisplayFontScale.max;
    switch (val.toLowerCase().trim()) {
      case 'standard':
      case 'small':
      case 'medium':
      case 'compact':
      case 'large_legacy':
        return DisplayFontScale.standard;
      case 'large':
      case 'xlarge':
      case 'huge':
        return DisplayFontScale.large;
      case 'max':
      case 'massive':
      case 'screen_fit':
      case 'fill':
      default:
        return DisplayFontScale.max;
    }
  }
}

/// Header size scaling mode.
enum DisplayHeaderSize {
  auto('auto', 'Auto (0.75x)'),
  small('small', 'Small'),
  medium('medium', 'Medium'),
  large('large', 'Large'),
  xlarge('xlarge', 'Extra Large');

  final String id;
  final String label;
  const DisplayHeaderSize(this.id, this.label);

  static DisplayHeaderSize fromString(String? val) {
    if (val == null) return DisplayHeaderSize.auto;
    switch (val.toLowerCase().trim()) {
      case 'small':
        return DisplayHeaderSize.small;
      case 'medium':
        return DisplayHeaderSize.medium;
      case 'large':
        return DisplayHeaderSize.large;
      case 'xlarge':
        return DisplayHeaderSize.xlarge;
      case 'auto':
      default:
        return DisplayHeaderSize.auto;
    }
  }
}

/// Typography family style.
enum DisplayFontFamily {
  outfit('segoe', 'Modern Sans (Outfit)'),
  inter('inter', 'Clean High-Legibility (Inter)'),
  roboto('roboto', 'Standard Readable (Roboto)'),
  montserrat('montserrat', 'Wide Screen Bold (Montserrat)'),
  merriweather('georgia', 'Classic Serif (Merriweather)');

  final String id;
  final String label;
  const DisplayFontFamily(this.id, this.label);

  static DisplayFontFamily fromString(String? val) {
    if (val == null) return DisplayFontFamily.outfit;
    switch (val.toLowerCase().trim()) {
      case 'inter':
        return DisplayFontFamily.inter;
      case 'roboto':
        return DisplayFontFamily.roboto;
      case 'montserrat':
        return DisplayFontFamily.montserrat;
      case 'georgia':
      case 'serif':
      case 'merriweather':
        return DisplayFontFamily.merriweather;
      case 'segoe':
      case 'outfit':
      case 'sans':
      default:
        return DisplayFontFamily.outfit;
    }
  }
}

/// Text alignment on the projected stage.
///
/// Left alignment is what many worship leaders ask for: the congregation
/// reads ahead from a stable left edge instead of chasing a centred block
/// that shifts every time a line changes length. Right alignment mirrors it
/// for languages and layouts that read from that edge. Both apply to
/// Scripture, songs and media titles; countdowns keep their own centred
/// geometry.
enum DisplayTextAlignment {
  left('left', 'Left aligned'),
  center('center', 'Centered'),
  right('right', 'Right aligned');

  final String id;
  final String label;
  const DisplayTextAlignment(this.id, this.label);

  static DisplayTextAlignment fromString(String? val) {
    return switch (val?.toLowerCase()) {
      'left' => DisplayTextAlignment.left,
      'right' => DisplayTextAlignment.right,
      _ => DisplayTextAlignment.center,
    };
  }
}

/// Slide animation transition types.
enum DisplayTransitionType {
  fade('fade', 'Fade (Crossfade)'),
  slide('slide', 'Slide (Push)'),
  rise('rise', 'Rise (Slide Up)'),
  zoom('zoom', 'Zoom In (Scale Up)'),
  zoomOut('zoom_out', 'Settle (Scale Down)'),
  cut('cut', 'Cut (Instant)');

  final String id;
  final String label;
  const DisplayTransitionType(this.id, this.label);

  static DisplayTransitionType fromString(String? val) {
    if (val == null) return DisplayTransitionType.fade;
    switch (val.toLowerCase().trim()) {
      case 'slide':
        return DisplayTransitionType.slide;
      case 'rise':
      case 'slide_up':
        return DisplayTransitionType.rise;
      case 'zoom':
        return DisplayTransitionType.zoom;
      case 'zoom_out':
      case 'settle':
        return DisplayTransitionType.zoomOut;
      case 'cut':
        return DisplayTransitionType.cut;
      case 'fade':
      default:
        return DisplayTransitionType.fade;
    }
  }
}

/// Browse order for the song library.
///
/// The usage shelves ("Most Used" / "Recent") keep their own order; this
/// choice applies to the full All Songs and Custom shelves. A text search
/// always ranks by relevance, so the stored order only shows once the query
/// is cleared.
enum SongSortOrder {
  title('title', 'Title (A–Z)', 'A–Z'),
  artist('artist', 'Artist (A–Z)', 'Artist'),
  mostUsed('most_used', 'Most Used', 'Most Used'),
  lastSung('last_sung', 'Last Sung', 'Last Sung');

  /// Stable storage value. Kept separate from [name] so a future rename
  /// cannot silently reset every operator's choice.
  final String id;

  /// Full name shown in the sort menu.
  final String label;

  /// Short name for the compact chip beside the shelf filters.
  final String chipLabel;

  const SongSortOrder(this.id, this.label, this.chipLabel);

  static SongSortOrder fromString(String? value) {
    return switch (value) {
      'artist' => SongSortOrder.artist,
      'most_used' => SongSortOrder.mostUsed,
      'last_sung' => SongSortOrder.lastSung,
      _ => SongSortOrder.title,
    };
  }
}

/// Content type projected on-air.
enum ContentType {
  scripture,
  song,
  media,
  splash,
  photo,
  video,
  countdown;

  static const ContentType logo = ContentType.splash;

  static ContentType fromString(String? val) {
    if (val == null) return ContentType.splash;
    switch (val) {
      case 'scripture':
        return ContentType.scripture;
      case 'song':
        return ContentType.song;
      case 'media':
        return ContentType.media;
      case 'splash':
      case 'logo':
        return ContentType.splash;
      case 'photo':
        return ContentType.photo;
      case 'video':
        return ContentType.video;
      case 'countdown':
        return ContentType.countdown;
      default:
        return ContentType.splash;
    }
  }
}
