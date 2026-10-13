// Covers the continuation-slide affordances added for paginated song sections:
//   - SongSlidePartNav: one chip per sub-slide, active chip marked, taps report
//     the 0-based sub-slide, chevrons only when the caller owns a transport, and
//     nothing at all for a single-slide section;
//   - the Live Monitor preview overlay: the chips sit ON the preview for a
//     multi-part live slide, are wired to the live sub-slide, and swallow their
//     own taps instead of opening the tap-to-fullscreen TV preview.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';
import 'package:rhema/screens/operator/live_monitor_pane.dart';
import 'package:rhema/screens/operator/monitor/monitor_screen_preview.dart';
import 'package:rhema/services/display_sync.dart';
import 'package:rhema/widgets/glass_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

SongItem _song(String id, int rows) => SongItem(
  id: id,
  title: 'Give Me Oil',
  artist: 'Joe Mettle ft. Sandra Boakye-Duah',
  sections: [
    SongSection(
      name: 'Bridge',
      lines: List.generate(rows, (i) => 'Line ${i + 1}'),
    ),
  ],
);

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
    testWidgets('renders one chip per sub-slide and marks the live one', (
      tester,
    ) async {
      await pump(
        tester,
        SongSlidePartNav(
          partCount: 3,
          activePartIndex: 1,
          sectionLabel: 'Chorus',
          onSelectPart: (_) {},
        ),
      );

      expect(_chip('1'), findsOneWidget);
      expect(_chip('2'), findsOneWidget);
      expect(_chip('3'), findsOneWidget);

      final active = tester.widget<Text>(_chip('2'));
      final idle = tester.widget<Text>(_chip('3'));
      expect(active.style!.fontWeight, FontWeight.w800);
      // The live chip is the filled one; the others stay quiet.
      expect(active.style!.color, isNot(idle.style!.color));
    });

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

    testWidgets('shows transport chevrons only when the caller owns one', (
      tester,
    ) async {
      await pump(
        tester,
        SongSlidePartNav(
          partCount: 2,
          activePartIndex: 0,
          sectionLabel: 'Bridge',
          onSelectPart: (_) {},
          onPrevious: () {},
          onNext: () {},
        ),
      );
      expect(find.byTooltip('Previous slide'), findsOneWidget);
      expect(find.byTooltip('Next slide'), findsOneWidget);

      await pump(
        tester,
        SongSlidePartNav(
          partCount: 2,
          activePartIndex: 0,
          sectionLabel: 'Bridge',
          onSelectPart: (_) {},
        ),
      );
      expect(find.byTooltip('Previous slide'), findsNothing);
      expect(find.byTooltip('Next slide'), findsNothing);
    });

    testWidgets('renders nothing for a single-slide section', (tester) async {
      await pump(
        tester,
        SongSlidePartNav(
          partCount: 1,
          activePartIndex: 0,
          sectionLabel: 'Verse 1',
          onSelectPart: (_) {},
        ),
      );
      expect(find.byType(SongSlidePartNav), findsOneWidget);
      expect(find.byType(Text), findsNothing);
    });
  });

  group('library tile multi-part badge', () {
    testWidgets('flags a song whose section continues on extra slides', (
      tester,
    ) async {
      // 7 rows at the 5-row default = 5 + 2, so the tile must say so. Pumped at
      // the library column's real width (~460 px) so an over-wide badge row
      // would surface as an overflow here.
      await pump(
        tester,
        SizedBox(
          width: 460,
          child: SongListTile(
            song: _song('song-1', 7),
            isSelected: false,
            onTap: () {},
          ),
        ),
      );
      expect(tester.takeException(), isNull);

      expect(find.byIcon(Icons.view_carousel_outlined), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(
        find.byTooltip(
          '1 of 1 sections continue on extra slides — 2 slides in all',
        ),
        findsOneWidget,
      );
    });

    testWidgets('leaves a song that fits one slide per section unbadged', (
      tester,
    ) async {
      await pump(
        tester,
        SizedBox(
          width: 460,
          child: SongListTile(
            song: _song('song-2', 4),
            isSelected: false,
            onTap: () {},
          ),
        ),
      );

      expect(find.byIcon(Icons.view_carousel_outlined), findsNothing);
      expect(find.text('1'), findsOneWidget);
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

    testWidgets('a single-slide section keeps the preview unchanged', (
      tester,
    ) async {
      sync.setLiveSongSlide(_slide(partCount: 1));
      await pump(tester, LiveMonitorPane(onPrevVerse: () {}, onNextVerse: () {}));

      expect(find.byType(SongSlidePartNav), findsNothing);
      expect(tester.takeException(), isNull);

      await flushPersist(tester);
    });
  });
}
