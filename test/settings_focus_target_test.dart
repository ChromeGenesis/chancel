// "You need a key for X" gates open the dialog ON that credential.
//
// Every missing-key gate used to call the same zero-argument
// _openSettingsDialog(), so the dialog opened on Appearance & Theme with the
// key two panes away in a rail the operator has to read to find. The operator
// pressed a mic button and was asked to go looking.
//
// Pinned here: the dialog opens on the pane holding the credential with the
// caret in that input, and the pane search box does NOT steal the caret on the
// way — two autofocus claimants would fight and the search box would win.
//
// Dropped deliberately: the rail-listing / one-pane-at-a-time /
// search-hits-the-right-pane assertions that used to live in
// settings_modal_layout_test.dart. That file was restating visible UI
// structure and was deleted; the pane-selection contract is already covered
// below by checking which pane is rendered.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/widgets/settings/settings_modal.dart';
import 'package:chancel/widgets/settings/settings_search_index.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpSettings(
  WidgetTester tester, {
  SettingsFocusTarget? initialFocus,
}) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SettingsModal(initialFocus: initialFocus)),
    ),
  );
  await tester.pump();
  // Drains the mic scan's plugin failure path, the autofocus pass and the
  // post-frame focus request that carries the jump.
  await tester.pump(const Duration(milliseconds: 50));
}

/// The API key input carrying [hint] — matched by hint text because both key
/// fields are obscure and carry no visible label in the widget tree.
Finder keyField(String hint) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.hintText == hint,
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('the mic gate opens on Microphone & Speech with the key focused',
      (tester) async {
    await _pumpSettings(tester, initialFocus: SettingsFocusTarget.deepgramKey);

    expect(
      find.text('Deepgram Live Speech API Key'),
      findsOneWidget,
      reason: 'the pane holding the key must be the one rendered',
    );

    final key = tester.widget<TextField>(
      keyField('Paste Deepgram API Key (nova-3 model)'),
    );
    expect(
      key.focusNode?.hasFocus,
      isTrue,
      reason: 'the operator should be able to paste straight into the key',
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).first).focusNode?.hasFocus,
      isFalse,
      reason: 'the pane search autofocusing would fight the key field for the '
          'caret and win, landing the operator back where they started',
    );
  });

  testWidgets('the correction target opens the correction pane', (tester) async {
    await _pumpSettings(tester, initialFocus: SettingsFocusTarget.correctionKey);

    expect(
      find.text('AI Citation Correction'),
      findsWidgets,
      reason: 'the correction pane must be the one rendered',
    );
    expect(
      find.text('Deepgram Live Speech API Key'),
      findsNothing,
      reason: 'exactly one pane renders, and it must be the right one',
    );
  });

  testWidgets('duplicate review moved into Settings and is reachable there', (
    tester,
  ) async {
    await _pumpSettings(tester);
    await tester.tap(find.text('Songs & Lyrics'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(
      find.text('Review duplicate songs'),
      findsOneWidget,
      reason: 'library upkeep must live somewhere reachable, not only in the '
          'songs browse toolbar',
    );

    // The new pane has to be indexed, or it is invisible to an operator
    // browsing settings rather than clicking the rail.
    await tester.enterText(find.byType(TextField).first, 'duplicate');
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('SONGS & LYRICS'), findsOneWidget);
  });
}
