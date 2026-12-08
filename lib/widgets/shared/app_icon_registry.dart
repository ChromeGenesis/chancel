import 'package:flutter/material.dart';

/// Single source of truth for resolving icon names to Material IconData across Chancel.
class AppIconRegistry {
  AppIconRegistry._();

  static const Map<String, IconData> _registry = {
    // Stage & Agenda Presets
    'waving_hand_outlined': Icons.waving_hand_outlined,
    'volunteer_activism_outlined': Icons.volunteer_activism_outlined,
    'music_note_rounded': Icons.music_note_rounded,
    'menu_book_outlined': Icons.menu_book_outlined,
    'campaign_outlined': Icons.campaign_outlined,
    'mic_external_on_outlined': Icons.mic_external_on_outlined,
    'payments_outlined': Icons.payments_outlined,
    'favorite_border_rounded': Icons.favorite_border_rounded,
    'wine_bar_outlined': Icons.wine_bar_outlined,
    'star_border_rounded': Icons.star_border_rounded,

    // Church Identity & Branding Presets
    'church_outlined': Icons.church_outlined,
    'account_balance_outlined': Icons.account_balance_outlined,
    'auto_awesome_outlined': Icons.auto_awesome_outlined,
    'handshake_outlined': Icons.handshake_outlined,

    // Alerts & Notifications
    'child_care': Icons.child_care,
    'directions_car': Icons.directions_car,
    'notifications_active': Icons.notifications_active,
    'favorite': Icons.favorite,
    'campaign': Icons.campaign,
    'volunteer_activism': Icons.volunteer_activism,

    // Media & Timers
    'timer_outlined': Icons.timer_outlined,
    'perm_media_outlined': Icons.perm_media_outlined,
    'library_music_outlined': Icons.library_music_outlined,
    'flag_outlined': Icons.flag_outlined,
  };

  /// Resolves an icon name to its corresponding [IconData], with optional fallback.
  static IconData resolve(
    String? name, {
    IconData fallback = Icons.category_outlined,
  }) {
    if (name == null || name.isEmpty) return fallback;
    return _registry[name] ?? fallback;
  }
}
