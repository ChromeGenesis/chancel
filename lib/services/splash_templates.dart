import 'package:flutter/material.dart';

import '../models/models.dart';
import 'database/app_database.dart';
import 'display_sync.dart';
import 'logger.dart';

/// Splash template catalog — the visual styles available for the church splash
/// screen, mirroring the "templates" concept of EasyWorship / ProPresenter:
/// a set of branded layouts the operator picks once in Settings and can also
/// launch straight from the Media deck mid-service.
class SplashTemplate {
  final String id;
  final String label;
  final String description;
  final IconData icon;

  const SplashTemplate({
    required this.id,
    required this.label,
    required this.description,
    required this.icon,
  });
}

typedef LogoTemplate = SplashTemplate;

const List<SplashTemplate> kSplashTemplates = [
  SplashTemplate(
    id: 'horizon',
    label: 'Facade',
    description: 'Line-drawn church elevation',
    icon: Icons.account_balance_outlined,
  ),
  SplashTemplate(
    id: 'twin_spires',
    label: 'Twin Spires',
    description: 'Twin towers flanking a gabled nave',
    icon: Icons.church_outlined,
  ),
  SplashTemplate(
    id: 'rose_window',
    label: 'Rose Window',
    description: 'Gothic arch with a tracery rose',
    icon: Icons.filter_vintage_outlined,
  ),
  SplashTemplate(
    id: 'arcade',
    label: 'Arcade',
    description: 'Stone arches beneath a gold cross',
    icon: Icons.view_week_outlined,
  ),
  SplashTemplate(
    id: 'cross_clean',
    label: 'Clean Cross',
    description: 'Geometric gold cross',
    icon: Icons.add_rounded,
  ),
  SplashTemplate(
    id: 'crest_diamond',
    label: 'Seal',
    description: 'Ringed medallion and wordmark',
    icon: Icons.workspace_premium_outlined,
  ),
  SplashTemplate(
    id: 'bold',
    label: 'Broadcast',
    description: 'Caps over a gold tagline band',
    icon: Icons.title_rounded,
  ),
  SplashTemplate(
    id: 'giving',
    label: 'Church Giving',
    description: 'Bank, QR or crypto giving for your congregation',
    icon: Icons.volunteer_activism_outlined,
  ),
];

const List<SplashTemplate> kLogoTemplates = kSplashTemplates;

SplashTemplate splashTemplateById(String id) {
  for (final t in kSplashTemplates) {
    if (t.id == id) return t;
  }
  // Legacy aliases
  if (id == 'cross' || id == 'dove') {
    return kSplashTemplates.firstWhere((t) => t.id == 'cross_clean');
  }
  // Editorial retired: saved 'clean' presets and any unknown id fall back to
  // the Facade family's first layout (always the first catalog entry).
  return kSplashTemplates.first;
}

SplashTemplate logoTemplateById(String id) => splashTemplateById(id);

/// Owns every splash template shown in the Templates deck — the built-in
/// styles plus the operator's saved custom templates.
class SplashTemplateStore extends ChangeNotifier {
  static final SplashTemplateStore instance = SplashTemplateStore._();

  List<ChurchSplashInfo> _templates = [];
  bool _loaded = false;

  // Cached defensive view (#75): List.unmodifiable allocated a fresh wrapper
  // on every read, and the getter runs inside builds. Rebuilt only when the
  // list may have changed (every mutation path calls notifyListeners).
  List<ChurchSplashInfo>? _templatesView;

  @override
  void notifyListeners() {
    _templatesView = null;
    super.notifyListeners();
  }

  /// All templates (built-ins first, then user-created), in deck order.
  List<ChurchSplashInfo> get templates =>
      _templatesView ??= List.unmodifiable(_templates);

  /// True once SQLite has been consulted (deck can render then).
  bool get isLoaded => _loaded;

