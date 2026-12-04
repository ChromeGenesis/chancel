// Pins the projector TYPE-SCALE MATHS, not the pixels it produces.
//
// Kept: the two wrong-value defects that live in
// DisplayThemeRenderer (the ×N badge computed with `isPreview: true` on the
// fullscreen projector preview, and `getSongScale` ignoring showTranslation so
// the projector disagreed with the live-monitor preview), the lyric collapse +
// parse, and the three GlassSelect/dropdown-keyboard defects (a wide select
// threw on open, disposing with an open menu called setState, and the global
// arrow handler double-moving the highlight).
//
// Deleted deliberately: every "is this font big enough / is the label bracketed
// / is the heading 20 px or more" assertion. Font metrics are
// environment-dependent, those tests are re-screenshots of a cosmetic decision,
// and they break on any redesign while catching no defect. The arrow-traversal
// row-by-row walk is covered by test/translation_commit_test.dart. Do not
// re-add either kind here.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/models/models.dart';
import 'package:chancel/screens/operator/monitor/monitor_screen_preview.dart';
import 'package:chancel/screens/operator/scriptures/scriptures_view.dart';
import 'package:chancel/services/display_theme_renderer.dart';
import 'package:chancel/widgets/glass_widgets.dart';

void main() {
  group('projector legibility', () {
    testWidgets('the fullscreen TV preview sizes ×N at projector scale', (
      tester,
    ) async {
      // The fullscreen "TV PREVIEW · EXACT PROJECTOR OUTPUT" pop-out renders
      // with isPreview: false at true projector fonts, but the ×N badge used
      // to be computed with isPreview: true hardcoded — clamping it to the
      // 28 px preview ceiling while the lyric beside it ran 56 px.
      final theme = DisplayThemeConfig(fontSize: 'standard');
      final body = DisplayThemeRenderer.getBaseFontSize(theme.fontSize);
      const lines = ['I no dey alone', 'I no dey alone'];
      final slide = LiveSongSlidePayload.fromSection(
        const SongItem(
          id: 's3',
          title: 'Alone',
          artist: 'Neeja',
          sections: [SongSection(name: 'Chorus', lines: lines)],
        ),
        const SongSection(name: 'Chorus', lines: lines),
        0,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MonitorScreenPreview(
              state: DisplayState(
                isLive: true,
                contentType: ContentType.song,
                activeSongSlide: slide,
                theme: theme,
              ),
              isPreview: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.text('×2')).style!.fontSize!,
        DisplayThemeRenderer.getRepeatBadgeSize(body, isPreview: false),
      );
      // Explicitly above the old preview ceiling that caused the bug.
      expect(
        tester.widget<Text>(find.text('×2')).style!.fontSize!,
        greaterThan(28.0),
      );
    });

    test('collapseAndParseLyrics shares the collapsed run + parse', () {
      final lines = ['A // Alpha', 'A // Alpha', 'B // Beta'];
      final runs = DisplayThemeRenderer.collapseAndParseLyrics(lines);
      expect(runs.length, 2);
      expect(runs[0].count, 2);
      expect(runs[0].parsed.primary, 'A');
      expect(runs[0].parsed.translation, 'Alpha');
      expect(runs[1].count, 1);
      expect(runs[1].parsed.primary, 'B');
    });

    test('getSongScale respects showTranslation', () {
      // 6 lyric lines that are long once rendered.
      final lines = List.generate(
        6,
        (i) => 'Line number $i with a fairly long tail // And a translation',
      );
      final withTranslation = DisplayThemeRenderer.getSongScale(
        lines,
        showTranslation: true,
      );
      final withoutTranslation = DisplayThemeRenderer.getSongScale(
        lines,
        showTranslation: false,
      );
      // Translations double the visual density, so hiding them must give
      // back a larger font. The projector used to ignore this flag and
      // always shrink, disagreeing with the live-monitor preview.
      expect(withoutTranslation, greaterThan(withTranslation));
    });
  });

  group('translation dropdown arrow navigation', () {
    const items = [
      GlassSelectItem(value: 'A', label: 'A', subtitle: 'a'),
      GlassSelectItem(value: 'B', label: 'B', subtitle: 'b'),
      GlassSelectItem(value: 'C', label: 'C', subtitle: 'c'),
      GlassSelectItem(value: 'D', label: 'D', subtitle: 'd'),
    ];

    /// Mounts the REAL [ScripturesView] (its initState only registers a
    /// DisplaySync listener, so no database work is needed) and installs the
    /// same HardwareKeyboard handler OperatorScreen installs, delegating to
    /// the production [ScripturesViewState.handleTranslationArrowKey].
    ///
    /// Driving the real view is deliberate: an earlier version of this test
    /// re-implemented the handler inline, and a negative control proved it
    /// still passed when the production guard was reverted — the test was
    /// pinning a copy, not the fix.
    Future<GlobalKey<ScripturesViewState>> mountScripturesView(
      WidgetTester tester,
      List<String> commits,
    ) async {
      final key = GlobalKey<ScripturesViewState>();

      bool handler(KeyEvent event) {
        if (event is! KeyDownEvent) return false;
        final key0 = event.logicalKey;
        if (key0 != LogicalKeyboardKey.arrowDown &&
            key0 != LogicalKeyboardKey.arrowUp) {
          return false;
        }
        return key.currentState?.handleTranslationArrowKey(
              forward: key0 == LogicalKeyboardKey.arrowDown,
            ) ??
            false;
      }

      HardwareKeyboard.instance.addHandler(handler);
      addTearDown(() => HardwareKeyboard.instance.removeHandler(handler));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ScripturesView(
              key: key,
              activeTranslation: 'NIV',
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
      return key;
    }

    testWidgets('handleTranslationArrowKey reports who owns the key', (
      tester,
    ) async {
      final commits = <String>[];
      final key = await mountScripturesView(tester, commits);
      final state = key.currentState!;
      expect(state.isTranslationDropdownOpen, isFalse);

      // Closed: the global handler owns it and must consume the event.
      expect(state.handleTranslationArrowKey(forward: true), isTrue);
      await tester.pumpAndSettle();
      expect(state.isTranslationDropdownOpen, isTrue);

      // Open: hand it back so exactly one handler moves the highlight.
      expect(state.handleTranslationArrowKey(forward: true), isFalse);
      expect(state.handleTranslationArrowKey(forward: false), isFalse);
    });

    testWidgets('a wide subtitle-less select opens without throwing', (
      tester,
    ) async {
      final key = GlobalKey<GlassSelectState<String>>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GlassSelect<String>(
              key: key,
              value: 'B',
              onChanged: (_) {},
              items: const [
                GlassSelectItem(value: 'A', label: 'A'),
                GlassSelectItem(value: 'B', label: 'B'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // clamp(fieldWidth, 320) threw for any field wider than 320 px, so
      // these menus never rendered at all.
      key.currentState!.openDropdown();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('A'), findsOneWidget);
      expect(key.currentState!.isOpen, isTrue);
    });

    testWidgets('disposing with an open menu does not setState', (
      tester,
    ) async {
      final key = GlobalKey<GlassSelectState<String>>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 105,
                child: GlassSelect<String>(
                  key: key,
                  value: 'B',
                  onChanged: (_) {},
                  items: items,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      key.currentState!.openDropdown();
      await tester.pumpAndSettle();
      // Replace the tree: the old GlassSelect disposes with the menu open.
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(GlassSelect.isAnyDropdownOpen, isFalse);
    });
  });
}