import 'package:chancel/models/models.dart';
import 'package:chancel/services/display_theme_renderer.dart';
import 'package:chancel/services/splash_templates.dart';
import 'package:chancel/widgets/shared/projection_content_fit.dart';
import 'package:chancel/widgets/splash/church_splash_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every built-in splash layout is a hand-composed lockup with rules,
/// ornaments and multi-line text. Layout overflow only shows up when the
/// widget is actually laid out, so this pumps all built-ins on a
/// projector-sized stage and inside a deck-card-sized preview.
///
/// The name and tagline are deliberately the real long ones: a short fixture
/// would let a lockup pass here and still break on the church's own text.
const _name = 'Mcfan Sanctuary';
const _tagline = 'Magnitude of Christ For All Nations Outreach';

ChurchSplashInfo _splash(String template, {String name = _name}) {
  return ChurchSplashInfo(name: name, tagline: _tagline, template: template);
}

Future<void> _pumpProjector(
  WidgetTester tester,
  ChurchSplashInfo splash,
) async {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final base = DisplayThemeRenderer.getBaseFontSize('max');
  final header = DisplayThemeRenderer.getHeaderFontSize('auto', base);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: ProjectionContentFit(
            maxWidth: 1728,
            child: ChurchSplashView(
              logo: splash,
              nameFontSize: header,
              taglineFontSize: header * 0.5,
              emblemSize: 100,
              stageSize: const Size(1920, 1080),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  // Flutter's first font-collection notification arrives on a platform
  // message just after the first frame. Let it land while the tree is alive;
  // otherwise the harness reports the pending callback after disposal.
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpCard(WidgetTester tester, ChurchSplashInfo splash) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: SizedBox(
            width: 385,
            height: 168,
            child: FittedBox(
              fit: BoxFit.contain,
              child: ChurchSplashView(
                logo: splash,
                nameFontSize: 24,
                taglineFontSize: 9,
                emblemSize: 48,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final template in kSplashTemplates) {
    testWidgets('${template.label} renders on the projector', (tester) async {
      await _pumpProjector(tester, _splash(template.id));

      // Some layouts transform the name, so assert that the lockup drew
      // something rather than an exact string.
      expect(find.byType(Text), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('${template.label} renders in a deck card', (tester) async {
      await _pumpCard(tester, _splash(template.id));

      expect(find.byType(Text), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a one-word name stays whole in the Facade family', (
    tester,
  ) async {
    await _pumpProjector(tester, _splash('horizon', name: 'Chapel'));

    expect(find.text('Chapel'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the legacy clean id falls back to Facade', (tester) async {
    await _pumpProjector(tester, _splash('clean', name: 'Chapel'));

    expect(find.text('Chapel'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a long name stays on the stage without overflowing', (
    tester,
  ) async {
    await _pumpProjector(
      tester,
      _splash(
        'horizon',
        name: 'Grace Community Fellowship Church of the Living God',
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('a static splash keeps no animation ticker alive', (
    tester,
  ) async {
    final splash = ChurchSplashInfo(
      name: _name,
      tagline: _tagline,
      template: 'horizon',
      animation: 'breathe',
      animationIntensity: 0,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChurchSplashView(
            logo: splash,
            nameFontSize: 68,
            taglineFontSize: 34,
            animate: true,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  test('the Facade family is registered and unknown ids fall back to it', () {
    final ids = kSplashTemplates.map((template) => template.id).toList();
    expect(
      ids,
      containsAll(['horizon', 'twin_spires', 'rose_window', 'arcade']),
    );
    expect(ids, isNot(contains('clean')));
    expect(splashTemplateById('clean').id, 'horizon');
    expect(splashTemplateById('retired-template').id, 'horizon');
  });

  test('every built-in has a label and a description', () {
    for (final template in kSplashTemplates) {
      expect(template.label.trim(), isNotEmpty, reason: template.id);
      expect(template.description.trim(), isNotEmpty, reason: template.id);
    }
  });
}
