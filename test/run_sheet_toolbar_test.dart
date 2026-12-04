// The run-sheet header toolbar is one Row of plan controls, plan actions,
// service stats, the run clock and the primary Add Item button. It used to be
// laid out with a Spacer, so as soon as the stats badge and the clock were both
// present it overflowed the window — a reported 125px of yellow stripes over
// the run sheet.
//
// One case, at the narrowest width the app supports. The toolbar used to be
// checked at four widths; the extra cases only re-ran the same layout at widths
// where it already passed, and a wider window cannot be the one that overflows.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/screens/operator/order_of_service/order_of_service_view.dart';
import 'package:chancel/services/display_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app's minimum window width (1040) minus the operator sidebar.
const double kTightestWindow = 780;

Future<void> _pumpRunSheet(WidgetTester tester) async {
  tester.view.physicalSize = const Size(kTightestWindow, 700);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    const MaterialApp(home: Scaffold(body: OrderOfServiceView())),
  );
  await tester.pump();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    DisplaySyncService.instance.setPreviewMode(false);
  });

  testWidgets('the header toolbar fits the tightest window without overflowing', (
    tester,
  ) async {
    await _pumpRunSheet(tester);

    // A RenderFlex overflow reports through FlutterError during layout, which
    // fails the test on its own; asserting it here names the failure.
    expect(
      tester.takeException(),
      isNull,
      reason: 'the stats cluster and clock must not push the row past '
          '$kTightestWindow px — that is the reported stripe bug',
    );

    // The stats cluster may scroll sideways at this width, but the primary
    // action has to be laid out and hit-testable.
    expect(find.text('Add Item'), findsOneWidget);
  });
}
