import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/models/models.dart';
import 'package:chancel/screens/operator/scriptures/scriptures_view.dart';
import 'package:chancel/screens/operator/scriptures/verse_card.dart';
import 'package:chancel/services/display_sync.dart';

/// Selecting a scripture resolves the view onto the whole chapter: the
/// operator gets the verses before and after the one they picked, and the
/// search field simply displays the chosen reference.
///
/// That display text must never be mistaken for a pending query. Re-running
/// it (translation switch, testament filter) collapses the chapter back into a
/// single filtered hit, which is the bug these tests pin shut.
void main() {
  final key = GlobalKey<ScripturesViewState>();
  final selected = <VerseItem>[];

  /// Genesis 1:1–1:5 — the "chapter context" the operator sees after picking
  /// a verse. Distinct bodies so each card is individually findable.
  List<VerseItem> genesisChapter(String translation) => [
        for (var v = 1; v <= 5; v++)
          VerseItem(
            reference: 'Genesis 1:$v',
            book: 'Genesis',
            chapter: 1,
            verse: v,
            text: 'Verse body number $v',
            translation: translation,
          ),
      ];

  Future<void> pumpView(
    WidgetTester tester, {
    required String translation,
    required List<VerseItem> browseVerses,
    bool settle = true,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ScripturesView(
            key: key,
            activeTranslation: translation,
            onSelectTranslation: (_) {},
            onSelectVerse: selected.add,
            onPrevVerse: () {},
            onNextVerse: () {},
            browseVerses: browseVerses,
            chapterVerses: browseVerses,
            onCopyVerse: (_) {},
            onAutoPushChanged: (_) {},
            currentInterim: ValueNotifier<String>(''),
            onTestamentFilterChanged: (_) {},
          ),
        ),
      ),
    );
    // pumpAndSettle cannot be used unconditionally: a search that runs here
    // has no database behind it, so the field's loading spinner can spin
    // forever. Bounded pumps surface the actual regression instead.
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  setUp(() {
    selected.clear();
    // DisplaySyncService is a process-wide singleton; a live verse left over
    // from another test would drive _onDisplaySyncChanged and steal focus
    // from the chapter-resolution path under test.
    DisplaySyncService.instance.clearLocalScripturePreview();
  });

  tearDown(() {
    DisplaySyncService.instance.clearLocalScripturePreview();
  });

  testWidgets('switching translations keeps the resolved chapter on screen',
      (tester) async {
    await pumpView(
      tester,
      translation: 'KJV',
      browseVerses: genesisChapter('KJV'),
    );
    expect(find.byType(VerseCard), findsNWidgets(5));

    // Confirm a result: tapping a card resolves the chapter and puts the
    // reference into the search field as display text.
    await tester.tap(find.text('Verse body number 3'));
    await tester.pumpAndSettle();
    expect(selected, hasLength(1));
    expect(selected.single.reference, 'Genesis 1:3');
    expect(
      key.currentState!.hasResolvedChapterContext,
      isTrue,
      reason: 'picking a verse must resolve the chapter context',
    );

    // Now switch translations — same as ↑/↓ browsing or committing a new one.
    await pumpView(
      tester,
      translation: 'NIV',
      browseVerses: genesisChapter('NIV'),
      settle: false,
    );

    expect(
      key.currentState!.hasResolvedChapterContext,
      isTrue,
      reason: 'a translation switch must not un-resolve the chapter',
    );
    expect(
      find.byType(VerseCard),
      findsNWidgets(5),
      reason: 'the full chapter must survive the translation switch, '
          'not collapse to a one-result search',
    );
    for (var v = 1; v <= 5; v++) {
      expect(
        find.text('Verse body number $v'),
        findsOneWidget,
        reason: 'Genesis 1:$v is chapter context and must stay visible',
      );
    }
    expect(find.textContaining('No matching verses'), findsNothing);
  });

  testWidgets('a real search edit still filters and collapses the chapter',
      (tester) async {
    await pumpView(
      tester,
      translation: 'KJV',
      browseVerses: genesisChapter('KJV'),
    );
    await tester.tap(find.text('Verse body number 3'));
    await tester.pumpAndSettle();

    // Typing is the one event that turns the field back into a live query.
    // Bounded pumps, not pumpAndSettle: the search itself has no database
    // behind it here, so the field's loading spinner can spin forever.
    await tester.enterText(find.byType(TextField).first, 'faith and love');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      key.currentState!.hasResolvedChapterContext,
      isFalse,
      reason: 'an operator edit re-opens search mode',
    );
    expect(
      find.byType(VerseCard),
      findsNothing,
      reason: 'search mode replaces the chapter list with search results',
    );
  });

  testWidgets('an unresolved search query is re-run on translation switch',
      (tester) async {
    // Control: with no confirmed result the field IS a query, so a
    // translation switch must still refresh it — otherwise results would keep
    // showing wording from the previous translation.
    await pumpView(
      tester,
      translation: 'KJV',
      browseVerses: genesisChapter('KJV'),
    );
    expect(key.currentState!.hasResolvedChapterContext, isFalse);

    await tester.enterText(find.byType(TextField).first, 'faith');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await pumpView(
      tester,
      translation: 'NIV',
      browseVerses: genesisChapter('NIV'),
      settle: false,
    );

    expect(
      key.currentState!.hasResolvedChapterContext,
      isFalse,
      reason: 'nothing was confirmed, so this is still a live query',
    );
    expect(
      find.byType(VerseCard),
      findsNothing,
      reason: 'the query must stay filtered, not fall back to the chapter',
    );
  });
}