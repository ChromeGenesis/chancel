import 'package:flutter/material.dart';

import '../models/models.dart';
import 'database/app_database.dart';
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
    label: 'Emblem',
    description: 'Gold-framed logo with typography and tagline',
    icon: Icons.shield_outlined,
  ),
  LogoTemplate(
    id: 'giving',
    label: 'First Bank Giving',
    description:
        'First Bank tithes & offerings card with account numbers & USSD',
    icon: Icons.account_balance_outlined,
  ),
  LogoTemplate(
    id: 'welcome',
    label: 'Welcome',
    description: 'Warm greeting layout for guests and pre-service',
    icon: Icons.celebration_outlined,
  ),
  LogoTemplate(
    id: 'photo',
    label: 'Photo',
    description: 'Photo card with monogram and church details',
    icon: Icons.photo_outlined,
  ),
  LogoTemplate(
    id: 'clean',
    label: 'Clean',
    description: 'Minimalist logo with subtitle for modern sanctuaries',
    icon: Icons.crop_square_outlined,
  ),
  LogoTemplate(
    id: 'blank',
    label: 'Blank / Picture Only',
    description:
        'Pure background image with zero text overlays — perfect for custom flyer graphics',
    icon: Icons.image_outlined,
  ),
  LogoTemplate(
    id: 'bold',
    label: 'Bold Gold',
    description: 'Grand golden emblem for major conferences & vigils',
    icon: Icons.workspace_premium_outlined,
  ),
];

LogoTemplate logoTemplateById(String id) {
  for (final t in kLogoTemplates) {
    if (t.id == id) return t;
  }
  // Legacy aliases
  if (id == 'cross' || id == 'dove') {
    return kLogoTemplates.firstWhere((t) => t.id == 'emblem');
  }
  return kLogoTemplates.firstWhere((t) => t.id == 'blank');
}

/// Owns every logo template shown in the Logo Templates deck — the built-in
/// styles plus the operator's saved custom templates. Each template is a full
/// [ChurchLogoInfo] (name, tagline, style, monogram, photo), so editing one
/// card never affects another and a photo attached to a card stays on that
/// card. Built-ins are seeded once from the app's current logo config and the
/// whole deck persists to AppDatabase.
class LogoTemplateStore extends ChangeNotifier {
  static final LogoTemplateStore instance = LogoTemplateStore._();

  List<ChurchLogoInfo> _templates = [];
  bool _loaded = false;

  /// All templates (built-ins first, then user-created), in deck order.
  List<ChurchLogoInfo> get templates => List.unmodifiable(_templates);

  /// True once SQLite has been consulted (deck can render then).
  bool get isLoaded => _loaded;

  ChurchLogoInfo? byId(String id) {
    for (final t in _templates) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Single Source of Truth: resolves a ChurchLogoInfo from a template ID or alias.
  ChurchLogoInfo resolveTemplate(String? id, {String fallbackTitle = '', String fallbackSubtitle = ''}) {
    if (id != null && id.isNotEmpty) {
      final exact = byId(id) ?? byId('tpl-$id');
      if (exact != null) return exact;

      // Find by template style name
      for (final t in _templates) {
        if (t.template == id) return t;
      }
    }

    final current = DisplaySyncService.instance.state.churchLogo;
    final style = id != null && id.isNotEmpty ? logoTemplateById(id).id : current.template;
    return byId('tpl-$style') ??
        ChurchLogoInfo(
          id: id != null && id.isNotEmpty ? 'tpl-$id' : current.id,
          name: fallbackTitle.isNotEmpty ? fallbackTitle : current.name,
          tagline: fallbackSubtitle.isNotEmpty ? fallbackSubtitle : current.tagline,
          template: style,
        );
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
      final db = AppDatabase.instance;
      await db.init();

      final dbTemplates = db.getAllLogoTemplates();
      if (dbTemplates.isNotEmpty) {
        _templates = dbTemplates;
      } else {
        _seedFromCurrentConfig();
        db.saveAllLogoTemplates(_templates);
      }
    } catch (e) {
      Logger.error('Error loading logo templates from SQLite: $e');
      _seedFromCurrentConfig();
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  Future<void> updateTemplate(ChurchLogoInfo logo) async {
    final idx = _templates.indexWhere((l) => l.id == logo.id);
    if (idx == -1) return;
    _templates[idx] = logo;
    AppDatabase.instance.saveLogoTemplate(logo, sortOrder: idx);
    notifyListeners();
  }

  /// Creates a new saved template from [logo] (assigning a stable id) and
  /// returns the stored copy.
  Future<ChurchLogoInfo> addTemplate(ChurchLogoInfo logo) async {
    final saved = logo.copyWith(
      id: 'custom-${DateTime.now().millisecondsSinceEpoch}',
    );
    _templates.add(saved);
    AppDatabase.instance.saveLogoTemplate(saved, sortOrder: _templates.length - 1);
    notifyListeners();
    return saved;
  }

  Future<void> deleteTemplate(String id) async {
    _templates.removeWhere((l) => l.id == id);
    AppDatabase.instance.deleteLogoTemplate(id);
    notifyListeners();
  }
}
