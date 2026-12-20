import 'package:chancel/models/app_enums.dart';
import 'package:chancel/services/settings_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('song sort order survives a cold load and flushes on demand', () async {
    SharedPreferences.setMockInitialValues({
      'chancel_song_sort_order': 'most_used',
    });

    final settings = SettingsService.instance;
    await settings.init();
    expect(settings.songSortOrder, SongSortOrder.mostUsed);

    settings.songSortOrder = SongSortOrder.artist;
    await settings.flushPendingWrites();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('chancel_song_sort_order'), 'artist');
  });

  test('every stored sort id round-trips', () {
    for (final order in SongSortOrder.values) {
      expect(SongSortOrder.fromString(order.id), order);
    }
    expect(SongSortOrder.fromString(null), SongSortOrder.title);
    expect(SongSortOrder.fromString('unknown'), SongSortOrder.title);
  });
}
