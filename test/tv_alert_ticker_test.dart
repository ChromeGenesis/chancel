import 'package:chancel/models/alert_models.dart';
import 'package:chancel/screens/tv/tv_alert_ticker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // flutter_tester sends a one-time fontsChange system message shortly after
  // startup. PaintingBinding forwards it to every attached RenderParagraph,
  // which schedules a transient frame callback. When that message lands
  // during the first test, flutter_test fails teardown with "An animation is
  // still running even after the widget tree was disposed." Fonts do not
  // change during a widget test, so drop the notification.
  SystemChannels.system.setMessageHandler((dynamic message) async => null);

  testWidgets('projector alert band scales with the stage height', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final alert = AlertItem(id: 'a1', text: 'Youth vigil starts at 6 PM');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: TvAlertTicker(alert: alert),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      tester.getSize(find.byType(TvAlertTicker)).height,
      closeTo(151.2, 0.5),
    );
    // The projector pre-rasterizes the text; previews keep the live Text.
    final image = tester.widget<RawImage>(find.byType(RawImage)).image;
    expect(image, isNotNull);
    expect(image!.height, greaterThan(60));
  });

  testWidgets('preview alert band keeps its compact height', (tester) async {
    final alert = AlertItem(id: 'a2', text: 'Preview alert');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: TvAlertTicker(alert: alert, isPreview: true),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.getSize(find.byType(TvAlertTicker)).height, 34);
    final text = tester.widget<Text>(find.text(alert.text));
    expect(text.style!.fontSize, 13);
  });

  test('heightOf scales for the projector but never for a preview', () {
    expect(TvAlertTicker.heightOf(isPreview: true, stageHeight: 2160), 34);
    expect(
      TvAlertTicker.heightOf(isPreview: false, stageHeight: 2160),
      closeTo(240, 0.01),
    );
    expect(
      TvAlertTicker.heightOf(isPreview: false, stageHeight: 720),
      closeTo(100.8, 0.01),
    );
  });
}
