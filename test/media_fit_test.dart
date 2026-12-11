import 'package:chancel/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('media fit survives display-state JSON', () {
    final state = DisplayState(
      contentType: ContentType.photo,
      activePhotoPath: '/tmp/poster.jpg',
      mediaFit: MediaFitMode.fill,
      imageZoom: 1.4,
      imageFocusX: -0.25,
      imageFocusY: 0.5,
    );

    final restored = DisplayState.fromJson(state.toJson());

    expect(restored.mediaFit, MediaFitMode.fill);
    expect(restored.imageZoom, 1.4);
    expect(restored.imageFocusX, -0.25);
    expect(restored.imageFocusY, 0.5);
  });

  test('unknown or missing fit falls back to smart', () {
    expect(MediaFitMode.fromStorage(null), MediaFitMode.smart);
    expect(MediaFitMode.fromStorage('nonsense'), MediaFitMode.smart);
    expect(MediaFitMode.fromStorage('fill'), MediaFitMode.fill);
  });

  test('per-file fit survives copyWith', () {
    const meta = MediaFileMeta(
      path: '/tmp/poster.jpg',
      displayFit: MediaFitMode.fill,
    );
    expect(meta.copyWith(isFavourite: true).displayFit, MediaFitMode.fill);
  });
}
