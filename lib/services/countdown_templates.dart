import 'package:flutter/foundation.dart';

import '../models/models.dart';
import 'database/app_database.dart';
import 'logger.dart';

/// Built-in countdown presets shipped with the app.
///
/// These live here rather than in the deck so the store can seed a fresh
/// install and re-add a built-in that a newer app version introduced — the
/// same arrangement `SplashTemplateStore` uses for its layouts. Editing one is
/// a normal operator action and is persisted; the default is only ever used
/// the first time an id is missing.
final List<CountdownItem> kDefaultCountdownTemplates = [
  CountdownItem(
    id: 'pre_service_8am',
    title: 'Sunday Morning Service',
    subtitle: 'Service Begins In',
    totalSeconds: 300,
    targetTime: '08:00 AM',
    style: 'glow',
    endMessage: 'Welcome to Mcfan Outreach!',
  ),
  CountdownItem(
    id: 'debate_session_3m',
    title: 'Mcfan Outreach Debate',
    subtitle: 'Timed Presentation / Debate',
    totalSeconds: 180,
    style: 'ring',
    endMessage: "Time's Up! Next Speaker",
    countUpWhenFinished: true,
  ),
  CountdownItem(
    id: 'welcome_10m',
    title: 'Mcfan Outreach Welcome',
    subtitle: 'Starting In',
    totalSeconds: 600,
    style: 'ring',
    endMessage: 'Welcome to Grace Family',
  ),
  CountdownItem(
    id: 'prelude_15m',
    title: 'Mcfan Outreach Prelude',
    subtitle: 'Sunday Service Starting In',
    totalSeconds: 900,
    style: 'ring',
    endMessage: 'Let Us Worship',
  ),
  CountdownItem(
    id: 'sermon_30m',
    title: 'The Living Word',
    subtitle: 'Sermon Message Timer',
    totalSeconds: 1800,
    style: 'glow',
    endMessage: 'Glory to God',
  ),
  CountdownItem(
    id: 'giving_1m',
    title: 'Tithes & Offerings',
    subtitle: 'Giving With Joy',
    totalSeconds: 60,
    style: 'minimal',
    endMessage: 'God Bless You',
  ),
];

/// Owns every countdown preset shown in the Countdowns deck — the built-ins
/// plus the operator's saved custom countdowns.
///
/// This exists because the deck used to hold its presets in a hardcoded
/// `final List<CountdownItem>` field on its State. Editing one could only ever
/// reach the projector, never the list it was drawn from, so a saved edit
/// reverted the instant the broadcast notification rebuilt the grid — and was
/// gone entirely on restart.
class CountdownTemplateStore extends ChangeNotifier {
  static final CountdownTemplateStore instance = CountdownTemplateStore._();

  List<CountdownItem> _templates = [];
  bool _loaded = false;

  // Cached defensive view, mirroring SplashTemplateStore: List.unmodifiable
  // allocated a fresh wrapper on every read and this getter runs inside
  // builds. Invalidated by notifyListeners below.
  List<CountdownItem>? _templatesView;

  CountdownTemplateStore._() {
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
  List<CountdownItem> get templates =>
      _templatesView ??= List.unmodifiable(_templates);

  /// True once SQLite has been consulted (the deck can render then).
  bool get isLoaded => _loaded;

  CountdownItem? byId(String id) {
    for (final t in _templates) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Persists an edited preset. New presets (ones the store has never seen)
  /// are appended rather than dropped, so the editor does not need to care
  /// whether it is creating or editing.
  Future<void> updateTemplate(CountdownItem item) async {
    final idx = _templates.indexWhere((t) => t.id == item.id);
    if (idx == -1) {
      _templates.add(item);
      AppDatabase.instance.saveCountdownTemplate(
        item,
        sortOrder: _templates.length - 1,
      );
    } else {
      _templates[idx] = item;
      AppDatabase.instance.saveCountdownTemplate(item, sortOrder: idx);
    }
    notifyListeners();
  }

  /// Creates a new saved preset from [item] under a stable custom id.
  Future<CountdownItem> addTemplate(CountdownItem item) async {
    final saved = item.copyWith(
      id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
    );
    _templates.add(saved);
    AppDatabase.instance.saveCountdownTemplate(
      saved,
      sortOrder: _templates.length - 1,
    );
    notifyListeners();
    return saved;
  }

  Future<void> deleteTemplate(String id) async {
    _templates.removeWhere((t) => t.id == id);
    AppDatabase.instance.deleteCountdownTemplate(id);
    notifyListeners();
  }

  Future<void> _load() async {
    try {
      final db = AppDatabase.instance;
      await db.init();
      _templates = db.getAllCountdownTemplates();

      if (_templates.isEmpty) {
        _templates = List.of(kDefaultCountdownTemplates);
        db.saveAllCountdownTemplates(_templates);
      } else {
        // A newer app version can ship built-ins this install never saw.
        // Only ever ADD missing ids — never overwrite, which would silently
        // undo an operator's edit on every launch.
        final present = _templates.map((t) => t.id).toSet();
        for (final preset in kDefaultCountdownTemplates) {
          if (!present.contains(preset.id)) {
            _templates.add(preset);
            db.saveCountdownTemplate(preset, sortOrder: _templates.length - 1);
          }
        }
      }
    } catch (e) {
      Logger.error('Error loading countdown templates: $e');
      _templates = List.of(kDefaultCountdownTemplates);
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }
}
