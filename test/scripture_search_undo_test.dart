import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';
import 'package:rhema/screens/operator/scriptures/scriptures_view.dart';
import 'package:rhema/screens/operator/scriptures/verse_card.dart';
import 'package:rhema/screens/operator/scriptures/verse_stepper_bar.dart';
import 'package:rhema/services/display_sync.dart';

/// Confirming a search result walks the operator out of their results list and
/// into the full chapter around the verse they picked — the field then holds
/// that verse's reference, and the hits they were reading through are gone.
///
/// Ctrl+Z is the way back. It restores the query, the results list, the
/// viewport and the filter the search ran under, and deliberately leaves the
/// live verse alone: pulling a verse off the projector because someone wanted
/// to re-read their hits would be a far worse surprise than the lost list.
///
/// The undo target is deliberately single-shot and is dropped by any fresh
/// edit, because that is what leaves Ctrl+Z free to be plain text undo while
/// the operator is actually typing — the search field holds focus nearly all
/// the time in this workspace.
void main() {
  final key = GlobalKey<ScripturesViewState>();
  final sync = DisplaySyncService.instance;
  final filterChanges = <BibleTestamentFilter>[];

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
    required List<VerseItem> browseVerses,
    BibleTestamentFilter filter = BibleTestamentFilter.all,
    bool settle = true,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ScripturesView(
            key: key,
            activeTranslation: 'KJV',
            onSelectTranslation: (_) {},
            onSelectVerse: (_) {},
            onPrevVerse: () {},
            onNextVerse: () {},
            browseVerses: browseVerses,
            chapterVerses: browseVerses,
            onCopyVerse: (_) {},
            onAutoPushChanged: (_) {},
            currentInterim: ValueNotifier<String>(''),
            testamentFilter: filter,
            onTestamentFilterChanged: (f) => filterChanges.add(f),
          ),
        ),
      ),
    );
    // Bounded pumps, not pumpAndSettle: a search started below has no database
    // behind it, so the field's loading spinner can spin forever.
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  String searchText(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField).first).controller!.text;

  /// Puts a verse on air the way a schedule cue would.
  Future<void> goLive(WidgetTester tester, VerseItem verse) async {
    sync.setLiveVerse(verse);
    await tester.pumpAndSettle();
    // setLiveVerse schedules a debounced persist; flush it so the binding does
    // not flag a pending timer once the tree is torn down.
    await tester.pump(const Duration(seconds: 1));
  }

  /// Types a query without letting the debounce fire. `_onSearchChanged` turns
  /// on search mode synchronously, so the view is already "searching" here —
  /// but no database lookup is started, which keeps these tests hermetic.
  Future<void> typeQuery(WidgetTester tester, String query) async {
    await tester.enterText(find.byType(TextField).first, query);
    await tester.pump();
  }

  /// Cancels the pending search debounce so a test can end without a live
  /// timer. Clearing the field does it: an empty query cancels the debounce
  /// rather than scheduling one.
  Future<void> endSearch(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pump();
  }

  /// Taps a verse number in the docked stepper.
  ///
  /// The stepper is the reachable way to confirm a verse while a query is on
  /// screen: it routes through the same _onVerseChosen that a search-result
  /// tile does, without needing a populated result list — and a real result
  /// list is not something a widget test can produce, since there is no
  /// database behind the search.
  Future<void> tapStepperVerse(WidgetTester tester, int verse) async {
    await tester.tap(
      find.descendant(
        of: find.byType(VerseStepperBar),
        matching: find.text('$verse'),
      ),
    );
    await tester.pump();
  }

  setUp(() {
    filterChanges.clear();
    // DisplaySyncService is a process-wide singleton; a verse left live from
    // another test would drive the resolved-chapter path under test.
    sync.setPreviewMode(false);
    sync.clearLocalScripturePreview();
  });

  tearDown(() {
    sync.setPreviewMode(false);
    sync.clearLocalScripturePreview();
  });

  testWidgets('nothing to undo while browsing a chapter', (tester) async {
    await pumpView(tester, browseVerses: genesisChapter('KJV'));
    expect(find.byType(VerseCard), findsNWidgets(5));

    // No search was ever run, so there is no results list to return to.
    // Claiming the key here would steal Ctrl+Z from the text field for no
    // reason on the most common screen in the workspace.
    expect(key.currentState!.undoSearchResolution(), isFalse);
  });

  testWidgets('undo brings back the query after a result resolves the chapter',
      (tester) async {
    await pumpView(tester, browseVerses: genesisChapter('KJV'));
    await goLive(tester, genesisChapter('KJV')[2]);

    // The operator searches.
    await typeQuery(tester, 'faith and love');
    await tapStepperVerse(tester, 4);

    expect(
      key.currentState!.hasResolvedChapterContext,
      isTrue,
      reason: 'confirming a verse resolves the chapter',
    );
    expect(searchText(tester), 'Genesis 1:4');
    expect(
      find.byType(VerseCard),
      findsNWidgets(5),
      reason: 'the resolved chapter owns the list',
    );

    expect(key.currentState!.undoSearchResolution(), isTrue);
    await tester.pump();

    expect(
      searchText(tester),
      'faith and love',
      reason: 'the operator gets their query back, not the reference',
    );
    expect(
      key.currentState!.hasResolvedChapterContext,
      isFalse,
      reason: 'the field holds live input again, so it must be re-evaluated '
          'on a translation or filter change',
    );
    expect(
      find.byType(VerseCard),
      findsNothing,
      reason: 'search mode replaces the chapter with the results list',
    );
    expect(
      find.textContaining('faith and love'),
      findsWidgets,
      reason: 'the restored query is what the view is filtered by',
    );
  });

  testWidgets('the undo target is spent once used', (tester) async {
    await pumpView(tester, browseVerses: genesisChapter('KJV'));
    await goLive(tester, genesisChapter('KJV')[2]);
    await typeQuery(tester, 'faith and love');
    await tapStepperVerse(tester, 4);

    expect(key.currentState!.undoSearchResolution(), isTrue);
    await tester.pump();
    // Single-shot: a second press has nothing left to reach for and must fall
    // through to text undo rather than re-applying a spent snapshot.
    expect(
      key.currentState!.undoSearchResolution(),
      isFalse,
      reason: 'undo answers "back to the search I left" once',
    );
  });

  testWidgets('editing after the resolution drops the undo target',
      (tester) async {
    await pumpView(tester, browseVerses: genesisChapter('KJV'));
    await goLive(tester, genesisChapter('KJV')[2]);
    await typeQuery(tester, 'faith and love');
    await tapStepperVerse(tester, 4);
    expect(key.currentState!.hasResolvedChapterContext, isTrue);

    // The operator changes their mind and types something else.
    await typeQuery(tester, 'mercy');

    expect(
      key.currentState!.undoSearchResolution(),
      isFalse,
      reason: 'a fresh query supersedes the abandoned search, which keeps '
          'Ctrl+Z available as ordinary text undo while they type',
    );
    await endSearch(tester);
  });

  testWidgets('switching the field to Strong\'s drops the undo target',
      (tester) async {
    await pumpView(tester, browseVerses: genesisChapter('KJV'));
    await goLive(tester, genesisChapter('KJV')[2]);
    await typeQuery(tester, 'faith and love');
    await tapStepperVerse(tester, 4);
    expect(key.currentState!.hasResolvedChapterContext, isTrue);

    // The operator flips the field to the lexicon. The verse search they left
    // behind is not reachable from there, and a survivor would answer Ctrl+Z
    // with a search for a field that no longer exists.
    await tester.tap(find.text("Strong's"));
    await tester.pump();

    expect(
      key.currentState!.undoSearchResolution(),
      isFalse,
      reason: 'a lexicon search is a different search; the verse one is gone',
    );
    await endSearch(tester);
  });

  testWidgets('undo restores the filter the search ran under', (tester) async {
    await pumpView(tester, browseVerses: genesisChapter('KJV'));
    await goLive(tester, genesisChapter('KJV')[2]);
    await typeQuery(tester, 'faith and love');
    await tapStepperVerse(tester, 4);

    // Arrowing the filter while parked in the chapter must not disturb the
    // chapter — and must not silently become part of the restored search.
    await pumpView(
      tester,
      browseVerses: genesisChapter('KJV'),
      filter: BibleTestamentFilter.nt,
      settle: false,
    );
    expect(key.currentState!.hasResolvedChapterContext, isTrue);
    expect(filterChanges, isEmpty);

    expect(key.currentState!.undoSearchResolution(), isTrue);
    await tester.pump();
    expect(
      filterChanges,
      [BibleTestamentFilter.all],
      reason: 'the results come back under the filter they were found with, '
          'not the one the operator browsed to afterwards',
    );
  });
}
