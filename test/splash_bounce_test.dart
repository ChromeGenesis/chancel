// Splash Bounce is the one splash motion whose amplitude is derived rather
// than fixed: it travels the free margin around the splash so the artwork
// reaches the edge of the projection and stops there. On the projector the
// splash is laid out inside a FittedBox with UNBOUNDED constraints, so the
// stage has to be handed in — without it the old code fell back to a ±10px
// roam, which is what made the bounce look like a twitch inside an invisible
// box far smaller than the screen.
//
// Note: these are NOT the legibility/layout screenshots other projector tests
// used to carry. The amplitude here is arithmetic — half the free margin,
// clamped, with a 3 %-of-stage fallback for oversized content — so a change in
// it is a real behaviour change, not a restyled screenshot. Keep them.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/widgets/splash/splash_ambient_animation.dart';

/// Offsets the wrapper applied in the frame that just rendered.
Offset _offset(WidgetTester tester) {
  final transform = tester.widget<Transform>(find.byType(Transform).first);
  final t = transform.transform.getTranslation();
  return Offset(t.x, t.y);
}

/// Pumps a bounce on [stage] around a [content] splash and lands on the frame
/// where the horizontal triangle wave sits at its peak, so dx is the full
/// travel for that axis.
Future<void> _pumpAtPeak(
  WidgetTester tester, {
  required Size stage,
  required Size content,
}) async {
  // Wider than any content the tests ask for: a child clipped by the window
  // would be measured at the window's size instead of its own.
  tester.view.physicalSize = const Size(1600, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SplashAmbientAnimation(
            style: SplashMotionStyle.bounce,
            stageSize: stage,
            child: SizedBox(width: content.width, height: content.height),
          ),
        ),
      ),
    ),
  );
  // First frame measures the content; then advance to 1.75s, where
  // elapsedSec / 7 lands exactly on the triangle wave's peak.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 1750));
}

void main() {
  testWidgets('travels half the free margin, so the splash reaches the edge', (
    tester,
  ) async {
    await _pumpAtPeak(
      tester,
      stage: const Size(1000, 500),
      content: const Size(200, 100),
    );

    // (1000 - 200) / 2 and (500 - 100) / 2 on the forward peak.
    expect(_offset(tester).dx, closeTo(400, 1.0));
    expect(_offset(tester).dy, isNot(0));
  });

  testWidgets('a larger splash travels less, never past the edge', (
    tester,
  ) async {
    await _pumpAtPeak(
      tester,
      stage: const Size(1000, 500),
      content: const Size(600, 400),
    );

    // (1000 - 600) / 2: the splash's own edge lands on the stage's edge.
    expect(_offset(tester).dx, closeTo(200, 1.0));
    expect(_offset(tester).dx.abs(), lessThanOrEqualTo(200));
  });

  testWidgets('a splash wider than its stage does not fly off', (tester) async {
    await _pumpAtPeak(
      tester,
      stage: const Size(1000, 500),
      content: const Size(1400, 900),
    );

    // Oversized content keeps a small, safe wobble (3% of the stage) instead
    // of either stopping dead or crossing the projection.
    expect(_offset(tester).dx, closeTo(30, 1.0));
  });

  test('the Burn-in Saver style is gone', () {
    expect(
      SplashMotionStyle.values.map((s) => s.id),
      isNot(contains('burn_in')),
    );
    // A splash still carrying the retired id must not be left without motion;
    // it falls back to a surviving style.
    expect(SplashMotionStyle.fromId('burn_in'), isNot(isNull));
  });
}
