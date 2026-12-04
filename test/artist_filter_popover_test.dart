// Behaviour tests for the artist/language filter popover — keyboard handling
// and filtering only:
//   - search field filters entries and shows "No matches"
//   - arrows move the highlight, Enter toggles THAT row (a wrong toggle filters
//     the library by the wrong artist)
//   - Space falls through to the search field instead of toggling, so
//     multi-word queries can be typed at all
//   - Tab flips the facet, Esc closes the popover
// Dropped deliberately: assertions that a tab/label/badge/opacity/backdrop looks
// a particular way ("Artists" is on screen, the panel is opaque, a tap toggles
// the row it is drawn on). Those restate visible UI structure and break on any
// cosmetic redesign while catching no defect.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/services/artist_directory.dart';
import 'package:chancel/widgets/songs/artist_filter_popover.dart';

void main() {
  late Set<String> artistSelected;
  late List<String> toggled;
  late int cleared;

  final artistEntries = const [
    ArtistEntry(name: 'Frank Edwards', matchKey: 'frank edwards', songCount: 3),
    ArtistEntry(name: 'Sinach', matchKey: 'sinach', songCount: 2),
    ArtistEntry(name: 'Minister GUC', matchKey: 'minister guc', songCount: 1),
  ];
  final languageEntries = const [
    ArtistEntry(name: 'English', matchKey: 'english', songCount: 10),
    ArtistEntry(name: 'Yoruba', matchKey: 'yoruba', songCount: 3),
    ArtistEntry(name: 'Igbo', matchKey: 'igbo', songCount: 2),
  ];

  Future<void> openPopover(
    WidgetTester tester, {
    FilterPopoverMode initialMode = FilterPopoverMode.artist,
    Set<String> languageSelected = const {},
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showArtistFilterPopover(
                context,
                artistFacet: FilterFacet(
                  entries: artistEntries,
                  selectedKeys: artistSelected,
                  onToggle: toggled.add,
                  onClearAll: () => cleared++,
                ),
                languageFacet: FilterFacet(
                  entries: languageEntries,
                  selectedKeys: languageSelected,
                  onToggle: toggled.add,
                  onClearAll: () => cleared++,
                ),
                initialMode: initialMode,
                anchorOffset: const Offset(120, 80),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  setUp(() {
    artistSelected = {};
    toggled = [];
    cleared = 0;
  });

  testWidgets('search filters entries and shows an empty state', (t) async {
    await openPopover(t);

    await t.enterText(find.byType(TextField), 'fra');
    await t.pump();
    expect(find.text('Frank Edwards'), findsOneWidget);
    expect(find.text('Sinach'), findsNothing);

    await t.enterText(find.byType(TextField), 'zzz');
    await t.pump();
    expect(find.text('No matches'), findsOneWidget);
  });

  testWidgets('arrows move the highlight and Enter toggles it', (t) async {
    await openPopover(t);

    // Highlight starts on the first row; ↓ moves it to Sinach.
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();

    expect(toggled, ['sinach']);
  });

  testWidgets('Space never toggles; multi-word queries filter', (t) async {
    await openPopover(t);

    // Space must fall through to the search field — it must NOT toggle the
    // highlighted row (that made multi-word queries impossible to type).
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    await t.pump();
    expect(toggled, isEmpty);

    // A query containing a space filters on the folded match key.
    await t.enterText(find.byType(TextField), 'minister guc');
    await t.pump();
    expect(find.text('Minister GUC'), findsOneWidget);
    expect(find.text('Frank Edwards'), findsNothing);
  });

  testWidgets('Tab flips the facet, Esc closes the popover', (t) async {
    await openPopover(t);

    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    expect(find.text('Yoruba'), findsOneWidget);

    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('Yoruba'), findsNothing);
    expect(find.text('Artists'), findsNothing);
  });
}
