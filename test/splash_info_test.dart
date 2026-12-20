import 'package:chancel/models/display_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ChurchSplashInfo JSON', () {
    test('defaults new splashes to Facade and retires Editorial', () {
      expect(ChurchSplashInfo().template, 'horizon');
      expect(
        ChurchSplashInfo.fromJson({
          'name': 'Grace Chapel',
          'template': 'clean',
        }).template,
        'horizon',
      );
      expect(
        ChurchSplashInfo.fromJson({'name': 'Grace Chapel'}).template,
        'horizon',
      );
    });

    test('repairs a built-in id that disagrees with its layout', () {
      final info = ChurchSplashInfo.fromJson({
        'name': 'Grace Chapel',
        'template': 'cross_clean',
        'id': 'tpl-clean',
      });

      expect(info.template, 'cross_clean');
      expect(info.id, 'tpl-cross_clean');
    });

    test('keeps a custom template id', () {
      final info = ChurchSplashInfo.fromJson({
        'name': 'Easter',
        'template': 'bold',
        'id': 'custom-123',
      });

      expect(info.template, 'bold');
      expect(info.id, 'custom-123');
    });

    test('round-trips a church logo path', () {
      final info = ChurchSplashInfo(
        name: 'Grace Chapel',
        template: 'cross_clean',
        id: 'tpl-cross_clean',
        imagePath: '/tmp/church-logo.png',
      );

      final decoded = ChurchSplashInfo.fromJson(info.toJson());
      expect(decoded.imagePath, '/tmp/church-logo.png');
      expect(decoded.id, 'tpl-cross_clean');
    });
  });
}
