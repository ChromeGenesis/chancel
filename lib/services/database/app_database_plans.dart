part of 'app_database.dart';

/// Service-plan, cue, and preset-template CRUD, split from the main
/// [AppDatabase] file. An extension keeps the call sites unchanged
/// (`AppDatabase.instance.getAllPlans()` etc.).
extension AppDatabasePlans on AppDatabase {
  // ── Service Plans & Cues CRUD Operations ──────────────────────────────────

  List<ServicePlan> getAllPlans() {
    if (_db == null) return [];

    try {
      final plansResult = _db!.select(
        'SELECT id, title, theme, leader, date, created_at, updated_at FROM service_plans ORDER BY updated_at DESC;',
      );

      // One pass over ALL cues, grouped in memory — the old loop ran one
      // SELECT per plan (getAllPlans is called twice at startup: after open
      // and again after seeding).
      final cuesByPlan = <String, List<Map<String, Object?>>>{};
      for (final cRow in _db!.select(
        'SELECT id, plan_id, type, title, subtitle, duration_minutes, notes, is_completed, payload_json FROM service_cues ORDER BY sort_order ASC;',
      )) {
        cuesByPlan.putIfAbsent(cRow['plan_id'] as String, () => []).add(cRow);
      }

      final List<ServicePlan> plans = [];
      for (final row in plansResult) {
        final planId = row['id'] as String;

        final items = (cuesByPlan[planId] ?? const <Map<String, Object?>>[])
            .map((cRow) {
              Map<String, dynamic> payload = {};
              final payloadStr = cRow['payload_json'] as String?;
              if (payloadStr != null && payloadStr.isNotEmpty) {
                try {
                  payload = json.decode(payloadStr) as Map<String, dynamic>;
                } catch (_) {}
              }

              return ServiceCueItem(
                id: cRow['id'] as String,
                type: ServiceCueType.fromString(cRow['type'] as String?),
                title: cRow['title'] as String,
                subtitle: (cRow['subtitle'] as String?) ?? '',
                durationMinutes: (cRow['duration_minutes'] as int?) ?? 5,
                notes: (cRow['notes'] as String?) ?? '',
                isCompleted: (cRow['is_completed'] as int? ?? 0) == 1,
                payload: payload,
              );
            })
            .toList();

        plans.add(
          ServicePlan(
            id: planId,
            title: row['title'] as String,
            theme: (row['theme'] as String?) ?? '',
            leader: (row['leader'] as String?) ?? '',
            date: (row['date'] as String?) ?? '',
            createdAtEpochMs: (row['created_at'] as int?) ?? 0,
            updatedAtEpochMs: (row['updated_at'] as int?) ?? 0,
            items: items,
          ),
        );
      }

      return plans;
    } catch (e) {
      Logger.error('AppDatabase.getAllPlans error: $e');
      return [];
    }
  }

  // Cached prepared statements for savePlan (#78): it runs per cue edit, so
  // preparing + closing the upserts on every call wasted work. The statements
  // are immutable SQL reused with fresh bindings each call. Note: AppDatabase
  // has no close method (the connection lives for the process lifetime), so
  // there is no finalize-on-close hook; the statements die with the DB.
  static PreparedStatement? _planUpsertStmt;
  static PreparedStatement? _cueUpsertStmt;

