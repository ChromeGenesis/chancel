import 'dart:io';

import 'package:chancel/services/asset_db_bootstrap.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late File db;
  late File stamp;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('chancel-asset-db-');
    db = File('${dir.path}/test.db');
    stamp = File('${db.path}.stamp');
  });

  tearDown(() async {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('missing or unreadable stamp requires a copy', () async {
    expect(AssetDbBootstrap.needsCopy(db, stamp, 2), isTrue);
    await db.writeAsBytes(const [1]);
    expect(AssetDbBootstrap.needsCopy(db, stamp, 2), isTrue);
    await stamp.writeAsString('not-a-number');
    expect(AssetDbBootstrap.needsCopy(db, stamp, 2), isTrue);
  });

  test('only older stamps are replaced, never newer ones', () async {
    await db.writeAsBytes(const [1]);
    await stamp.writeAsString('1');
    expect(AssetDbBootstrap.needsCopy(db, stamp, 2), isTrue);
    await stamp.writeAsString('2');
    expect(AssetDbBootstrap.needsCopy(db, stamp, 2), isFalse);
    await stamp.writeAsString('3');
    expect(AssetDbBootstrap.needsCopy(db, stamp, 2), isFalse);
  });

  test('writeStamp persists the current version', () async {
    AssetDbBootstrap.writeStamp(stamp, 7);
    expect(stamp.readAsStringSync(), '7');
  });
}
