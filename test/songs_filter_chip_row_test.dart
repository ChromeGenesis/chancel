// The Song Lyrics filter chips must stay on ONE line.
//
// The row was a Wrap because four full-width chips overflowed the library
// column on a narrow or collapsed sidebar and painted the yellow overflow
// stripes over the song list. That fixed the stripes by moving the problem
// down a line, which is worse: the operator's shelf filters were split across
// two rows exactly when the screen was tightest.
//
// "Most Used" and "Recent" now render as their existing glyphs alone — the
// word was the widest part and the icons were already distinct — with the
// label preserved as a tooltip (and therefore as the a11y name).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/screens/operator/songs/songs_view.dart';
import 'package:chancel/widgets/glass_widgets.dart';

/// Width of the Song Lyrics workspace in its tightest realistic case: the
/// operator's window is at its 1040px minimum, the sidebar is up and the Live
/// Monitor is open, leaving the center pane roughly this wide.
///
/// The library column is `Expanded(flex: 4)` against the sections pane's
/// `flex: 6` with a 12px gap, so the pane width here works out to a ~230px
/// library column — the width the filter chips actually have to fit in.
const double kTightWorkspaceWidth = 600.0;

Future<void> _pumpLibrary(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: kTightWorkspaceWidth,
          height: 900,
          child: SongsView(
            selectedSong: null,
            onSelectSong: (_) {},
            onSongAdded: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('the four filter chips stay on one line in a narrow column', (
    tester,
  ) async {
    await _pumpLibrary(tester);

    final chips = find.byType(GlassChip);
    expect(chips, findsNWidgets(4));
    final rects = [for (var i = 0; i < 4; i++) tester.getRect(chips.at(i))];

    // Compared on vertical CENTRE, not top: an icon-only chip has no text line
    // box, so its height differs from a labelled neighbour's by a pixel or two
    // (more so here, where the bundled Outfit font is unavailable and text
    // falls back to a wider face). Centres are what "same line" means, and a
    // wrapped second row would separate them by a whole chip height.
    final centres = rects.map((r) => r.center.dy).toList();
    final spread = centres.reduce((a, b) => a > b ? a : b) -
        centres.reduce((a, b) => a < b ? a : b);
    final tallest = rects.map((r) => r.height).reduce((a, b) => a > b ? a : b);

    expect(
      spread,
      lessThan(tallest / 2),
      reason: 'the shelf filters wrapped onto a second line: '
          '${centres.join(', ')}',
    );
  });

  testWidgets('Most Used and Recent are icon-only but still named', (
    tester,
  ) async {
    await _pumpLibrary(tester);

    expect(
      find.text('Most Used'),
      findsNothing,
      reason: 'the word is what pushed this row over the line',
    );
    expect(find.text('Recent'), findsNothing);

    // An icon with no text and no tooltip is an unlabelled mystery button.
    expect(find.byTooltip('Most Used'), findsOneWidget);
    expect(find.byTooltip('Recent'), findsOneWidget);

    // The counts carry the labelled chips' meaning and must stay.
    expect(find.textContaining('All Songs'), findsOneWidget);
    expect(find.textContaining('Custom'), findsOneWidget);
  });
}
