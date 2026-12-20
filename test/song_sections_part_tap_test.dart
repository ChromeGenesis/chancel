import 'package:chancel/models/models.dart';
import 'package:chancel/screens/operator/songs/song_sections_pane.dart';
import 'package:chancel/services/display_sync.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // flutter_tester's one-time fontsChange message otherwise lands during
  // teardown and leaves a transient frame callback registered.
  SystemChannels.system.setMessageHandler((dynamic message) async => null);

  testWidgets('tapping a grouped lyric part fires that sub-slide', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final song = SongItem(
      id: 'song_synthetic_parts',
      title: 'Long Song',
      artist: 'Test Artist',
      sections: [
        SongSection(
          name: 'Verse 1',
          lines: List.generate(7, (i) => 'lyric line ${i + 1}'),
        ),
      ],
    );
    final sync = DisplaySyncService.instance;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 500,
            height: 700,
            child: SongSectionsPane(song: song),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2 slides'), findsOneWidget);
    expect(find.text('lyric line 7'), findsOneWidget);

    await tester.tap(find.text('lyric line 7'));
    await tester.pump(const Duration(seconds: 1));

    expect(sync.state.activeSongSlide?.songId, song.id);
    expect(sync.state.activeSongSlide?.slideIndex, 1);
  });

  testWidgets('part markers sit inline and compact beside the first lyric', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final song = SongItem(
      id: 'song_synthetic_parts_layout',
      title: 'Long Song',
      artist: 'Test Artist',
      sections: [
        SongSection(
          name: 'Verse 1',
          lines: List.generate(7, (i) => 'lyric line ${i + 1}'),
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 500,
            height: 700,
            child: SongSectionsPane(song: song),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final number in ['1', '2']) {
      final marker = find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            widget.data == number &&
            widget.style?.fontSize == 9.5 &&
            widget.style?.height == 1.0,
      );
      expect(marker, findsOneWidget);

      final markerContainer = find
          .ancestor(of: marker, matching: find.byType(AnimatedContainer))
          .first;
      expect(tester.getSize(markerContainer), const Size(16, 16));

      final markerCenter = tester.getCenter(marker);
      final inlineRows = <int>[];
      for (var i = 1; i <= 7; i++) {
        final lineCenter = tester.getCenter(find.text('lyric line $i'));
        if ((lineCenter.dy - markerCenter.dy).abs() < 8 &&
            lineCenter.dx > markerCenter.dx) {
          inlineRows.add(i);
        }
      }
      expect(
        inlineRows,
        hasLength(1),
        reason: 'part $number marker should align with one lyric row',
      );
    }
  });
}
