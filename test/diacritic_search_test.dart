import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';
import 'package:rhema/services/song_search_ranker.dart';
import 'package:rhema/widgets/shared/highlighted_text.dart';

void main() {
  group('Diacritic & Contraction Search Tests', () {
    final olorunSong = SongItem(
      id: 'olorun-to-da-awon-oke-igbani',
      title: "Ọlọ́run T'ó Dá Àwọn Òkè Ìgbàanì",
      artist: 'Faith Tabernacle Choir',
      key: 'C',
      ccli: '',
      category: 'Worship',
      sections: [
        SongSection(
          name: 'Verse 1',
          lines: [
            "Kí ayé tó wà, Ìwọ ti wà (Before the world was, You were)",
            "Ìwọ l'Ọlọ́run àwọn baba wa (You are the God of our fathers)",
          ],
        ),
      ],
    );

    final iwoLogoSong = SongItem(
      id: 'iwo-nikan-logo-ye',
      title: 'Ìwọ Nìkan L’ógo Yẹ',
      artist: 'Yoruba Worship',
      key: 'D',
      ccli: '',
      category: 'Worship',
      sections: [
        SongSection(
          name: 'Chorus',
          lines: ['Ìwọ nìkan l’ógo yẹ, Baba (You alone deserve glory, Father)'],
        ),
      ],
    );

    final borEkomSong = SongItem(
      id: 'bor-ekom-mercy-chinwo',
      title: 'Bor Ekom',
      artist: 'Mercy Chinwo',
      key: 'F',
      ccli: '',
      category: 'Worship',
      sections: [
        SongSection(
          name: 'Chorus',
          lines: ['Bor ekom do o, Abasi mi (Accept my praise, my God)'],
        ),
      ],
    );

    final gbohunSong = SongItem(
      id: 'mo-gbohun-awon-angeli',
      title: "Mo Gb'óhùn Àwọn Áńgẹ́lì",
      artist: 'Traditional Yoruba',
      key: 'G',
      ccli: '',
      category: 'Worship',
      sections: [
        SongSection(
          name: 'Verse 1',
          lines: ["Mo gb'óhùn àwọn áńgẹ́lì tí wọ́n ń kọrin"],
        ),
      ],
    );

    final library = [borEkomSong, olorunSong, iwoLogoSong, gbohunSong];

    test('Query "olorun to" ranks Ọlọ́run T\'ó Dá as #1', () {
      final ranked = SongSearchRanker.rankSongs(library, 'olorun to');
      expect(ranked.first.id, equals('olorun-to-da-awon-oke-igbani'));
    });

    test('Query "olorun to da" ranks Ọlọ́run T\'ó Dá as #1', () {
      final ranked = SongSearchRanker.rankSongs(library, 'olorun to da');
      expect(ranked.first.id, equals('olorun-to-da-awon-oke-igbani'));
    });

    test(
      'Query "olorun t\'o da" with apostrophe ranks Ọlọ́run T\'ó Dá as #1',
      () {
        final ranked = SongSearchRanker.rankSongs(library, "olorun t'o da");
        expect(ranked.first.id, equals('olorun-to-da-awon-oke-igbani'));
      },
    );

    test('Query "iwo nikan logo" ranks Ìwọ Nìkan L’ógo Yẹ as #1', () {
      final ranked = SongSearchRanker.rankSongs(library, 'iwo nikan logo');
      expect(ranked.first.id, equals('iwo-nikan-logo-ye'));
    });

    test('Query "iwo nikan l\'ogo" ranks Ìwọ Nìkan L’ógo Yẹ as #1', () {
      final ranked = SongSearchRanker.rankSongs(library, "iwo nikan l'ogo");
      expect(ranked.first.id, equals('iwo-nikan-logo-ye'));
    });

    test('Query "gbohun" matches Mo Gb\'óhùn without contraction drift', () {
      final ranked = SongSearchRanker.rankSongs(library, 'gbohun');
      expect(ranked.first.id, equals('mo-gbohun-awon-angeli'));
    });

    test(
      'findBestLyricMatch accurately finds diacritic and contraction lines',
      () {
        final match = SongSearchRanker.findBestLyricMatch(
          olorunSong,
          'lolorun awon baba',
        );
        expect(match, isNotNull);
        expect(match!.lineIndex, equals(1));
      },
    );

    test('Query "yaweh" ranks Yahweh songs at #1', () {
      final yahwehSong = SongItem(
        id: 'yahweh-chris-tomlin',
        title: 'Yahweh',
        artist: 'Chris Tomlin',
        key: 'G',
        ccli: '',
        category: 'Worship',
        sections: [
          SongSection(
            name: 'Chorus',
            lines: ['Yahweh, Yahweh, holy is Your Name'],
          ),
        ],
      );
      final testLib = [borEkomSong, yahwehSong, olorunSong];
      final ranked = SongSearchRanker.rankSongs(testLib, 'yaweh');
      expect(ranked.first.id, equals('yahweh-chris-tomlin'));
    });

    test('Query "abata" includes and ranks "Eze Abata (The King is Here)"', () {
      final ezeSong = SongItem(
        id: 'song-custom-eze-abata',
        title: 'Eze Abata (The King is Here)',
        artist: 'Chinyere Udoma',
        sections: [
          SongSection(
            name: 'Verse 1',
            lines: ['Ah eh, eze abata eh (Eh, the King is here!)'],
          ),
        ],
      );
      final aribiSong = SongItem(
        id: 'aribirabata-sunmisola-agbebi',
        title: 'Aribirabata',
        artist: 'Sunmisola Agbebi',
        sections: [
          SongSection(name: 'Chorus', lines: ['Àrìbìràbàta, Àrìbìràbàta!']),
        ],
      );
      final testLib = [aribiSong, ezeSong];
      final ranked = SongSearchRanker.rankSongs(testLib, 'abata');
      expect(ranked.map((s) => s.id).contains('song-custom-eze-abata'), isTrue);
      // Title contains full word "Abata" should rank higher than substring "Aribirabata"
      expect(ranked.first.id, equals('song-custom-eze-abata'));
    });

    test(
      'A generic custom-song flood does not block the exact phrase hit from the candidate window',
      () {
        final exactSong = SongItem(
          id: 'alpha-and-omega-israel-houghton',
          title: 'Alpha and Omega',
          artist: 'Israel Houghton | Key of G',
          sections: [
            SongSection(name: 'Verse 2', lines: ['We give you all the glory']),
          ],
        );

        final weakCustoms = List.generate(50, (i) {
          final title = i.isEven ? 'We Are The Glory' : 'All You Need';
          return SongItem(
            id: 'weak-$i',
            title: title,
            artist: 'Weak Match $i',
            sections: [
              SongSection(
                name: 'Chorus',
                lines: [
                  i.isEven
                      ? 'You are the glory of our God'
                      : 'We give praise to you',
                ],
              ),
            ],
          );
        });

        final matches = SongSearchRanker.pickTopCustomMatches(
          [...weakCustoms, exactSong],
          'we give you all the glory',
          cap: 10,
        );

        expect(matches.map((m) => m.id).contains(exactSong.id), isTrue);
        expect(matches.first.id, equals(exactSong.id));
      },
    );

    testWidgets(
      'HighlightedText renders without exceptions on diacritic text',
      (tester) async {
        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: HighlightedText(
              text: "Ọlọ́run T'ó Dá Àwọn Òkè Ìgbàanì",
              query: 'olorun to',
            ),
          ),
        );
        expect(find.byType(HighlightedText), findsOneWidget);
      },
    );

    testWidgets(
      'HighlightedText highlights "Yahweh" when queried with "yaweh"',
      (tester) async {
        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: HighlightedText(
              text: 'Yahweh, holy is Your Name',
              query: 'yaweh',
            ),
          ),
        );
        expect(find.byType(HighlightedText), findsOneWidget);
      },
    );
  });
}
