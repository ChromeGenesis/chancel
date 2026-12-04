import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:screen_retriever/screen_retriever.dart';

import 'package:chancel/services/display_service.dart';

/// Linux projector targeting depends on distinguishing monitors.
///
/// `screen_retriever_linux` reports `id: ""` for every monitor, so the
/// previous id-based comparisons treated all displays as one: the Choose
/// Screen dialog labelled both "Console" and `_isExternalTarget` stayed
/// false, so projecting to the second screen silently did nothing. The
/// identity helper falls back to desktop geometry on Linux and keeps real
/// ids on Windows/macOS.
void main() {
  Display display({
    String id = '',
    double x = 0,
    double y = 0,
    double w = 1366,
    double h = 768,
  }) =>
      Display(
        id: id,
        name: 'monitor',
        size: Size(w, h),
        visiblePosition: Offset(x, y),
        visibleSize: Size(w, h),
        scaleFactor: 1,
      );

  group('displayIdentity', () {
    test('uses the platform id when the platform reports one', () {
      expect(displayIdentity(display(id: 'DISPLAY2')), 'DISPLAY2');
      expect(
        displayIdentity(display(id: 'a')) == displayIdentity(display(id: 'b')),
        isFalse,
      );
    });

    test('distinguishes the two Linux monitors by geometry', () {
      final console = display(id: '', x: 0, y: 0, w: 1366, h: 768);
      final projector = display(id: '', x: 1366, y: 0, w: 1920, h: 1080);

      expect(displayIdentity(console), isNot(displayIdentity(projector)));
    });

    test('same monitor scanned twice keeps one identity', () {
      final first = display(id: '', x: 1366, y: 0, w: 1920, h: 1080);
      final second = display(id: '', x: 1366, y: 0, w: 1920, h: 1080);

      expect(displayIdentity(first), displayIdentity(second));
    });

    test('mirrored monitors share an identity (same pixels)', () {
      final mirrored = display(id: '', x: 0, y: 0, w: 1920, h: 1080);
      final primary = display(id: '', x: 0, y: 0, w: 1920, h: 1080);

      expect(displayIdentity(mirrored), displayIdentity(primary));
    });

    test('an empty id with no position still yields a usable key', () {
      final noPosition = Display(
        id: '',
        size: const Size(800, 600),
        visiblePosition: null,
      );

      expect(displayIdentity(noPosition), 'geom:0,0|800x600');
    });
  });
}
