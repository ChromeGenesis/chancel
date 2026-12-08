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
    isHebrew: true,
  ),
  InterlinearWordData(
    original: 'בָּרָ֣א',
    strongs: 'H1254',
    english: 'created',
    definition:
        '(absolutely) to create; (qualified) to cut down (a wood), select, feed (as formative processes)',
    isHebrew: true,
  ),
  InterlinearWordData(
    original: 'אֱלֹהִ֑ים',
    transliteration: 'ʼĕlôhîym',
    strongs: 'H430',
    english: 'God',
    definition: _definition,
    isHebrew: true,
  ),
  InterlinearWordData(
    original: 'וְאֵ֥ת',
    strongs: 'H853',
    english: 'and',
    definition:
        'properly, self (but generally used to point out more definitely the object of a verb or preposition, even or namely)',
    isHebrew: true,
  ),
  InterlinearWordData(
    original: 'הַשָּׁמַ֖יִם',
    strongs: 'H8064',
    english: 'the heaven',
    definition:
        'the sky (as aloft; the dual perhaps alluding to the visible arch)',
    isHebrew: true,
  ),
  InterlinearWordData(
    original: 'וְאֵ֥ת',
    strongs: 'H853',
    english: 'and',
    definition:
        'properly, self (but generally used to point out more definitely the object of a verb or preposition, even or namely)',
    isHebrew: true,
  ),
  InterlinearWordData(
    original: 'הָאָֽרֶץ׃',
    strongs: 'H776',
    english: 'the earth',
    definition: 'the earth (at large, or partitively a land)',
    isHebrew: true,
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

  testWidgets('projector spotlight shows the full lexicon definition', (
    tester,
  ) async {
    await _pumpScripture(tester, _state());

    expect(find.text('H430'), findsOneWidget);
    expect(find.text('HEBREW'), findsOneWidget);
    expect(find.text('ʼĕlôhîym'), findsOneWidget);
    expect(find.text('God'), findsOneWidget);
    expect(find.text('MEANING'), findsOneWidget);
    expect(find.text('DEFINITION'), findsOneWidget);
    expect(find.text(_definition), findsOneWidget);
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