  ChurchSplashInfo? byId(String id) {
    for (final t in _templates) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Single Source of Truth: resolves a ChurchSplashInfo from a template ID or alias.
  ChurchSplashInfo resolveTemplate(
    String? id, {
    String fallbackTitle = '',
    String fallbackSubtitle = '',
  }) {
    if (id != null && id.isNotEmpty) {
      final exact = byId(id) ?? byId('tpl-$id');
      if (exact != null) return exact;
    }

    if (fallbackTitle.isNotEmpty) {
      for (final t in _templates) {
        if (t.name.trim().toLowerCase() == fallbackTitle.trim().toLowerCase()) {
          if (id == null || id.isEmpty || t.template == id || t.id == id) {
            return t;
          }
        }
      }
    }

    if (id != null && id.isNotEmpty) {
      // Find by template style name
      for (final t in _templates) {
        if (t.template == id) return t;
      }
    }

    final current = DisplaySyncService.instance.state.churchSplash;
    final style = id != null && id.isNotEmpty
        ? splashTemplateById(id).id
        : current.template;
    return byId('tpl-$style') ??
        ChurchSplashInfo(
          id: id != null && id.isNotEmpty ? 'tpl-$id' : current.id,
          name: fallbackTitle.isNotEmpty ? fallbackTitle : current.name,
          tagline: fallbackSubtitle.isNotEmpty
              ? fallbackSubtitle
              : current.tagline,
          template: style,
          animation: current.animation,
          animationIntensity: current.animationIntensity,
        );
  }

  SplashTemplateStore._() {
    _load();
  }

  void _seedFromCurrentConfig() {
    final current = DisplaySyncService.instance.state.churchSplash;
    _templates = kSplashTemplates
        .map(
          (t) => ChurchSplashInfo(
            name: current.name,
            tagline: current.tagline,
            monogram: current.monogram,
            template: t.id,
            imagePath: current.imagePath,
            id: 'tpl-${t.id}',
            animation: current.animation,
            animationIntensity: current.animationIntensity,
          ),
        )
        .toList();
    if (current.id.isEmpty) {
      final applied = byId('tpl-${current.template}');
      if (applied != null) {
        DisplaySyncService.instance.updateChurchSplash(applied);
      }
    }
  }

  Future<void> _load() async {
    try {
      final db = AppDatabase.instance;
      await db.init();

      final dbTemplates = db.getAllSplashTemplates();
      final validPresetIds = kSplashTemplates.map((t) => t.id).toSet();

      if (dbTemplates.isNotEmpty) {
        // Keep valid built-ins (tpl-*) and user custom templates (custom-*)
        _templates = dbTemplates.where((t) {
          if (t.id.startsWith('tpl-')) {
            return validPresetIds.contains(t.template);
          }
          return true; // Keep user-created custom templates
        }).toList();

        // Delete obsolete built-ins from SQLite (in a single transaction)
        final obsoleteIds = dbTemplates
            .where(
              (t) =>
                  t.id.startsWith('tpl-') &&
                  !validPresetIds.contains(t.template),
            )
            .map((t) => t.id)
            .toList();
        if (obsoleteIds.isNotEmpty) {
          db.db.execute('BEGIN TRANSACTION;');
          try {
            for (final id in obsoleteIds) {
              db.deleteSplashTemplate(id);
            }
            db.db.execute('COMMIT;');
          } catch (_) {
            db.db.execute('ROLLBACK;');
            rethrow;
          }
        }

        // Ensure any newly added built-ins in kSplashTemplates exist in the database
        final existingTemplateKeys = _templates.map((t) => t.template).toSet();
        final current = DisplaySyncService.instance.state.churchSplash;
        for (final t in kSplashTemplates) {
          if (!existingTemplateKeys.contains(t.id)) {
            final newInfo = ChurchSplashInfo(
              name: current.name,
              tagline: current.tagline,
              monogram: current.monogram,
              template: t.id,
              imagePath: current.imagePath,
              id: 'tpl-${t.id}',
              animation: current.animation,
              animationIntensity: current.animationIntensity,
            );
            _templates.add(newInfo);
            db.saveSplashTemplate(newInfo, sortOrder: _templates.length - 1);
          }
        }
      } else {
        _seedFromCurrentConfig();
        db.saveAllSplashTemplates(_templates);
      }
    } catch (e) {
      Logger.error('Error loading splash templates from SQLite: $e');
      _seedFromCurrentConfig();
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  Future<void> updateTemplate(ChurchSplashInfo logo) async {
    final idx = _templates.indexWhere((l) => l.id == logo.id);
    if (idx == -1) return;
    _templates[idx] = logo;
    AppDatabase.instance.saveSplashTemplate(logo, sortOrder: idx);
    notifyListeners();
  }

  /// Creates a new saved template from [splash] (assigning a stable id) and returns it.
  Future<ChurchSplashInfo> addTemplate(ChurchSplashInfo splash) async {
    final saved = splash.copyWith(
      id: 'custom-${DateTime.now().millisecondsSinceEpoch}',
    );
    _templates.add(saved);
    AppDatabase.instance.saveSplashTemplate(
      saved,
      sortOrder: _templates.length - 1,
    );
    notifyListeners();
    return saved;
  }

  Future<void> deleteTemplate(String id) async {
    _templates.removeWhere((l) => l.id == id);
    AppDatabase.instance.deleteSplashTemplate(id);
    notifyListeners();
  }
}

typedef LogoTemplateStore = SplashTemplateStore;
