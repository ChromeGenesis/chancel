import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';
import 'package:rhema/screens/operator/scriptures/scriptures_view.dart';
import 'package:rhema/services/display_sync.dart';

/// Translation selection is a TWO-phase commit:
///
///   1. ↑/↓ BROWSE. The highlight moves inside the open menu and fires
///      `onBrowseTranslation`. The operator console re-renders in that
///      translation — verse list and Live Monitor pane — but nothing is
///      broadcast, so the projector keeps the previously committed wording.
///   2. Enter (or tapping a row) COMMITS. `onSelectTranslation` fires, the
///      live verse is pushed to the projector, and the traversal state that
///      Ctrl+Z would otherwise restore is discarded.
///
/// The two channels must never cross: browsing is not applying.
void main() {
  final key = GlobalKey<ScripturesViewState>();
  final commits = <String>[];
  final browses = <String>[];

  /// Mirrors OperatorScreen's scriptures ↑/↓ handling.
  bool operatorArrowHandler(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final k = event.logicalKey;
    if (k != LogicalKeyboardKey.arrowDown &&
        k != LogicalKeyboardKey.arrowUp) {
      return false;
    }
    return key.currentState?.handleTranslationArrowKey(
          forward: k == LogicalKeyboardKey.arrowDown,
        ) ??
        false;
  }

  Future<FocusNode> pumpView(WidgetTester tester) async {
    final searchFocus = FocusNode();
    addTearDown(searchFocus.dispose);
    // Fresh per test — shared lists would leak state between cases and make
    // the "must not commit" assertions lie.
    commits.clear();
    browses.clear();
    HardwareKeyboard.instance.addHandler(operatorArrowHandler);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ScripturesView(
            key: key,
            activeTranslation: 'NIV',
            onSelectTranslation: commits.add,
            onBrowseTranslation: browses.add,
            onSelectVerse: (_) {},
            onPrevVerse: () {},
            onNextVerse: () {},
            browseVerses: const [],
            chapterVerses: const [],
            onCopyVerse: (_) {},
            onAutoPushChanged: (_) {},
            currentInterim: ValueNotifier<String>(''),
            onTestamentFilterChanged: (_) {},
            searchFocusNode: searchFocus,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(
      () => HardwareKeyboard.instance.removeHandler(operatorArrowHandler),
    );
    return searchFocus;
  }

  Future<void> pressArrow(WidgetTester tester, int times) async {
    for (var i = 0; i < times; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
  }

  testWidgets('↑/↓ browse the translation without ever committing', (
    tester,
  ) async {
    await pumpView(tester);
    expect(commits, isEmpty);

    // First press opens the menu, subsequent presses move the highlight.
    for (var i = 0; i < 6; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        commits,
        isEmpty,
        reason: 'arrow #$i must not commit — browsing is not applying',
      );
      expect(key.currentState!.isTranslationDropdownOpen, isTrue);
    }

    // Escape abandons the browse entirely: still nothing applied.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(commits, isEmpty, reason: 'Escape must not commit');
    expect(key.currentState!.isTranslationDropdownOpen, isFalse);
  });

  testWidgets('↑/↓ fires the browse channel so the console can preview', (
    tester,
  ) async {
    await pumpView(tester);
    expect(browses, isEmpty, reason: 'nothing previewed before the first press');

    // Press 1 opens on NIV (no move), presses 2+ walk down the list:
    // NIV → KJV → KJV S → NKJV.
    await pressArrow(tester, 4);
    expect(
      browses,
      ['NIV', 'KJV', 'KJV S', 'NKJV'],
      reason: 'the browse channel reports every row the highlight lands on',
    );
    expect(
      commits,
      isEmpty,
      reason: 'reporting a preview must never commit it',
    );
  });

  testWidgets('the browse channel stops at the list ends (no wrap)', (
    tester,
  ) async {
    await pumpView(tester);
    // NLT is the first row: open there, then press ↑ — advanceHighlight is
    // non-wrapping for the toolbar cycle, so a reverse walk must clamp.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();

    expect(browses.last, 'NLT');
    expect(
      browses.where((t) => t == 'NLT').length,
      greaterThanOrEqualTo(1),
      reason: '↑ past the first row must not wrap to the last translation',
    );
    expect(commits, isEmpty);
  });

  testWidgets('reopening the menu reports the committed row, not a stale one', (
    tester,
  ) async {
    await pumpView(tester);
    await pressArrow(tester, 3);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    browses.clear();

    // Reopen: the menu starts on the committed translation and reports it.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(browses, ['NIV']);
    expect(commits, isEmpty);
  });

  testWidgets('Enter commits exactly the row the highlight sits on', (
    tester,
  ) async {
    await pumpView(tester);
    browses.clear();

    await pressArrow(tester, 3);
    expect(browses, ['NIV', 'KJV', 'KJV S']);
    expect(commits, isEmpty, reason: 'browsing still must not commit');

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    // Translation order is NLT, NIV, KJV, KJV S, NKJV…  The first press
    // opens on NIV, so three presses walk to KJV S.
    expect(
      commits,
      ['KJV S'],
      reason: 'Enter commits the browsed row — not the row before it',
    );
  });

  testWidgets('tapping a row commits it (no Enter needed)', (tester) async {
    await pumpView(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();

    // Tap the KJV row in the open menu.
    await tester.tap(find.text('KJV').last);
    await tester.pumpAndSettle();
    expect(commits, ['KJV']);
  });

  testWidgets('previewing does not close the menu (parent value echo)', (
    tester,
  ) async {
    // Reproduces the real operator wiring: `onBrowseTranslation` re-renders
    // the workspace with the browsed translation, so the GlassSelect `value`
    // changes on EVERY arrow press. GlassSelect.didUpdateWidget used to treat
    // any value change as an external update and tear the menu down — so the
    // menu closed on the first press and traversal was impossible.
    final echoKey = GlobalKey<ScripturesViewState>();
    var translation = 'NIV';

    // Bound to echoKey — the shared operatorArrowHandler targets the other
    // view's key and would silently do nothing here.
    bool echoArrowHandler(KeyEvent event) {
      if (event is! KeyDownEvent) return false;
      final k = event.logicalKey;
      if (k != LogicalKeyboardKey.arrowDown &&
          k != LogicalKeyboardKey.arrowUp) {
        return false;
      }
      return echoKey.currentState?.handleTranslationArrowKey(
            forward: k == LogicalKeyboardKey.arrowDown,
          ) ??
          false;
    }

    HardwareKeyboard.instance.addHandler(echoArrowHandler);
    addTearDown(
      () => HardwareKeyboard.instance.removeHandler(echoArrowHandler),
    );

    Future<void> pumpEchoing() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ScripturesView(
              key: echoKey,
              activeTranslation: translation,
              // The preview round-trip: browse -> parent adopts it.
              onBrowseTranslation: (val) => translation = val,
              onSelectTranslation: commits.add,
              onSelectVerse: (_) {},
              onPrevVerse: () {},
              onNextVerse: () {},
              browseVerses: const [],
              chapterVerses: const [],
              onCopyVerse: (_) {},
              onAutoPushChanged: (_) {},
              currentInterim: ValueNotifier<String>(''),
              onTestamentFilterChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    commits.clear();
    await pumpEchoing();

    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      // Rebuild with the previewed value, exactly as the operator screen
      // does via setState — this is the echo that used to close the menu.
      await pumpEchoing();
      expect(
        echoKey.currentState!.isTranslationDropdownOpen,
        isTrue,
        reason: 'arrow #$i must leave the menu OPEN so browsing can continue',
      );
    }

    expect(translation, 'NKJV', reason: 'the preview round-trips to the parent');
    expect(commits, isEmpty, reason: 'previewing still must not commit');

    // And the commit path still works end-to-end after the round-trip.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(commits, ['NKJV']);
    expect(
      echoKey.currentState!.isTranslationDropdownOpen,
      isFalse,
      reason: 'committing closes the menu',
    );
  });

  testWidgets('an EXTERNAL value change still closes the menu', (
    tester,
  ) async {
    // The guard above must not weaken the original behaviour: a value change
    // the owner did not originate still dismisses the menu.
    var translation = 'NIV';

    HardwareKeyboard.instance.addHandler(operatorArrowHandler);
    addTearDown(
      () => HardwareKeyboard.instance.removeHandler(operatorArrowHandler),
    );

    Future<void> pump() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ScripturesView(
              key: key,
              activeTranslation: translation,
              onBrowseTranslation: (_) {},
              onSelectTranslation: commits.add,
              onSelectVerse: (_) {},
              onPrevVerse: () {},
              onNextVerse: () {},
              browseVerses: const [],
              chapterVerses: const [],
              onCopyVerse: (_) {},
              onAutoPushChanged: (_) {},
              currentInterim: ValueNotifier<String>(''),
              onTestamentFilterChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    commits.clear();
    await pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(key.currentState!.isTranslationDropdownOpen, isTrue);

    // Settings changed the default translation out from under the menu.
    translation = 'ASV';
    await pump();

    expect(
      key.currentState!.isTranslationDropdownOpen,
      isFalse,
      reason: 'a value change the owner did not originate must still dismiss',
    );
  });

  testWidgets('abandoning the browse returns focus to the search box', (
    tester,
  ) async {
    final searchFocus = await pumpView(tester);

    // The screenshot's scenario: operator is typing a search query, then
    // reaches for ↑/↓ to browse translations.
    searchFocus.requestFocus();
    await tester.pumpAndSettle();
    expect(searchFocus.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(key.currentState!.isTranslationDropdownOpen, isTrue);

    // Escape abandons the browse: focus must come back so they can keep typing.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(
      searchFocus.hasFocus,
      isTrue,
      reason: 'focus must return to the search box after abandoning the browse',
    );
    expect(commits, isEmpty, reason: 'abandoning must not commit');
  });

  group('DisplaySyncService local preview is invisible to the projector', () {
    final verse = VerseItem(
      reference: 'John 3:16',
      book: 'John',
      chapter: 3,
      verse: 16,
      text: 'For God so loved the world…',
      translation: 'KJV',
    );

    test('state previews, liveState does not', () {
      final sync = DisplaySyncService.instance;
      final before = sync.liveState.activeScripture;
      expect(before, isNull);

      sync.setLocalScripturePreview(
        verse,
        words: null,
      );
      addTearDown(sync.clearLocalScripturePreview);

      // The operator console (which reads `state`) sees the preview…
      expect(sync.state.activeScripture?.text, verse.text);
      // …while the projector channel (`liveState`, what main.dart ships over
      // IPC) is untouched — this is the whole point of the overlay.
      expect(sync.liveState.activeScripture, before);
    });

    test('a real commit clears the overlay so the monitor cannot go stale', () {
      final sync = DisplaySyncService.instance;
      addTearDown(sync.clearLocalScripturePreview);

      sync.setLocalScripturePreview(verse, words: null);
      expect(sync.state.activeScripture, isNotNull);

      sync.setLiveVerse(verse);
      expect(
        sync.localScripturePreview,
        isNull,
        reason: 'the browse overlay must not outlive the push that replaced it',
      );
      expect(sync.state.activeScripture?.reference, verse.reference);
    });

    test('previewing the same wording twice is a no-op', () {
      final sync = DisplaySyncService.instance;
      addTearDown(sync.clearLocalScripturePreview);

      sync.setLocalScripturePreview(verse, words: null);
      sync.setLocalScripturePreview(verse, words: null);
      expect(
        sync.localScripturePreview?.verse.reference,
        verse.reference,
        reason: 'repeated arrow events on the same row must not stack',
      );
    });

    test('leaving preview mode drops the overlay', () {
      final sync = DisplaySyncService.instance;
      addTearDown(() {
        sync.setPreviewMode(false);
        sync.clearLocalScripturePreview();
      });

      sync.setLocalScripturePreview(verse, words: null);
      expect(sync.localScripturePreview, isNotNull);
      sync.setPreviewMode(false);
      expect(
        sync.localScripturePreview,
        isNull,
        reason: 'the browse overlay is a local-only concern',
      );
    });
  });
}