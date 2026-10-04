// Widget tests for the artist/language filter popover:
//   - opens anchored with the Artists facet, zero blur (app-wide rule)
//   - facet tabs switch the list (Artists <-> Languages)
//   - search field filters entries and shows "No matches"
//   - keyboard: arrows move highlight, Enter toggles, Tab flips facet,
//     Space types into the search field, Esc closes
//   - tapping a row toggles it; footer "Clear all" fires onClearAll
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/services/artist_directory.dart';
import 'package:rhema/widgets/songs/artist_filter_popover.dart';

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

  testWidgets('opens with the Artists facet and never uses blur', (t) async {
    await openPopover(t);

    expect(find.text('Artists'), findsOneWidget);
    expect(find.text('Languages'), findsOneWidget);
    expect(find.text('Frank Edwards'), findsOneWidget);
    // App-wide rule: zero BackdropFilter anywhere (todo.md).
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('0 selected'), findsOneWidget);
  });

  testWidgets('panel fill is fully opaque', (t) async {
    await openPopover(t);

    // Find the popover's decorated panel: the Container carrying a boxShadow
    // (the shell) must paint with alpha 255 so tiles don't bleed through.
    final containers = t.widgetList<Container>(find.byType(Container));
    final shells = containers.where(
      (c) =>
          c.decoration is BoxDecoration &&
          (c.decoration as BoxDecoration).boxShadow != null &&
          (c.decoration as BoxDecoration).boxShadow!.isNotEmpty,
    );
    expect(shells, isNotEmpty);
    for (final shell in shells) {
      final color = (shell.decoration as BoxDecoration).color;
      expect(color, isNotNull);
      // Color.a is a double in [0, 1]; 1.0 = fully opaque.
      expect(color!.a, 1.0);
    }
  });

  testWidgets('facet tabs switch the list both ways', (t) async {
    await openPopover(t);

    await t.tap(find.text('Languages'));
    await t.pumpAndSettle();
    expect(find.text('Yoruba'), findsOneWidget);
    expect(find.text('Frank Edwards'), findsNothing);

    await t.tap(find.text('Artists'));
    await t.pumpAndSettle();
    expect(find.text('Frank Edwards'), findsOneWidget);
    expect(find.text('Yoruba'), findsNothing);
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

  testWidgets('tapping a row toggles it; Clear all fires onClearAll', (
    t,
  ) async {
    artistSelected = {'sinach'};
    await openPopover(t);

    expect(find.text('Clear all'), findsOneWidget);
    expect(find.text('1 selected'), findsOneWidget);

    await t.tap(find.text('Frank Edwards'));
    await t.pump();
    expect(toggled, ['frank edwards']);

    await t.tap(find.text('Clear all'));
    await t.pump();
    expect(cleared, 1);
  });

  testWidgets('initialMode=language opens straight on Languages', (t) async {
    await openPopover(t, initialMode: FilterPopoverMode.language);

    expect(find.text('Yoruba'), findsOneWidget);
    expect(find.text('Frank Edwards'), findsNothing);
  });
}
