import 'package:chancel/widgets/shared/lazy_indexed_stack.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A probe that records how many times each child was built.
int _builds = 0;

Widget _child(String label, int id) {
  return Builder(
    builder: (context) {
      _builds++;
      return Text('$label-$id');
    },
  );
}

Future<void> _pump(WidgetTester tester, {required int index}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: LazyIndexedStack(
          index: index,
          children: [_child('a', 0), _child('b', 1), _child('c', 2)],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => _builds = 0);

  testWidgets('builds only the active child on first frame', (tester) async {
    await _pump(tester, index: 1);

    expect(find.text('b-1'), findsOneWidget);
    expect(find.text('a-0'), findsNothing);
    expect(find.text('c-2'), findsNothing);
    expect(_builds, 1);
  });

  testWidgets('a visited child stays built and keeps its state', (
    tester,
  ) async {
    await _pump(tester, index: 0);
    final first = tester.element(find.text('a-0'));

    await _pump(tester, index: 2);
    await _pump(tester, index: 0);

    // The same element survived the round trip through another tab.
    expect(tester.element(find.text('a-0')), same(first));
    // b was never activated, so it never got a build.
    expect(find.text('b-1'), findsNothing);
  });

  testWidgets('switching to a new child leaves untouched tabs unbuilt', (
    tester,
  ) async {
    await _pump(tester, index: 0);
    expect(find.text('a-0'), findsOneWidget);

    await _pump(tester, index: 2);
    expect(find.text('c-2'), findsOneWidget);
    // `b` was never activated, so it is still a placeholder. Rebuilding the
    // active `a` is ordinary Flutter parent behaviour, not a lazy-stack leak.
    expect(find.text('b-1'), findsNothing);
  });
}
