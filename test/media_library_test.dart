import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/models/models.dart';
import 'package:chancel/services/media_import_service.dart';
import 'package:chancel/widgets/shared/media_grid_query.dart';

/// Two independent risks are pinned here:
///
///   - the media grid query, where the non-obvious parts are case-insensitive
///     name sorting, stable tie-breaking under "most used", tag-filter
///     normalisation ("Easter" must find the stored "easter") and searching
///     the FILENAME rather than the folder path;
///   - the import fingerprint, where the failure that matters is a
///     size-and-tail collision (identical length, one differing byte at the
///     end) silently re-importing a duplicate, and an unreadable file
///     throwing instead of degrading to "no fingerprint".
///
/// Dropped deliberately: the default-order restatement, the recently-used
/// sort (restates the most-used ranking on a different field), the
/// separator-agnostic filename extractor, the different-content collision
/// probe (restated by the tail test), and no UI-structure or layout
/// assertions.
void main() {
  MediaFileMeta meta(
    String path, {
    bool favourite = false,
    List<String> tags = const [],
    int useCount = 0,
  }) => MediaFileMeta(
    path: path,
    isFavourite: favourite,
    tags: tags,
    useCount: useCount,
  );

  group('media grid query', () {
    final paths = ['C:/media/b.mp4', 'C:/media/a.mp4', 'C:/media/c.mp4'];
    final metaByPath = {
      'C:/media/b.mp4': meta('C:/media/b.mp4', favourite: true, useCount: 5),
      'C:/media/a.mp4': meta('C:/media/a.mp4', tags: ['easter'], useCount: 2),
      'C:/media/c.mp4': meta('C:/media/c.mp4'),
    };

    List<String> run({
      String search = '',
      String sort = MediaGridSort.newest,
      String filter = MediaGridFilter.all,
      Set<String> missing = const {},
    }) => queryMediaPaths(
      paths: paths,
      searchQuery: search,
      sortBy: sort,
      filter: filter,
      metaFor: (p) => metaByPath[p] ?? MediaFileMeta(path: p),
      missingPaths: missing,
    );

    test('name sort is case-insensitive and oldest reverses', () {
      expect(run(sort: MediaGridSort.name), [
        'C:/media/a.mp4',
        'C:/media/b.mp4',
        'C:/media/c.mp4',
      ]);
      expect(run(sort: MediaGridSort.oldest), paths.reversed.toList());
    });

    test('most used ranks fired files first and keeps ties in library order', () {
      expect(run(sort: MediaGridSort.mostUsed), [
        'C:/media/b.mp4',
        'C:/media/a.mp4',
        'C:/media/c.mp4',
      ]);
    });

    test('favourite, tag and missing filters narrow the list', () {
      expect(run(filter: MediaGridFilter.favourites), ['C:/media/b.mp4']);
      expect(run(filter: MediaGridFilter.tag('easter')), ['C:/media/a.mp4']);
      // Tag filters are normalized: "Easter" must find the stored "easter".
      expect(run(filter: MediaGridFilter.tag('Easter')), ['C:/media/a.mp4']);
      expect(run(filter: MediaGridFilter.missing, missing: {'C:/media/c.mp4'}), [
        'C:/media/c.mp4',
      ]);
    });

    test('search matches the filename, not the folder path', () {
      expect(run(search: 'a.m'), ['C:/media/a.mp4']);
      expect(run(search: 'media/'), isEmpty);
    });

    test('tags normalize to trimmed lowercase unique values', () {
      expect(
        normalizeMediaTags([' Easter ', 'easter', '', 'Youth  Night']),
        ['easter', 'youth  night'],
      );
    });
  });

  group('media import fingerprint', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('chancel_media_test');
    });

    tearDown(() async {
      if (temp.existsSync()) await temp.delete(recursive: true);
    });

    test('identical content fingerprints the same across paths', () async {
      final a = File('${temp.path}${Platform.pathSeparator}one.mp4');
      final b = File('${temp.path}${Platform.pathSeparator}copy.mp4');
      await a.writeAsBytes(List<int>.generate(2000, (i) => i % 251));
      await b.writeAsBytes(await a.readAsBytes());

      expect(
        await MediaImportService.fingerprintOf(a),
        await MediaImportService.fingerprintOf(b),
      );
    });

    test('a same-length but different tail is caught', () async {
      final a = File('${temp.path}${Platform.pathSeparator}tail_a.mp4');
      final b = File('${temp.path}${Platform.pathSeparator}tail_b.mp4');
      final bytes = List<int>.filled(200000, 3);
      await a.writeAsBytes(bytes);
      await b.writeAsBytes([...bytes]..[bytes.length - 1] = 4);

      expect(await a.length(), await b.length());
      expect(
        await MediaImportService.fingerprintOf(a),
        isNot(await MediaImportService.fingerprintOf(b)),
      );
    });

    test('an unreadable file returns null instead of throwing', () async {
      final missing = File('${temp.path}${Platform.pathSeparator}nope.mp4');
      expect(await MediaImportService.fingerprintOf(missing), isNull);
    });
  });
}