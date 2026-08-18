import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'display_sync.dart';
import 'logger.dart';

/// Logo template catalog — the visual styles available for the church logo
/// screen, mirroring the "templates" concept of EasyWorship / ProPresenter:
/// a set of branded layouts the operator picks once in Settings and can also
/// launch straight from the Media deck mid-service.
class LogoTemplate {
  final String id;
  final String label;
  final String description;
  final IconData icon;

  const LogoTemplate({
    required this.id,
    required this.label,
    required this.description,
    required this.icon,
  });
}

const List<LogoTemplate> kLogoTemplates = [
  LogoTemplate(
    id: 'emblem',
    label: 'Classic Emblem',
    description: 'Gold monogram tile with name & tagline',
    icon: Icons.church,
  ),
  LogoTemplate(
    id: 'photo',
    label: 'Church Photo',
    description: 'Your own photo with a branded name overlay',
    icon: Icons.photo_camera_back,
  ),
  LogoTemplate(
    id: 'minimal',
    label: 'Minimal Text',
    description: 'Clean centered name & tagline, no emblem',
    icon: Icons.text_fields,
  ),
  LogoTemplate(
    id: 'badge',
    label: 'Circle Badge',
    description: 'Circular gold-ring monogram medallion',
    icon: Icons.circle_outlined,
  ),
  LogoTemplate(
    id: 'banner',
    label: 'Gold Banner',
    description: 'Name on a wide gold ribbon bar',
    icon: Icons.flag,
  ),
  LogoTemplate(
    id: 'cross',
    label: 'Amber Cross',
    description: 'Cross emblem above the church name',
    icon: Icons.add,
  ),
  LogoTemplate(
    id: 'blank',
    label: 'Blank',
    description: 'Empty screen — background only',
    icon: Icons.crop_square,
  ),
];

LogoTemplate logoTemplateById(String id) {
  for (final t in kLogoTemplates) {
    if (t.id == id) return t;
  }
  // Never silently fall back to a specific layout: an unknown id means the
  // requesting side is running a different catalog version (e.g. a projector
  // window that predates a template). Rendering nothing (the blank layout)
  // is far less confusing than showing the wrong template — which is how a
  // photo used to end up rendered as the Classic Emblem.
  return kLogoTemplates.firstWhere((t) => t.id == 'blank');
}

/// Owns every logo template shown in the Logo Templates deck — the built-in
/// styles plus the operator's saved custom templates. Each template is a full
/// [ChurchLogoInfo] (name, tagline, style, monogram, photo), so editing one
/// card never affects another and a photo attached to a card stays on that
/// card. Built-ins are seeded once from the app's current logo config and the
/// whole deck persists to SharedPreferences.
class LogoTemplateStore extends ChangeNotifier {
  static final LogoTemplateStore instance = LogoTemplateStore._();

  // v2: reseeds built-ins with the photo-on-photo-and-blank rule; the v1
  // store (photo only on the last-applied style) made Blank look empty.
  static const String _storageKey = 'rhema_logo_templates_v2';

  List<ChurchLogoInfo> _templates = [];
  bool _loaded = false;

  /// All templates (built-ins first, then user-created), in deck order.
  List<ChurchLogoInfo> get templates => List.unmodifiable(_templates);

  /// True once SharedPreferences has been consulted (deck can render then).
  bool get isLoaded => _loaded;

  ChurchLogoInfo? byId(String id) {
    for (final t in _templates) {
      if (t.id == id) return t;
    }
    return null;
  }

  LogoTemplateStore._() {
    _load();
  }

  /// First-run seed: every built-in takes the app's current name/tagline/
  /// monogram, and the existing photo lands on every style that can show one
  /// (photo + blank) — so "blank with an image as background" works right
  /// after migration instead of looking empty.
  void _seedFromCurrentConfig() {
    final current = DisplaySyncService.instance.state.churchLogo;
    _templates = kLogoTemplates
        .map(
          (t) => ChurchLogoInfo(
            name: current.name,
            tagline: current.tagline,
            monogram: current.monogram,
            template: t.id,
            imagePath: (t.id == 'photo' || t.id == 'blank')
                ? current.imagePath
                : '',
            id: 'tpl-${t.id}',
          ),
        )
        .toList();
    // Legacy state (no template id yet) adopts the canonical config of the
    // style it's already showing, so deck, monitor and projector agree.
    if (current.id.isEmpty) {
      final applied = byId('tpl-${current.template}');
      if (applied != null) {
        DisplaySyncService.instance.updateChurchLogo(applied);
      }
    }
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_storageKey);
      if (saved != null) {
        final List<dynamic> list = json.decode(saved);
        final loaded = list
            .map((e) => ChurchLogoInfo.fromJson(e as Map<String, dynamic>))
            .where((l) => l.id.isNotEmpty)
            .toList();
        _templates = loaded.isNotEmpty ? loaded : _seedAndGet();
      } else {
        _templates = _seedAndGet();
      }
    } catch (e) {
      Logger.error('Error loading logo templates: $e');
      _templates = _seedAndGet();
    }
    _loaded = true;
    notifyListeners();
  }

  List<ChurchLogoInfo> _seedAndGet() {
    _seedFromCurrentConfig();
    return _templates;
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey,
        json.encode(_templates.map((l) => l.toJson()).toList()),
      );
    } catch (e) {
      Logger.error('Error saving logo templates: $e');
    }
  }

  Future<void> updateTemplate(ChurchLogoInfo logo) async {
    final idx = _templates.indexWhere((l) => l.id == logo.id);
    if (idx == -1) return;
    _templates[idx] = logo;
    await _save();
    notifyListeners();
  }

  /// Creates a new saved template from [logo] (assigning a stable id) and
  /// returns the stored copy.
  Future<ChurchLogoInfo> addTemplate(ChurchLogoInfo logo) async {
    final saved = logo.copyWith(
      id: 'custom-${DateTime.now().millisecondsSinceEpoch}',
    );
    _templates.add(saved);
    await _save();
    notifyListeners();
    return saved;
  }

  Future<void> deleteTemplate(String id) async {
    _templates.removeWhere((l) => l.id == id);
    await _save();
    notifyListeners();
  }
}
