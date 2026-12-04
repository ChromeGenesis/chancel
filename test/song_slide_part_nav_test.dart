// Guards the continuation-slide affordances for paginated song sections — the
// two things that can go wrong at runtime:
//   - a chip tap reports the 0-based sub-slide the operator actually picked
//     (an off-by-one here fires the WRONG slide on the projector);
//   - the Live Monitor preview marks the LIVE sub-slide, not "the first chip",
//     and a chip tap is swallowed instead of opening the fullscreen TV preview.
// Dropped deliberately: chip/badge/tooltip presence, chip styling (which chip is
// bold), transport-chevron visibility, "no overflow at width X" and the
// chips-on-the-preview geometry — those restate visible UI structure.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/models/models.dart';
import 'package:chancel/screens/operator/live_monitor_pane.dart';
import 'package:chancel/screens/operator/monitor/monitor_screen_preview.dart';
import 'package:chancel/services/display_sync.dart';
import 'package:chancel/widgets/glass_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

LiveSongSlidePayload _slide({
  int partIndex = 0,
  int partCount = 2,
  int sectionIndex = 2,
  int slideIndex = 4,
  int totalSlides = 9,
  String sectionName = 'Bridge',
}) => LiveSongSlidePayload(
  // Synthetic id: recordSongUsage() short-circuits on the prefix, so the test
  // never wakes the song-search worker isolate.
  songId: 'song_synthetic_part_nav',
  songTitle: 'Give Me Oil',
  songArtist: 'Joe Mettle ft. Sandra Boakye-Duah',
  sectionName: sectionName,
  lines: const ['I wanna burn for You, Jesus', 'Lord, let me burn, burn for You'],
  slideIndex: slideIndex,
  totalSlides: totalSlides,
  sectionIndex: sectionIndex,
  partIndex: partIndex,
  partCount: partCount,
);

Finder _chip(String label) => find.descendant(
  of: find.byType(SongSlidePartNav),
  matching: find.text(label),
);

void main() {
  final sync = DisplaySyncService.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    sync.setPreviewMode(false);
  });

  tearDown(() {
    sync.setPreviewMode(false);
    sync.flushPendingSave();
  });

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(1400, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
    await tester.pump();
  }

  /// Advances past DisplaySync's 800 ms persist debounce so no timer outlives
  /// the test (every setLiveSongSlide arms one).
  Future<void> flushPersist(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 1));

  group('SongSlidePartNav', () {
    testWidgets('reports the 0-based sub-slide the operator picked', (
      tester,
    ) async {
      final picked = <int>[];
      await pump(
        tester,
        SongSlidePartNav(
          partCount: 3,
          activePartIndex: 0,
          sectionLabel: 'Chorus',
          onSelectPart: picked.add,
        ),
      );

      await tester.tap(_chip('3'));
      await tester.pump();
      expect(picked, [2]);
    });
  });

  group('Live Monitor preview overlay', () {
    testWidgets('multi-part slides get chips on the preview itself', (
      tester,
    ) async {
      sync.setLiveSongSlide(_slide(partIndex: 1, partCount: 2));
      await pump(tester, LiveMonitorPane(onPrevVerse: () {}, onNextVerse: () {}));

      final nav = find.byType(SongSlidePartNav);
      expect(nav, findsOneWidget);
      expect(_chip('1'), findsOneWidget);
      expect(_chip('2'), findsOneWidget);
      // Wired to the live sub-slide: part 2 of 2, not "first chip always".
      expect(tester.widget<SongSlidePartNav>(nav).activePartIndex, 1);

      // Sits inside the confidence-monitor box, over the picture.
      final preview = tester.getRect(find.byType(MonitorScreenPreview).first);
      final pill = tester.getRect(nav);
      expect(pill.left, greaterThanOrEqualTo(preview.left));
      expect(pill.right, lessThanOrEqualTo(preview.right));
      expect(pill.bottom, lessThanOrEqualTo(preview.bottom));
      expect(tester.takeException(), isNull);

      await flushPersist(tester);
    });

    testWidgets('tapping a chip does not open the fullscreen TV preview', (
      tester,
    ) async {
      sync.setLiveSongSlide(_slide(partCount: 3));
      await pump(tester, LiveMonitorPane(onPrevVerse: () {}, onNextVerse: () {}));

      await tester.tap(_chip('2'));
      await tester.pump();

      expect(find.text('TV PREVIEW · EXACT PROJECTOR OUTPUT'), findsNothing);
      expect(tester.takeException(), isNull);

      await flushPersist(tester);
    });
  });
}
