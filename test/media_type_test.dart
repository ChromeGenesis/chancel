import 'package:chancel/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('isVideoMediaPath', () {
    test('recognizes every container the importer accepts', () {
      for (final ext in ['mp4', 'mov', 'avi', 'mkv', 'webm', 'wmv']) {
        expect(isVideoMediaPath('/media/service.$ext'), isTrue, reason: ext);
      }
    });

    test('is case-insensitive', () {
      expect(isVideoMediaPath('/media/SERVICE.MKV'), isTrue);
      expect(isVideoMediaPath('/media/Service.WebM'), isTrue);
    });

    test('does not claim photos or empty paths', () {
      expect(isVideoMediaPath('/media/banner.jpg'), isFalse);
      expect(isVideoMediaPath('/media/banner.png'), isFalse);
      expect(isVideoMediaPath(''), isFalse);
      expect(isVideoMediaPath(null), isFalse);
    });

    test('only matches the suffix, not a name that contains it', () {
      expect(isVideoMediaPath('/media/mp4-notes.jpg'), isFalse);
      expect(isVideoMediaPath('/media/webm.png'), isFalse);
    });
  });

  test('a cue prefers its stored media type over the suffix', () {
    const videoCue = ServiceCueItem(
      id: 'cue',
      type: ServiceCueType.media,
      title: 'Clip',
      payload: {'mediaPath': '/media/clip.bin', 'mediaType': 'video'},
    );
    const photoCue = ServiceCueItem(
      id: 'cue2',
      type: ServiceCueType.media,
      title: 'Poster',
      payload: {'mediaPath': '/media/poster.mp4', 'mediaType': 'photo'},
    );

    expect(videoCue.mediaType, 'video');
    expect(photoCue.mediaType, 'photo');
    // The old firing path ignored this value and re-derived from the suffix.
    expect(isVideoMediaPath(videoCue.mediaPath), isFalse);
    expect(isVideoMediaPath(photoCue.mediaPath), isTrue);
  });
}
