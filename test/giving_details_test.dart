import 'package:chancel/models/giving_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GivingDetails', () {
    test('defaults to a Nigerian bank transfer with no invented details', () {
      const details = GivingDetails();
      expect(details.method, GivingMethod.bank);
      expect(details.bankRegion, BankRegion.nigeria);
      expect(details.bankName, isEmpty);
      expect(details.accountNumber, isEmpty);
      expect(details.isReady, isFalse);
      expect(details.validationError, isNull);
    });

    test('bank details are ready once all three fields are filled', () {
      const details = GivingDetails(
        bankName: 'Access Bank',
        accountName: 'Grace Chapel',
        accountNumber: '012 345 6789',
      );
      expect(details.cleanAccountNumber, '0123456789');
      expect(details.isReady, isTrue);
      expect(details.validationError, isNull);
      expect(GivingDetails.formatAccountNumber('0123456789'), '012 345 6789');
    });

    test('a partial or short bank entry is reported, not silently kept', () {
      const partial = GivingDetails(
        bankName: 'Access Bank',
        accountName: 'Grace Chapel',
      );
      expect(partial.isReady, isFalse);
      expect(partial.validationError, contains('10-digit'));

      const short = GivingDetails(
        bankName: 'Access Bank',
        accountName: 'Grace Chapel',
        accountNumber: '01234',
      );
      expect(short.validationError, contains('10 digits'));
    });

    test('US transfer needs a 9-digit ACH routing number', () {
      const ready = GivingDetails(
        method: GivingMethod.bank,
        bankRegion: BankRegion.unitedStates,
        bankName: 'Bank of America',
        accountName: 'Grace Chapel',
        accountNumber: '000123456789',
        routingNumber: '021000021',
      );
      expect(ready.isReady, isTrue);
      expect(ready.validationError, isNull);

      const shortRouting = GivingDetails(
        method: GivingMethod.bank,
        bankRegion: BankRegion.unitedStates,
        bankName: 'Bank of America',
        accountName: 'Grace Chapel',
        accountNumber: '000123456789',
        routingNumber: '0210000',
      );
      expect(shortRouting.isReady, isFalse);
      expect(shortRouting.validationError, contains('9 digits'));
    });

    test('international transfer needs an IBAN and SWIFT/BIC', () {
      const ready = GivingDetails(
        method: GivingMethod.bank,
        bankRegion: BankRegion.international,
        bankName: 'HSBC UK',
        accountName: 'Grace Chapel',
        iban: 'GB29 NWBK 6016 1331 9268 19',
        swiftCode: 'NWBKGB2L',
      );
      expect(ready.cleanIban, 'GB29NWBK60161331926819');
      expect(GivingDetails.formatIban(ready.cleanIban), contains(' '));
      expect(ready.isReady, isTrue);
      expect(ready.validationError, isNull);

      const noSwift = GivingDetails(
        method: GivingMethod.bank,
        bankRegion: BankRegion.international,
        bankName: 'HSBC UK',
        accountName: 'Grace Chapel',
        iban: 'GB29 NWBK 6016 1331 9268 19',
      );
      expect(noSwift.isReady, isFalse);
      expect(noSwift.validationError, contains('SWIFT'));
    });

    test('a church that does not use the slide can leave giving blank', () {
      const blank = GivingDetails(method: GivingMethod.link);
      expect(blank.validationError, isNull);
      expect(blank.isReady, isFalse);
    });

    test('the giving link accepts a pasted host and rejects half a URL', () {
      expect(
        GivingDetails.normalizeLink('church.org/give'),
        'https://church.org/give',
      );
      expect(
        GivingDetails.normalizeLink('https://church.org/give'),
        'https://church.org/give',
      );
      expect(GivingDetails.canEncodeLink('church.org/give'), isTrue);
      expect(GivingDetails.canEncodeLink('http://'), isFalse);
      expect(
        const GivingDetails(
          method: GivingMethod.link,
          link: 'church.org/give',
        ).isReady,
        isTrue,
      );
    });

    test('crypto keeps the coin and network together', () {
      const details = GivingDetails(
        method: GivingMethod.crypto,
        cryptoAsset: 'USDT',
        cryptoNetwork: 'TRC20',
        cryptoAddress: 'TQn9Y2khEsLJW1ChVWFMSMeRDow5KcbLSE',
      );
      expect(details.isReady, isTrue);
      expect(details.validationError, isNull);
      expect(GivingDetails.defaultCryptoNetwork('BTC'), 'Bitcoin');
      expect(GivingDetails.cryptoNetworks['USDT'], contains('TRC20'));
      expect(
        const GivingDetails(
          method: GivingMethod.crypto,
          cryptoAsset: 'USDT',
          cryptoNetwork: 'TRC20',
          cryptoAddress: 'too short',
        ).validationError,
        contains('too short'),
      );
    });

    test('JSON round-trips every method and all fields', () {
      const details = GivingDetails(
        method: GivingMethod.crypto,
        bankRegion: BankRegion.international,
        bankName: 'Zenith Bank',
        accountName: 'Grace Chapel',
        accountNumber: '0123456789',
        routingNumber: '021000021',
        iban: 'GB29NWBK60161331926819',
        swiftCode: 'NWBKGB2L',
        link: 'https://church.org/give',
        cryptoAsset: 'BTC',
        cryptoNetwork: 'Bitcoin',
        cryptoAddress: 'bc1qexampleaddress000000000000000000000',
      );
      expect(GivingDetails.fromJson(details.toJson()), details);
      expect(details.toJson()['version'], 2);
    });

    test('an unknown method falls back to bank without losing fields', () {
      final details = GivingDetails.fromJson({
        'method': 'unknown-from-a-newer-build',
        'link': 'https://church.org/give',
      });
      expect(details.method, GivingMethod.bank);
      expect(details.bankRegion, BankRegion.nigeria);
      expect(details.link, 'https://church.org/give');
    });
  });
}
