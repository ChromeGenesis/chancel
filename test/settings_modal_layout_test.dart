// Settings dialog structure: a section rail on the left, ONE pane on the
// right, and a search field that is focused the moment the dialog opens.
//
// The dialog used to split its five panes across two independently scrolling
// columns (four left, one right) with no stated reason, so finding a setting
// meant scrolling both and guessing which side owned it. These tests pin the
// replacement: the rail lists every pane, exactly one pane is rendered, and
// typing a setting's name reaches the pane that holds it.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/widgets/settings/settings_modal.dart';
import 'package:rhema/widgets/settings/settings_search_index.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpSettings(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    const MaterialApp(home: Scaffold(body: SettingsModal())),
  );
  await tester.pump();
  // Drains the mic scan's plugin failure path and the first autofocus pass.
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('the search field is focused as soon as the dialog opens', (
    tester,
  ) async {
    await _pumpSettings(tester);

    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(
      field.focusNode?.hasFocus,
      isTrue,
      reason: 'the operator should be able to type their way to a setting',
    );
  });

  testWidgets('the rail lists every pane and renders one at a time', (
    tester,
  ) async {
    await _pumpSettings(tester);

    // Every indexed pane is offered up front.
    for (final section in kSettingsSections) {
      expect(
        find.text(section.title),
        findsOneWidget,
        reason: '${section.title} is missing from the rail',
      );
    }

    // Only the selected pane's own content is rendered.
    expect(find.text('Deepgram Live Speech API Key'), findsNothing);

    await tester.tap(find.text('Microphone & Speech'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Deepgram Live Speech API Key'), findsOneWidget);
  });

  testWidgets('searching "lines per slide" reaches the projector pane', (
    tester,
  ) async {
    await _pumpSettings(tester);

    await tester.enterText(find.byType(TextField).first, 'lines per slide');
    await tester.pump(const Duration(milliseconds: 200));

    // Results render the pane whole, titled through SectionLabel (ALL CAPS).
    expect(find.text('PROJECTOR & SCREENS'), findsOneWidget);
    expect(find.text('LINES PER SLIDE'), findsOneWidget);
    expect(find.text('5 lines (Default)'), findsOneWidget);
  });
}
