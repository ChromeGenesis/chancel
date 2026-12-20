import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:chancel/models/giving_models.dart';
import 'package:chancel/widgets/splash/giving_template.dart';
import 'package:chancel/widgets/shared/giving_qr.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _cryptoAddress = 'TNVr9Q4mK2sV7pXc3LbY8hJd6FwA5uZgNq';

Future<void> _pumpGiving(
  WidgetTester tester,
  GivingDetails giving, {
  Size size = const Size(1920, 1080),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.black,
        body: SizedBox.expand(
          child: GivingTemplate(
            nameFontSize: 68,
            taglineFontSize: 24,
            giving: giving,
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

GivingQr _qr(WidgetTester tester) =>
    tester.widget<GivingQr>(find.byType(GivingQr));

void main() {
  group('GivingTemplate QR payload', () {
    testWidgets('a crypto wallet is encoded exactly as entered', (
      tester,
    ) async {
      await _pumpGiving(
        tester,
        const GivingDetails(
          method: GivingMethod.crypto,
          cryptoAddress: _cryptoAddress,
        ),
      );

      // Wallets scan the address itself. Prefixing a scheme turns the wallet
      // address into a URL the wallet cannot use.
      expect(_qr(tester).data, _cryptoAddress);
      expect(find.byType(GivingQr), findsOneWidget);
    });

    testWidgets('a giving link is encoded as a full web address', (
      tester,
    ) async {
      await _pumpGiving(
        tester,
        const GivingDetails(method: GivingMethod.link, link: 'church.org/give'),
      );

      expect(_qr(tester).data, 'https://church.org/give');
    });
  });

  testWidgets('a wallet address is never silently turned into a URL', (
    tester,
  ) async {
    // Two different payloads must produce two different codes. If the QR
    // widget normalizes both (the old behaviour), the raw address becomes
    // `https://<address>` and both codes are identical — a wallet can no
    // longer read the address.
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const [
              RepaintBoundary(
                key: ValueKey('raw'),
                child: GivingQr(data: _cryptoAddress, size: 140),
              ),
              RepaintBoundary(
                key: ValueKey('url'),
                child: GivingQr(data: 'https://$_cryptoAddress', size: 140),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<Uint8List> pixels(String key) async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(ValueKey(key)),
      );
      final image = await boundary.toImage(pixelRatio: 1);
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      return data!.buffer.asUint8List();
    }

    late Uint8List raw;
    late Uint8List url;
    await tester.runAsync(() async {
      raw = await pixels('raw');
      url = await pixels('url');
    });

    expect(raw, isNot(equals(url)));
  });

  group('GivingTemplate bank regions', () {
    testWidgets('Nigeria shows the grouped NUBAN', (tester) async {
      await _pumpGiving(
        tester,
        const GivingDetails(
          bankName: 'Access Bank',
          accountName: 'Grace Chapel',
          accountNumber: '0123456789',
        ),
      );

      expect(find.text('BANK TRANSFER · NGN'), findsOneWidget);
      expect(find.text('012 345 6789'), findsOneWidget);
      expect(find.byType(GivingQr), findsNothing);
    });

    testWidgets('US shows the ACH routing number and account', (tester) async {
      await _pumpGiving(
        tester,
        const GivingDetails(
          bankRegion: BankRegion.unitedStates,
          bankName: 'Grace Bank',
          accountName: 'Grace Chapel',
          accountNumber: '123456789',
          routingNumber: '021000021',
        ),
      );

      expect(find.text('USD TRANSFER · ACH'), findsOneWidget);
      expect(find.text('ACH ROUTING'), findsOneWidget);
      expect(find.text('021000021'), findsOneWidget);
      expect(find.text('123456789'), findsOneWidget);
    });

    testWidgets('International shows the grouped IBAN and SWIFT', (
      tester,
    ) async {
      await _pumpGiving(
        tester,
        const GivingDetails(
          bankRegion: BankRegion.international,
          bankName: 'West Bank',
          accountName: 'Grace Chapel',
          iban: 'GB82WEST12345698765432',
          swiftCode: 'WESTGB2L',
        ),
      );

      expect(find.text('INTERNATIONAL TRANSFER'), findsOneWidget);
      expect(find.text('GB82 WEST 1234 5698 7654 32'), findsOneWidget);
      expect(find.text('WESTGB2L'), findsOneWidget);
    });
  });

  group('GivingTemplate fallbacks and scale', () {
    testWidgets('empty giving falls back to the thank-you card', (
      tester,
    ) async {
      await _pumpGiving(tester, const GivingDetails());

      expect(find.text('Thank you for your generosity'), findsOneWidget);
      expect(find.byType(GivingQr), findsNothing);
    });

    testWidgets('an incomplete bank entry never reaches the congregation', (
      tester,
    ) async {
      await _pumpGiving(
        tester,
        const GivingDetails(bankName: 'Access Bank', accountName: 'Grace'),
      );

      expect(find.text('Thank you for your generosity'), findsOneWidget);
      expect(find.text('Access Bank'), findsNothing);
    });

    testWidgets('the QR dominates the slide at fullscreen size', (
      tester,
    ) async {
      await _pumpGiving(
        tester,
        const GivingDetails(
          method: GivingMethod.link,
          link: 'https://church.org/give',
        ),
      );

      expect(tester.takeException(), isNull);
      final stage = tester.getSize(find.byType(GivingTemplate));
      final qr = tester.getSize(find.byType(GivingQr));
      expect(qr.width / stage.width, greaterThan(0.35));
      expect(qr.height / stage.height, greaterThan(0.55));
    });

    testWidgets('the slide also fits a 720p stage', (tester) async {
      await _pumpGiving(
        tester,
        const GivingDetails(
          method: GivingMethod.crypto,
          cryptoAddress: _cryptoAddress,
        ),
        size: const Size(1280, 720),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(GivingQr), findsOneWidget);
    });

    testWidgets('bank details fit a 720p stage', (tester) async {
      await _pumpGiving(
        tester,
        const GivingDetails(
          bankRegion: BankRegion.unitedStates,
          bankName: 'Grace Bank',
          accountName: 'Grace Chapel International',
          accountNumber: '123456789',
          routingNumber: '021000021',
        ),
        size: const Size(1280, 720),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('123456789'), findsOneWidget);
    });

    testWidgets('bank account numbers stay readable from the back row', (
      tester,
    ) async {
      const giving = GivingDetails(
        bankRegion: BankRegion.unitedStates,
        bankName: 'Grace Bank',
        accountName: 'Grace Chapel International',
        accountNumber: '123456789',
        routingNumber: '021000021',
      );

      await _pumpGiving(tester, giving);
      final fullSize = tester.widget<Text>(find.text('123456789'));
      expect(fullSize.style?.fontSize, greaterThanOrEqualTo(56));

      await _pumpGiving(tester, giving, size: const Size(1280, 720));
      final hdSize = tester.widget<Text>(find.text('123456789'));
      expect(hdSize.style?.fontSize, greaterThanOrEqualTo(36));
    });

    testWidgets('international details fit a 720p stage', (tester) async {
      await _pumpGiving(
        tester,
        const GivingDetails(
          bankRegion: BankRegion.international,
          bankName: 'West Bank',
          accountName: 'Grace Chapel International',
          iban: 'GB82WEST12345698765432',
          swiftCode: 'WESTGB2L',
        ),
        size: const Size(1280, 720),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('GB82 WEST 1234 5698 7654 32'), findsOneWidget);
    });
  });
}
