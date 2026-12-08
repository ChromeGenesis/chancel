import 'package:chancel/widgets/shared/interlinear_text.dart';
import 'package:flutter_test/flutter_test.dart';

class _Word {
  const _Word(this.english, this.strongs);
  final String english;
  final String strongs;
}

void main() {
  test('glosses align to KJV words even when source order differs', () {
    const kjv =
        'For God so loved the world, that he gave his only begotten Son.';
    final words = [
      const _Word('so', 'G3779'),
      const _Word('For', 'G1063'),
      const _Word('loved', 'G25'),
      const _Word('', 'G3588'),
      const _Word('God', 'G2316'),
      const _Word('the world', 'G2889'),
      const _Word('that', 'G5620'),
      const _Word('he gave', 'G1325'),
      const _Word('only begotten', 'G3439'),
      const _Word('Son', 'G5207'),
    ];

    final aligned = alignInterlinear(kjv, words, (w) => w.english);

    String idAt(String token) =>
        aligned.firstWhere((a) => a.kjvWord == token).interlinear?.strongs ??
        '';

    expect(idAt('For'), 'G1063');
    expect(idAt('God'), 'G2316');
    expect(idAt('so'), 'G3779');
    expect(idAt('loved'), 'G25');
    expect(idAt('the'), 'G2889');
    expect(idAt('he'), 'G1325');
    expect(idAt('only'), 'G3439');
    expect(idAt('Son.'), 'G5207');
  });

  test('empty glosses never consume a KJV word', () {
    const kjv = 'In the beginning God created the heaven and the earth.';
    final words = [
      const _Word('In the beginning', 'H7225'),
      const _Word('created', 'H1254'),
      const _Word('God', 'H430'),
      const _Word('and', 'H853'),
      const _Word('the heaven', 'H8064'),
      const _Word('the earth', 'H776'),
    ];

    final aligned = alignInterlinear(kjv, words, (w) => w.english);

    expect(aligned.map((a) => a.interlinear?.strongs ?? '').toList(), [
      'H7225',
      '',
      '',
      'H430',
      'H1254',
      'H8064',
      '',
      'H853',
      'H776',
      '',
    ]);
  });
}
