import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';
import 'package:rhema/screens/operator/scriptures/scriptures_view.dart';
import 'package:rhema/screens/tv/tv_scripture_render.dart';
import 'package:rhema/screens/tv/tv_song_render.dart';
import 'package:rhema/services/display_theme_renderer.dart';
import 'package:rhema/widgets/glass/glass_select.dart';

VerseItem _verse({String translation = 'NLT'}) => VerseItem(
  reference: 'John 3:16',
  book: 'John',
  chapter: 3,
  verse: 16,
  text: 'For God so loved the world that he gave his only Son.',
  translation: translation,
);

DisplayState _scriptureState(VerseItem verse, DisplayThemeConfig theme) =>
    DisplayState(
      isLive: true,
      contentType: ContentType.scripture,
      activeScripture: verse,
      theme: theme,
    );

/// The sizes the projector hands to its renderers at standard scale.
double _projectorHeader(DisplayThemeConfig theme) {
  final base = DisplayThemeRenderer.getBaseFontSize(theme.fontSize);
  return DisplayThemeRenderer.getHeaderFontSize(theme.headerSize, base);
}

void main() {
  group('projector legibility', () {
    final standard = DisplayThemeConfig(fontSize: 'standard');

    testWidgets('scripture translation badge is large and fully opaque', (
      tester,
    ) async {
      final theme = standard;
      final header = _projectorHeader(theme);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TvScriptureRender(
              state: _scriptureState(_verse(), theme),
              calculatedHeaderSize: header,
              calculatedBodySize:
                  DisplayThemeRenderer.getBaseFontSize(theme.fontSize),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final badge = tester.widget<Text>(find.text('NLT'));
      // Reads as a label in its own right, not a dimmed aside: at least 80%
      // of the reference line it sits beside.
      expect(badge.style!.fontSize!, greaterThanOrEqualTo(header * 0.8));
      // Old size was headerSize * 0.5 — assert we never regress below it.
      expect(badge.style!.fontSize!, greaterThan(header * 0.5));
      // Full accent alpha: the old withAlpha(200) washed out at distance.
      expect(badge.style!.color!.a, 1.0);
    });

    testWidgets('scripture translation badge tracks the header scale', (
      tester,
    ) async {
      final large = DisplayThemeConfig(fontSize: 'large');
      final largeHeader = _projectorHeader(large);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TvScriptureRender(
              state: _scriptureState(_verse(), large),
              calculatedHeaderSize: largeHeader,
              calculatedBodySize:
                  DisplayThemeRenderer.getBaseFontSize(large.fontSize),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.text('NLT')).style!.fontSize!,
        greaterThanOrEqualTo(largeHeader * 0.8),
      );
    });

    testWidgets('lyric translation is at least 70% of the primary lyric', (
      tester,
    ) async {
      final theme = DisplayThemeConfig(fontSize: 'standard');
      final body = DisplayThemeRenderer.getBaseFontSize(theme.fontSize);
      final slide = LiveSongSlidePayload.fromSection(
        const SongItem(
          id: 's1',
          title: 'Test Song',
          artist: 'Test Artist',
          sections: [
            SongSection(name: 'Verse 1', lines: ['Glory be to God (All glory)']),
          ],
        ),
        const SongSection(
          name: 'Verse 1',
          lines: ['Glory be to God (All glory)'],
        ),
        0,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TvSongRender(
              state: DisplayState(
                isLive: true,
                contentType: ContentType.song,
                activeSongSlide: slide,
                theme: theme,
              ),
              calculatedHeaderSize: _projectorHeader(theme),
              calculatedSubSize: 20,
              calculatedBodySize: body,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final primary = tester.widget<Text>(find.text('Glory be to God'));
      final translation = tester.widget<Text>(find.text('All glory'));
      expect(
        translation.style!.fontSize!,
        greaterThanOrEqualTo(primary.style!.fontSize! * 0.7),
      );
      // Old size was body * 0.58 clamped to 50.
      expect(
        translation.style!.fontSize!,
        greaterThan(body * 0.58),
      );
    });

    testWidgets('song section heading and footer are congregation-readable', (
      tester,
    ) async {
      final theme = DisplayThemeConfig(fontSize: 'standard');
      final base = DisplayThemeRenderer.getBaseFontSize(theme.fontSize);
      final header = _projectorHeader(theme);
      const section = SongSection(
        name: 'Chorus',
        lines: ['I lift my hands // I raise my praise'],
      );
      final slide = LiveSongSlidePayload.fromSection(
        const SongItem(
          id: 's',
          title: 'Awesome is Your Name',
          artist: 'Paul Basnight',
          sections: [section],
        ),
        section,
        0,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TvSongRender(
              state: DisplayState(
                isLive: true,
                contentType: ContentType.song,
                activeSongSlide: slide,
                theme: theme,
              ),
              calculatedHeaderSize: header,
              calculatedSubSize: 20,
              calculatedBodySize: base,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Section heading was calculatedSubSize (~20 px at standard scale).
      expect(
        tester.widget<Text>(find.text('CHORUS')).style!.fontSize!,
        greaterThan(20),
      );
      // Footer was a hardcoded 15 px — the congregation could not read which
      // song was on screen at all.
      expect(
        tester.widget<Text>(find.text('Awesome is Your Name • Paul Basnight'))
            .style!
            .fontSize!,
        greaterThan(15),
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

    /// Presses ↓ [downs] times then commits with Enter; returns the committed
    /// translation (or null when nothing was committed).
    Future<String?> commitAfter(WidgetTester tester, int downs) async {
      final commits = <String>[];
      await mountScripturesView(tester, commits);
      for (var i = 0; i < downs; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      return commits.isEmpty ? null : commits.last;
    }

    testWidgets('one press moves exactly one row, no skipping', (
      tester,
    ) async {
      // The reported bug: from NIV, 2 presses used to land on NKJV and 3
      // back on KJV — KJV S was skipped entirely. Flutter delivers a key to
      // HardwareKeyboard handlers AND the focus tree independently, so the
      // old handler (which nudged the highlight itself) plus the menu's own
      // Focus handler each moved one row per press.
      expect(
        await commitAfter(tester, 1),
        'NIV',
        reason: 'the first press only opens the menu on the active item',
      );
      expect(await commitAfter(tester, 2), 'KJV', reason: 'two presses -> KJV');
      expect(
        await commitAfter(tester, 3),
        'KJV S',
        reason: 'three presses -> KJV S (previously skipped)',
      );
      expect(
        await commitAfter(tester, 4),
        'NKJV',
        reason: 'four presses -> NKJV',
      );
      expect(await commitAfter(tester, 5), 'AMP', reason: 'five presses -> AMP');
    });

    testWidgets('↑ walks backwards one row at a time', (tester) async {
      final commits = <String>[];
      await mountScripturesView(tester, commits);
      // Press 1 opens the menu; each further press steps back one row.
      for (var i = 0; i < 4; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      // NIV is 2nd of 11: three steps back -> NLT -> wrap -> WEB -> ESV.
      expect(commits.last, 'ESV');
    });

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
