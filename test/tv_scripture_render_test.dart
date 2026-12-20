import 'package:chancel/models/models.dart';
import 'package:chancel/screens/tv/tv_scripture_render.dart';
import 'package:chancel/services/display_theme_renderer.dart';
import 'package:chancel/widgets/shared/projection_content_fit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _verseText = 'In the beginning God created the heaven and the earth.';
const _definition =
    'gods in the ordinary sense; but specifically used (in the plural thus, '
    'especially with the article) of the supreme god; occasionally applied '
    'by way of';

List<InterlinearWordData> _words() => const [
  InterlinearWordData(
    original: 'בְּרֵאשִׁ֖ית',
    strongs: 'H7225',
    english: 'In the beginning',
    definition:
        'the first, in place, time, order or rank (specifically, a firstfruit)',
  ),
  InterlinearWordData(
    original: 'בָּרָ֣א',
    strongs: 'H1254',
    english: 'created',
    definition:
        '(absolutely) to create; (qualified) to cut down (a wood), select, feed (as formative processes)',
  ),
  InterlinearWordData(
    original: 'אֱלֹהִ֑ים',
    transliteration: 'ʼĕlôhîym',
    strongs: 'H430',
    english: 'God',
    definition: _definition,
  ),
  InterlinearWordData(
    original: 'וְאֵ֥ת',
    strongs: 'H853',
    english: 'and',
    definition:
        'properly, self (but generally used to point out more definitely the object of a verb or preposition, even or namely)',
  ),
  InterlinearWordData(
    original: 'הַשָּׁמַ֖יִם',
    strongs: 'H8064',
    english: 'the heaven',
    definition:
        'the sky (as aloft; the dual perhaps alluding to the visible arch)',
  ),
  InterlinearWordData(
    original: 'וְאֵ֥ת',
    strongs: 'H853',
    english: 'and',
    definition:
        'properly, self (but generally used to point out more definitely the object of a verb or preposition, even or namely)',
  ),
  InterlinearWordData(
    original: 'הָאָֽרֶץ׃',
    strongs: 'H776',
    english: 'the earth',
    definition: 'the earth (at large, or partitively a land)',
  ),
];

DisplayState _state({bool spotlight = true}) => DisplayState(
  contentType: ContentType.scripture,
  activeScripture: VerseItem(
    reference: 'Genesis 1:1',
    book: 'Genesis',
    chapter: 1,
    verse: 1,
    text: _verseText,
    translation: 'KJV S',
  ),
  showInterlinear: true,
  interlinearWords: _words(),
  activeStrongsId: spotlight ? 'H430' : '',
  isLive: true,
);

Future<void> _pumpScripture(
  WidgetTester tester,
  DisplayState state, {
  bool projector = true,
}) async {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final theme = state.theme;
  final base = DisplayThemeRenderer.getBaseFontSize(theme.fontSize);
  final header = DisplayThemeRenderer.getHeaderFontSize(theme.headerSize, base);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.black,
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 40),
          child: ProjectionContentFit(
            maxWidth: 1480,
            child: TvScriptureRender(
              state: state,
              calculatedHeaderSize: header,
              calculatedBodySize: base,
              isPreview: !projector,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('transliteration survives display-state serialization', () {
    final restored = DisplayState.fromJson(_state().toJson());
    expect(
      restored.interlinearWords
          ?.firstWhere((w) => w.strongs == 'H430')
          .transliteration,
      'ʼĕlôhîym',
    );
  });

  testWidgets('projector hides the internal extension translation suffix', (
    tester,
  ) async {
    await _pumpScripture(
      tester,
      _state(spotlight: false).copyWith(
        activeScripture: VerseItem(
          reference: 'Genesis 1:1',
          book: 'Genesis',
          chapter: 1,
          verse: 1,
          text: _verseText,
          translation: 'NIVX',
        ),
      ),
    );

    expect(find.text('(NIV)'), findsOneWidget);
    expect(find.text('(NIVX)'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('projector spotlight shows the full lexicon definition', (
    tester,
  ) async {
    await _pumpScripture(tester, _state());

    expect(find.text('ʼĕlôhîym'), findsOneWidget);
    expect(find.text('God'), findsOneWidget);
    expect(find.text(_definition), findsOneWidget);
    expect(find.text('MEANING'), findsNothing);
    expect(find.text('DEFINITION'), findsNothing);
    expect(find.text('HEBREW'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without a spotlight the verse stays uncluttered', (
    tester,
  ) async {
    await _pumpScripture(tester, _state(spotlight: false));

    expect(find.text('DEFINITION'), findsNothing);
    expect(find.text(_definition), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget.runtimeType.toString().startsWith('StrongsInlineText'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('left alignment applies to scripture text too', (tester) async {
    await _pumpScripture(
      tester,
      _state(
        spotlight: false,
      ).copyWith(theme: DisplayThemeConfig(lyricAlignment: 'left')),
    );

    expect(
      find.byWidgetPredicate(
        (widget) => widget is RichText && widget.textAlign == TextAlign.left,
      ),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a missing spotlight target leaves the verse uncluttered', (
    tester,
  ) async {
    await _pumpScripture(
      tester,
      _state().copyWith(activeStrongsId: 'G9999', clearStrongs: false),
    );

    expect(find.text(_definition), findsNothing);
    expect(find.text('ʼĕlôhîym'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a long romanization wraps without overflowing', (tester) async {
    final state = _state();
    final words = state.interlinearWords!;
    await _pumpScripture(
      tester,
      state.copyWith(
        interlinearWords: [
          ...words.sublist(0, 2),
          const InterlinearWordData(
            original: 'חֲצִי',
            transliteration: 'Chătsîy ham-Mᵉnuchôwth',
            strongs: 'H2679',
            english: 'of the Manahethites',
            definition:
                'the half of the Manahethites, a place or family in Judah',
          ),
        ],
        activeStrongsId: 'H2679',
        clearStrongs: false,
        theme: DisplayThemeConfig(preset: 'crimson'),
      ),
    );

    expect(find.text('Chătsîy ham-Mᵉnuchôwth'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the densest slide still fits without overflowing', (
    tester,
  ) async {
    final longVerse = List.filled(45, 'the word').join(' ');
    const longDefinition =
        'a fuller sense of the term; '
        'a fuller sense of the term; a fuller sense of the term; '
        'a fuller sense of the term; a fuller sense of the term; '
        'a fuller sense of the term; a fuller sense of the term; '
        'a fuller sense of the term; a fuller sense of the term; '
        'a fuller sense of the term;';
    final state = _state().copyWith(
      activeScripture: VerseItem(
        reference: 'Genesis 1:1',
        book: 'Genesis',
        chapter: 1,
        verse: 1,
        text: longVerse,
        translation: 'KJV S',
      ),
      interlinearWords: [
        const InterlinearWordData(
          original: 'חֲצִי',
          transliteration: 'Chătsîy ham-Mᵉnuchôwth',
          strongs: 'H2679',
          english: 'of the Manahethites',
          definition: longDefinition,
        ),
      ],
      activeStrongsId: 'H2679',
      clearStrongs: false,
    );

    await _pumpScripture(tester, state);

    expect(find.text('Chătsîy ham-Mᵉnuchôwth'), findsOneWidget);
    expect(find.text(longDefinition), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a narrow surface stacks the lexicon under the verse', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 900,
            height: 900,
            child: TvScriptureRender(
              state: _state(),
              calculatedHeaderSize: 40,
              calculatedBodySize: 60,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(_definition), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
