// Guards the three things the phrase-tier change could plausibly break:
//   1. the reported bug — an exact contiguous lyric phrase must outrank a
//      song that merely contains every query token scattered about
//   2. title/artist phrase matches must still outrank lyric phrase matches
//   3. phrase matching must survive lyric punctuation ("Lord, come" / "lord come")
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';
import 'package:rhema/services/song_engine.dart';
import 'package:rhema/services/song_search_ranker.dart';

SongItem _song(
  String id,
  String title,
  String artist,
  List<String> lines, {
  String section = 'Chorus',
}) => SongItem(
  id: id,
  title: title,
  artist: artist,
  sections: [SongSection(name: section, lines: lines)],
);

double _score(SongItem s, String query) {
  final prep = SongSearchRanker.prepareQuery(query);
  return SongSearchRanker.scoreSong(
    title: s.title,
    artist: s.artist,
    sections: s.sections,
    queryLower: prep.queryLower,
    rawTokens: prep.rawTokens,
    evalTokens: prep.evalTokens,
  );
}

void main() {
  test('exact contiguous lyric phrase beats scattered token coverage', () {
    // The reported failure: `searchSongs('You are the wisdom')` ranked this
    // fragmented song *above* the one holding the phrase verbatim, and only
    // surfaced the right song once the query was widened. Driven through
    // SongEngine.searchSongs so this covers the real entry point.
    final engine = SongEngine.instance;
    engine.debugSetSongs([
      _song('exact', 'Wonderful', 'Some Artist', [
        'You are the wisdom before time began',
        'You are the power that has no name',
      ], section: 'Verse 1'),
      _song('fragmented', 'You Are The World', 'Wisdom Collective', [
        'The world stands still',
        'Wisdom has a name',
        'You are welcome here',
      ]),
    ]);

    const query = 'You are the wisdom';
    final short = engine.searchSongs(query).map((s) => s.id).toList();
    final widened = engine
        .searchSongs('$query before time began')
        .map((s) => s.id)
        .toList();
    expect(short.first, 'exact');
    expect(widened.first, 'exact');

    // And the tier, not luck, is what does it.
    expect(
      _score(engine.songs.firstWhere((s) => s.id == 'exact'), query),
      greaterThan(
        _score(engine.songs.firstWhere((s) => s.id == 'fragmented'), query),
      ),
    );
  });

  test(
    'title and artist phrase matches still outrank lyric phrase matches',
    () {
      const query = 'you are the lord';
      final inTitle = _song('in-title', 'You Are The Lord', 'Some Band', [
        'Sing unto the highest',
      ]);
      final inArtist = _song('in-artist', 'Wonderful', 'You Are The Lord', [
        'Sing unto the highest',
      ]);
      final inLyrics = _song('in-lyrics', 'Wonderful', 'Some Band', [
        'You are the Lord most high',
      ]);

      expect(_score(inTitle, query), greaterThan(_score(inLyrics, query)));
      expect(_score(inArtist, query), greaterThan(_score(inLyrics, query)));
    },
  );

  test('phrase matching survives punctuation in the lyric', () {
    // "Lord, come" must match the lyric "Lord, come and give you" — before,
    // the comma split the sequence and it silently fell back to token coverage.
    const query = 'lord come and give you';
    final punctuated = _song('punctuated', 'Some Song', 'Some Band', [
      'Lord, come and give you strength!',
    ]);
    final scattered = _song('scattered', 'Give', 'Lord Come You', [
      'Lord, we give you all',
      'Come and go',
    ]);

    expect(
      SongSearchRanker.phraseText('Lord, come  and--give!'),
      'lord come and give',
    );
    expect(_score(punctuated, query), greaterThan(_score(scattered, query)));
  });
}
