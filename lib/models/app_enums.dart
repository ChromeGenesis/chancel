import 'package:flutter/material.dart';

/// Screen presentation themes / backgrounds.
enum DisplayPresetType {
  vantablack('vantablack', 'Vantablack'),
  midnight('midnight', 'Midnight Gold'),
  navy('navy', 'Navy Sanctuary'),
  emerald('emerald', 'Emerald Grace'),
  crimson('crimson', 'Crimson'),
  transparent('transparent', 'Transparent (OBS)');

  final String id;
  final String label;
  const DisplayPresetType(this.id, this.label);

  static DisplayPresetType fromString(String? val) {
    if (val == null) return DisplayPresetType.midnight;
    switch (val.toLowerCase().trim()) {
      case 'vantablack':
        return DisplayPresetType.vantablack;
      case 'midnight':
        return DisplayPresetType.midnight;
      case 'navy':
        return DisplayPresetType.navy;
      case 'emerald':
        return DisplayPresetType.emerald;
      case 'crimson':
        return DisplayPresetType.crimson;
      case 'transparent':
        return DisplayPresetType.transparent;
      default:
        return DisplayPresetType.midnight;
    }
  }
}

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

/// Alert categories.
enum AlertCategory {
  notice('Notice', 'campaign', 'amber'),
  nursery('Nursery', 'child_care', 'amber'),
  vehicle('Vehicle', 'directions_car', 'crimson'),
  urgent('Urgent', 'notifications_active', 'crimson'),
  giving('Giving', 'volunteer_activism', 'emerald'),
  welcome('Welcome', 'favorite', 'purple'),
  general('General', 'info', 'amber');

  final String label;
  final String defaultIcon;
  final String defaultStyle;
  const AlertCategory(this.label, this.defaultIcon, this.defaultStyle);

  static AlertCategory fromString(String? val) {
    if (val == null) return AlertCategory.notice;
    switch (val.toLowerCase().trim()) {
      case 'notice':
        return AlertCategory.notice;
      case 'nursery':
        return AlertCategory.nursery;
      case 'vehicle':
        return AlertCategory.vehicle;
      case 'urgent':
        return AlertCategory.urgent;
      case 'giving':
        return AlertCategory.giving;
      case 'welcome':
        return AlertCategory.welcome;
      case 'general':
        return AlertCategory.general;
      default:
        return AlertCategory.notice;
    }
  }
}

/// Alert visual color styling themes.
enum AlertStyle {
  amber('amber', 'Amber Gold', Color(0xFFF59E0B)),
  crimson('crimson', 'Crimson Red', Color(0xFFEF4444)),
  emerald('emerald', 'Emerald Green', Color(0xFF10B981)),
  midnight('midnight', 'Midnight Cyan', Color(0xFF38BDF8)),
  purple('purple', 'Royal Purple', Color(0xFFA855F7));

  final String id;
  final String label;
  final Color color;
  const AlertStyle(this.id, this.label, this.color);

  static AlertStyle fromString(String? val) {
    if (val == null) return AlertStyle.amber;
    switch (val.toLowerCase().trim()) {
      case 'crimson':
      case 'urgent':
      case 'red':
        return AlertStyle.crimson;
      case 'emerald':
      case 'green':
        return AlertStyle.emerald;
      case 'midnight':
      case 'blue':
        return AlertStyle.midnight;
      case 'purple':
        return AlertStyle.purple;
      case 'amber':
      case 'gold':
      default:
        return AlertStyle.amber;
    }
  }
}

/// Alert scroll marquee speed.
enum AlertSpeed {
  slow('slow', 'Slow (1.0x)', 45.0),
  normal('normal', 'Normal (1.5x)', 65.0),
  fast('fast', 'Fast (2.0x)', 90.0);

  final String id;
  final String label;
  final double pixelsPerSecond;
  const AlertSpeed(this.id, this.label, this.pixelsPerSecond);

  static AlertSpeed fromString(String? val) {
    if (val == null) return AlertSpeed.normal;
    switch (val.toLowerCase().trim()) {
      case 'slow':
        return AlertSpeed.slow;
      case 'fast':
        return AlertSpeed.fast;
      case 'normal':
      default:
        return AlertSpeed.normal;
    }
  }
}

/// Countdown visual styles.
enum CountdownStyle {
  glow('glow', 'Linear Glow', Icons.linear_scale),
  ring('ring', 'Circular Ring', Icons.timelapse_outlined),
  sanctuary('sanctuary', 'Linear Royal', Icons.church_outlined),
  minimal('minimal', 'Minimal Clean', Icons.hourglass_empty_outlined);

  final String id;
  final String label;
  final IconData icon;
  const CountdownStyle(this.id, this.label, this.icon);

  static CountdownStyle fromString(String? val) {
    if (val == null) return CountdownStyle.glow;
    switch (val.toLowerCase().trim()) {
      case 'ring':
        return CountdownStyle.ring;
      case 'sanctuary':
        return CountdownStyle.sanctuary;
      case 'minimal':
        return CountdownStyle.minimal;
      case 'glow':
      default:
        return CountdownStyle.glow;
    }
  }
}

/// Media slide types.
enum MediaType {
  slide('slide', 'Announcement Slide'),
  gradientArt('gradient-art', 'Gradient Artwork'),
  image('image', 'Image Media');

  final String id;
  final String label;
  const MediaType(this.id, this.label);

  static MediaType fromString(String? val) {
    if (val == null) return MediaType.slide;
    switch (val.toLowerCase().trim()) {
      case 'gradient-art':
        return MediaType.gradientArt;
      case 'image':
        return MediaType.image;
      case 'slide':
      default:
        return MediaType.slide;
    }
  }
}

/// Church logo layout templates.
enum ChurchLogoTemplate {
  emblem('emblem', 'Emblem', Icons.shield_outlined),
  giving('giving', 'First Bank Giving', Icons.account_balance_outlined),
  welcome('welcome', 'Welcome', Icons.celebration_outlined),
  photo('photo', 'Photo', Icons.photo_outlined),
  clean('clean', 'Clean', Icons.crop_square_outlined),
  blank('blank', 'Blank / Picture Only', Icons.crop_portrait_outlined);

  final String id;
  final String label;
  final IconData icon;
  const ChurchLogoTemplate(this.id, this.label, this.icon);

  static ChurchLogoTemplate fromString(String? val) {
    if (val == null) return ChurchLogoTemplate.emblem;
    switch (val.toLowerCase().trim()) {
      case 'giving':
        return ChurchLogoTemplate.giving;
      case 'welcome':
        return ChurchLogoTemplate.welcome;
      case 'photo':
        return ChurchLogoTemplate.photo;
      case 'clean':
        return ChurchLogoTemplate.clean;
      case 'blank':
        return ChurchLogoTemplate.blank;
      case 'emblem':
      default:
        return ChurchLogoTemplate.emblem;
    }
  }
}
