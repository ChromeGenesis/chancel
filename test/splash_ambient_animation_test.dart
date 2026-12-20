import 'package:chancel/widgets/splash/splash_ambient_animation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(SplashMotionStyle style, double intensity) {
  return MaterialApp(
    home: Scaffold(
      body: SplashAmbientAnimation(
        style: style,
        intensity: intensity,
        child: const SizedBox(width: 80, height: 40),
      ),
    ),
  );
}

void main() {
  testWidgets('zero intensity runs no animation ticker', (tester) async {
    await tester.pumpWidget(_wrap(SplashMotionStyle.float, 0));
    await tester.pump();

    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('emblem-targeted styles never tick the whole splash', (
    tester,
  ) async {
    for (final style in [
      SplashMotionStyle.emblemPulse,
      SplashMotionStyle.heartbeat,
    ]) {
      await tester.pumpWidget(_wrap(style, 1));
      await tester.pump();

      expect(
        tester.binding.transientCallbackCount,
        0,
        reason: '${style.id} must not run the ambient wrapper',
      );
    }
  });

  testWidgets('the ambient ticker starts and stops with intensity changes', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(SplashMotionStyle.breathe, 1));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, greaterThan(0));

    await tester.pumpWidget(_wrap(SplashMotionStyle.breathe, 0));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(const SizedBox());
  });
}
