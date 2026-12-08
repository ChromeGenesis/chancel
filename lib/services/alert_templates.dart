import 'package:flutter/foundation.dart';

import '../models/models.dart';
import 'database/app_database.dart';
import 'logger.dart';

/// Built-in alert presets shipped with the app.
///
/// See `kDefaultCountdownTemplates` for why the defaults live with the store
/// rather than in the deck.
final List<AlertItem> kDefaultAlertTemplates = [
  AlertItem(
    id: 'nursery_call',
    text: 'Parent of Child #402 is requested in the nursery immediately.',
    category: 'Nursery',
    iconName: 'child_care',
    style: 'amber',
    speed: 'normal',
    loopCount: 0,
  ),
  AlertItem(
    id: 'vehicle_notice',
    text:
        'Vehicle with license plate [XYZ-9876] has headlights left on in the parking lot.',
    category: 'Vehicle',
    iconName: 'directions_car',
    style: 'crimson',
    speed: 'normal',
    loopCount: 3,
  ),
  AlertItem(
    id: 'tithes_giving',
    text:
        'Tithes & Offerings can be given securely online via Mcfan App, Church Center, or Sanctuary Giving Boxes.',
    category: 'Giving',
    iconName: 'volunteer_activism',
    style: 'emerald',
    speed: 'normal',
    loopCount: 2,
  ),
  AlertItem(
    id: 'sanctuary_notice',
    text:
        'Welcome to Mcfan Outreach — Please ensure all mobile devices and ringers are silenced during service.',
    category: 'Notice',
    iconName: 'notifications_active',
    style: 'midnight',
    speed: 'normal',
    loopCount: 2,
  ),
  AlertItem(
    id: 'ushers_meeting',
    text:
        'All Ministers, Ushers, and Media Team members please meet in Room 104 following the benediction.',
    category: 'Urgent',
    iconName: 'campaign',
    style: 'crimson',
    speed: 'fast',
    loopCount: 2,
  ),
  AlertItem(
    id: 'prayer_altar',
    text:
        'The Pastoral Prayer Ministry is available at the altar for prayer and anointing immediately following service.',
    category: 'Welcome',
    iconName: 'favorite',
    style: 'purple',
    speed: 'normal',
    loopCount: 2,
  ),
];

/// Owns every alert preset shown in the Alerts deck — the built-ins plus the
/// operator's saved custom alerts.
///
/// The alerts deck used to keep its presets in a hardcoded field on its State
/// and "save" only into that list, so edits survived a tab switch within the
/// session but were lost on restart. This persists them.
class AlertTemplateStore extends ChangeNotifier {
  static final AlertTemplateStore instance = AlertTemplateStore._();

  List<AlertItem> _templates = [];
  bool _loaded = false;

  // Cached defensive view, mirroring SplashTemplateStore.
  List<AlertItem>? _templatesView;

  AlertTemplateStore._() {
    _initFuture = _load();
  }

  late final Future<void> _initFuture;

  /// Completes once SQLite has been read (or the built-ins seeded). Awaitable
  /// so startup work and tests do not race the first frame.
  Future<void> init() => _initFuture;

  @override
  void notifyListeners() {
    _templatesView = null;
    super.notifyListeners();
  }

  /// All presets (built-ins first, then operator-created), in deck order.
  List<AlertItem> get templates =>
      _templatesView ??= List.unmodifiable(_templates);

  bool get isLoaded => _loaded;

  AlertItem? byId(String id) {
    for (final t in _templates) {
      if (t.id == id) return t;
    }
    return null;
  }

  Future<void> updateTemplate(AlertItem item) async {
    final idx = _templates.indexWhere((t) => t.id == item.id);
    if (idx == -1) {
      _templates.add(item);
      AppDatabase.instance.saveAlertTemplate(
        item,
        sortOrder: _templates.length - 1,
      );
    } else {
      _templates[idx] = item;
      AppDatabase.instance.saveAlertTemplate(item, sortOrder: idx);
    }
    notifyListeners();
  }

  Future<AlertItem> addTemplate(AlertItem item) async {
    final saved = item.copyWith(
      id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
    );
    _templates.add(saved);
    AppDatabase.instance.saveAlertTemplate(
      saved,
      sortOrder: _templates.length - 1,
    );
    notifyListeners();
    return saved;
  }

  Future<void> deleteTemplate(String id) async {
    _templates.removeWhere((t) => t.id == id);
    AppDatabase.instance.deleteAlertTemplate(id);
    notifyListeners();
  }

  Future<void> _load() async {
    try {
      final db = AppDatabase.instance;
      await db.init();
      _templates = db.getAllAlertTemplates();

      if (_templates.isEmpty) {
        _templates = List.of(kDefaultAlertTemplates);
        db.saveAllAlertTemplates(_templates);
      } else {
        // Only ADD missing built-in ids; overwriting here would discard an
        // operator's edit on every launch.
        final present = _templates.map((t) => t.id).toSet();
        for (final preset in kDefaultAlertTemplates) {
          if (!present.contains(preset.id)) {
            _templates.add(preset);
            db.saveAlertTemplate(preset, sortOrder: _templates.length - 1);
          }
        }
      }
    } catch (e) {
      Logger.error('Error loading alert templates: $e');
      _templates = List.of(kDefaultAlertTemplates);
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }
}
