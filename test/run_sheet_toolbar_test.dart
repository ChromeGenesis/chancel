// The run-sheet header toolbar is one Row of plan controls, plan actions,
// service stats, the run clock and the primary Add Item button. It used to be
// laid out with a Spacer, so as soon as the stats badge and the clock were both
// present it overflowed the window (a reported 125px of yellow stripes over the
// run-sheet). These tests pin the two halves of the fix: nothing overflows at
// realistic narrow widths, and the Add Item button — the one control that must
// stay reachable — is still on screen.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/screens/operator/order_of_service/order_of_service_view.dart';
import 'package:rhema/services/display_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpRunSheet(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 700);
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

  for (final width in <double>[1280, 1024, 900, 780]) {
    testWidgets('the header toolbar fits a ${width.toInt()}px window', (
      tester,
    ) async {
      await _pumpRunSheet(tester, width);

      // A RenderFlex overflow reports through FlutterError during layout, which
      // fails the test on its own; asserting it here names the failure.
      expect(tester.takeException(), isNull);

      // The stats cluster may scroll sideways at these widths, but the primary
      // action has to be laid out and hit-testable.
      expect(find.text('Add Item'), findsOneWidget);
      expect(
        find.textContaining('done'),
        findsOneWidget,
        reason: 'progress stays visible in the header',
      );
    });
  }
}
