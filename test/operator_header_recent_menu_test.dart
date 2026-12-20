import 'package:chancel/models/models.dart';
import 'package:chancel/screens/operator/operator_header.dart';
import 'package:chancel/services/display_sync.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SystemChannels.system.setMessageHandler((dynamic message) async => null);

  testWidgets('recent live items opens and closes on the same frame', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final sync = DisplaySyncService.instance;
    sync.setLiveVerse(
      VerseItem(
        reference: 'John 3:16',
        book: 'John',
        chapter: 3,
        verse: 16,
        text: 'For God so loved the world',
      ),
    );
    final level = ValueNotifier<double>(0);
    addTearDown(level.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OperatorHeader(
            isListening: false,
            audioLevel: level,
            onToggleListening: () {},
            onLaunchProjector: () {},
            onOpenCompanion: () {},
            onOpenSettings: () {},
            onShowShortcuts: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(sync.canUndoAir, isTrue);
    final popup = tester.widget<PopupMenuButton<int>>(
      find.byType(PopupMenuButton<int>),
    );
    expect(popup.popUpAnimationStyle, AnimationStyle.noAnimation);

    await tester.tap(find.byTooltip('Recent live items'));
    await tester.pump();
    expect(find.text('RECENT LIVE ITEMS'), findsOneWidget);
    expect(find.text('Mcfan Sanctuary'), findsOneWidget);

    await tester.tap(find.text('Mcfan Sanctuary'));
    await tester.pump();
    expect(find.text('RECENT LIVE ITEMS'), findsNothing);
    expect(sync.state.contentType, ContentType.splash);

    await tester.pump(const Duration(seconds: 1));
  });
}
