import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';
import 'package:rhema/services/media_import_service.dart';
import 'package:rhema/widgets/shared/media_grid_query.dart';

void main() {
  MediaFileMeta meta(
    String path, {
    bool favourite = false,
    List<String> tags = const [],
    int useCount = 0,
    int lastUsed = 0,
  }) => MediaFileMeta(
    path: path,
    isFavourite: favourite,
    tags: tags,
    useCount: useCount,
    lastUsedAt: lastUsed,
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

    test('library order is the default (newest first)', () {
      expect(run(), paths);
    });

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

    test('recently used ranks by last firing', () {
      final byRecency = {
        'C:/media/a.mp4': meta('C:/media/a.mp4', useCount: 2, lastUsed: 900),
        'C:/media/b.mp4': meta('C:/media/b.mp4', useCount: 5, lastUsed: 100),
        'C:/media/c.mp4': meta('C:/media/c.mp4'),
      };
      final result = queryMediaPaths(
        paths: paths,
        searchQuery: '',
        sortBy: MediaGridSort.lastUsed,
        filter: MediaGridFilter.all,
        metaFor: (p) => byRecency[p] ?? MediaFileMeta(path: p),
        missingPaths: const {},
      );
      expect(result, [
        'C:/media/a.mp4',
        'C:/media/b.mp4',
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

    test('filename extraction is separator-agnostic', () {
      expect(mediaFileName('C:/media/a.mp4'), 'a.mp4');
      expect(mediaFileName(r'C:\media\a.mp4'), 'a.mp4');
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
      temp = await Directory.systemTemp.createTemp('rhema_media_test');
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

    test('different content does not collide', () async {
      final a = File('${temp.path}${Platform.pathSeparator}one.mp4');
      final b = File('${temp.path}${Platform.pathSeparator}two.mp4');
      await a.writeAsBytes(List<int>.filled(4096, 7));
      await b.writeAsBytes(List<int>.filled(4096, 9));

      expect(
        await MediaImportService.fingerprintOf(a),
        isNot(await MediaImportService.fingerprintOf(b)),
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