  void savePlan(ServicePlan plan) {
    if (_db == null) return;

    _db!.execute('BEGIN TRANSACTION;');
    try {
      final planStmt = _planUpsertStmt ??= _db!.prepare('''
        INSERT OR REPLACE INTO service_plans (id, title, theme, leader, date, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?);
      ''');

      planStmt.execute([
        plan.id,
        plan.title,
        plan.theme,
        plan.leader,
        plan.date,
        plan.createdAtEpochMs,
        plan.updatedAtEpochMs,
      ]);

      // Diff against the stored cue rows and write only what changed. Cue
      // mutations used to DELETE + re-INSERT every row of the plan, so even
      // a single notes edit cost O(plan size) — this keeps writes
      // proportional to the actual change (reorders still rewrite most rows'
      // sort_order, but those are rare drag actions).
      final existing = _db!.select(
        'SELECT id, type, title, subtitle, duration_minutes, notes, is_completed, payload_json, sort_order FROM service_cues WHERE plan_id = ?;',
        [plan.id],
      );
      final existingById = {
        for (final row in existing) row['id'] as String: row,
      };

      final upsertStmt = _cueUpsertStmt ??= _db!.prepare('''
        INSERT OR REPLACE INTO service_cues (id, plan_id, type, title, subtitle, duration_minutes, notes, is_completed, payload_json, sort_order)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
      ''');

      final keptIds = <String>{};
      for (int i = 0; i < plan.items.length; i++) {
        final cue = plan.items[i];
        keptIds.add(cue.id);
        final payloadJson = json.encode(cue.payload);
        final row = existingById[cue.id];
        final unchanged =
            row != null &&
            row['type'] == cue.type.name &&
            row['title'] == cue.title &&
            row['subtitle'] == cue.subtitle &&
            row['duration_minutes'] == cue.durationMinutes &&
            row['notes'] == cue.notes &&
            (row['is_completed'] as int? ?? 0) == (cue.isCompleted ? 1 : 0) &&
            row['payload_json'] == payloadJson &&
            row['sort_order'] == i;
        if (unchanged) continue;
        upsertStmt.execute([
          cue.id,
          plan.id,
          cue.type.name,
          cue.title,
          cue.subtitle,
          cue.durationMinutes,
          cue.notes,
          cue.isCompleted ? 1 : 0,
          payloadJson,
          i,
        ]);
      }

      for (final row in existing) {
        final id = row['id'] as String;
        if (!keptIds.contains(id)) {
          _db!.execute('DELETE FROM service_cues WHERE id = ?;', [id]);
        }
      }

      _db!.execute('COMMIT;');
    } catch (e) {
      _db!.execute('ROLLBACK;');
      Logger.error('AppDatabase.savePlan error for ${plan.id}: $e');
      rethrow;
    }
  }

  void deletePlan(String planId) {
    if (_db == null) return;
    try {
      _db!.execute('DELETE FROM service_plans WHERE id = ?;', [planId]);
    } catch (e) {
      Logger.error('AppDatabase.deletePlan error for $planId: $e');
    }
  }

  // ── Cue Presets & Templates Operations ───────────────────────────────────

  // Preset cache (#54): the cue pickers call getPresets from build(), so
  // every rebuild of a stage/countdown/splash/alert picker ran a synchronous
  // SELECT. Load once, serve filtered copies from memory; savePreset busts it.
  static List<PresetTemplateItem>? _presetCache;

  List<PresetTemplateItem> getPresets({ServiceCueType? type}) {
    final cache = _presetCache ??= _loadAllPresets();
    if (type == null) return List.of(cache);
    return cache.where((p) => p.type == type).toList();
  }

  List<PresetTemplateItem> _loadAllPresets() {
    if (_db == null) return [];

    try {
      final ResultSet result = _db!.select(
        'SELECT id, type, title, subtitle, duration_minutes, icon_name, payload_json, sort_order FROM cue_presets ORDER BY sort_order ASC;',
      );

      return result.map((row) {
        Map<String, dynamic> payload = {};
        final payloadStr = row['payload_json'] as String?;
        if (payloadStr != null && payloadStr.isNotEmpty) {
          try {
            payload = json.decode(payloadStr) as Map<String, dynamic>;
          } catch (_) {}
        }

        return PresetTemplateItem(
          id: row['id'] as String,
          type: ServiceCueType.fromString(row['type'] as String?),
          title: row['title'] as String,
          subtitle: (row['subtitle'] as String?) ?? '',
          durationMinutes: (row['duration_minutes'] as int?) ?? 5,
          iconName: (row['icon_name'] as String?) ?? '',
          payload: payload,
          sortOrder: (row['sort_order'] as int?) ?? 0,
        );
      }).toList();
    } catch (e) {
      Logger.error('AppDatabase.getPresets error: $e');
      return [];
    }
  }

  void savePreset(PresetTemplateItem preset) {
    if (_db == null) return;
    try {
      final stmt = _db!.prepare('''
        INSERT OR REPLACE INTO cue_presets (id, type, title, subtitle, duration_minutes, icon_name, payload_json, sort_order)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?);
      ''');
      stmt.execute([
        preset.id,
        preset.type.name,
        preset.title,
        preset.subtitle,
        preset.durationMinutes,
        preset.iconName,
        json.encode(preset.payload),
        preset.sortOrder,
      ]);
      stmt.close();
      _presetCache = null;
    } catch (e) {
      Logger.error('AppDatabase.savePreset error: $e');
    }
  }
}
