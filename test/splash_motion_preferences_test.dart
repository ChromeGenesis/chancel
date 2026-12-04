// Verifies that the splash animation style + amount are a GLOBAL operator
// preference rather than a per-preset field.
//
// The bug this pins: motion lived only on ChurchSplashInfo (and its SQLite
// row), so every path that loaded a preset — cue activation, the template
// chevrons, the editor modal — reverted it to that preset's saved value,
// usually 0 ("Off"). SplashMotionPreferences now stamps the operator's choice
// back on at the updateChurchSplash choke point.
//
// Also pinned: clamping (including NaN), that the choice is written through to
// SharedPreferences so it survives a restart, that the two setters do not
// contaminate each other, and that a set issued before the async load lands is
// not clobbered by the seed.
//
// Two redundant cases were dropped deliberately: "apply() is a no-op when the
// splash already matches" (identity of an unchanged object — no product
// behaviour) and "changing the intensity never touches the style" (already
// covered by the setIntensity persist assertions). Do not re-add either.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/models/models.dart';
import 'package:chancel/services/splash_motion_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kStorageKey = 'chancel_splash_motion_preferences';

/// A preset whose saved motion is the hostile case: motion OFF, and a
/// different style than the operator has chosen.
ChurchSplashInfo _preset({String style = 'emblem_pulse', double amount = 0}) {
  return ChurchSplashInfo(
    id: 'tpl-bold',
    name: 'Church Name',
    template: 'bold',
    animation: style,
    animationIntensity: amount,
  );
}

/// A store with [json] already saved, freshly loaded.
Future<SplashMotionPreferences> _loadedWith([String? json]) async {
  SharedPreferences.setMockInitialValues(
    json == null ? {} : {_kStorageKey: json},
  );
  final prefs = SplashMotionPreferences.createForTest();
  await prefs.init();
  return prefs;
}

/// Decodes a persisted blob the same way `SplashMotionPreferences._load` does,
/// so the round-trip assertions check the real on-disk shape.
Future<Map<String, dynamic>> _stored() async {
  final prefs = await SharedPreferences.getInstance();
  return jsonDecode(prefs.getString(_kStorageKey)!) as Map<String, dynamic>;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('normalize clamps to the supported band', () {
    expect(SplashMotionPreferences.normalize(-5), kSplashMinIntensity);
    expect(SplashMotionPreferences.normalize(99), kSplashMaxIntensity);
    expect(
      SplashMotionPreferences.normalize(double.nan),
      kSplashDefaultIntensity,
    );
    expect(SplashMotionPreferences.normalize(1.6), 1.6);
  });

  test('loads the saved preference', () async {
    final prefs = await _loadedWith('{"style":"breathe","intensity":1.6}');
    expect(prefs.style, 'breathe');
    expect(prefs.intensity, 1.6);
  });

  test("apply() stamps the global choice over a preset's stale motion",
      () async {
    final prefs = await _loadedWith('{"style":"breathe","intensity":1.6}');

    // The preset says "off / emblem_pulse". The operator's global answer wins.
    final result = prefs.apply(_preset(style: 'emblem_pulse', amount: 0));
    expect(result.animation, 'breathe');
    expect(result.animationIntensity, 1.6);

    // Non-motion fields still come from the preset.
    expect(result.template, 'bold');
    expect(result.name, 'Church Name');
  });

  test('setIntensity clamps and persists', () async {
    final prefs = await _loadedWith('{"style":"breathe","intensity":1.6}');

    await prefs.setIntensity(50);
    expect(prefs.intensity, kSplashMaxIntensity);

    // The choice must survive a restart, not just the live session.
    final stored = await _stored();
    expect(stored['intensity'], kSplashMaxIntensity);
    expect(stored['style'], 'breathe');
  });

  test('setStyle persists', () async {
    final prefs = await _loadedWith('{"style":"breathe","intensity":1.6}');

    await prefs.setStyle('drift');
    expect(prefs.style, 'drift');

    final stored = await _stored();
    expect(stored['style'], 'drift');
    expect(stored['intensity'], 1.6);
  });

  test('a set before the load finishes still wins', () async {
    // First run: no saved blob, so _load seeds from the live splash. Earlier
    // tests leave that splash on one of the deck's step values, so 1.11 is
    // deliberately off-step and cannot collide with the seed.
    SharedPreferences.setMockInitialValues({});
    final prefs = SplashMotionPreferences.createForTest();
    // Deliberately NOT awaiting init() first — this is the operator changing
    // the dropdown before the first paint. The seed must not clobber it.
    await prefs.setIntensity(1.11);
    expect(prefs.intensity, 1.11);
    final stored = await _stored();
    expect(stored['intensity'], 1.11);
  });
}