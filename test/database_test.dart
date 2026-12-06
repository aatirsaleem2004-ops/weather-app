import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:weather_app/models/weather.dart';
import 'package:weather_app/services/database_helper.dart';

void main() {
  late Directory tmp;
  late DatabaseHelper db;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('weather_app_test_');
    db = DatabaseHelper(dbPath: p.join(tmp.path, 'test.db'));
    await db.init();
  });

  tearDown(() async {
    await db.close();
    await tmp.delete(recursive: true);
  });

  const vehari = SearchResult(
    name: 'Vehari',
    region: 'Punjab',
    country: 'Pakistan',
    lat: 30.045,
    lon: 72.35,
  );
  const lahore = SearchResult(
    name: 'Lahore',
    region: 'Punjab',
    country: 'Pakistan',
    lat: 31.5204,
    lon: 74.3587,
  );

  test('favourites CRUD', () async {
    expect(await db.listFavorites(), isEmpty);
    expect(await db.isFavorite(vehari.lat, vehari.lon), isFalse);
    await db.addFavorite(vehari);
    await db.addFavorite(lahore);
    var favs = await db.listFavorites();
    expect(favs.length, 2);
    expect(await db.isFavorite(vehari.lat, vehari.lon), isTrue);
    // Re-adding the same place does not duplicate it.
    await db.addFavorite(vehari);
    favs = await db.listFavorites();
    expect(favs.length, 2);
    await db.removeFavorite(favs.first.id!);
    expect((await db.listFavorites()).length, 1);
  });

  test('recent searches keep max 10, newest first', () async {
    for (var i = 0; i < 12; i++) {
      await db.addRecent(
        SearchResult(
          name: 'City$i',
          region: 'R',
          country: 'Pakistan',
          lat: i.toDouble(),
          lon: i.toDouble(),
        ),
      );
    }
    final recents = await db.listRecents();
    expect(recents.length, 10);
    expect(recents.first.name, 'City11');
    await db.clearRecents();
    expect(await db.listRecents(), isEmpty);
  });

  test('settings get/set round-trips', () async {
    expect(await db.getSetting('temperature_unit'), isNull);
    await db.setSetting('temperature_unit', 'fahrenheit');
    expect(await db.getSetting('temperature_unit'), 'fahrenheit');
    await db.setSetting('temperature_unit', 'celsius');
    expect(await db.getSetting('temperature_unit'), 'celsius');
    await db.setSetting('sound_effects', 'true');
    expect(await db.getSetting('sound_effects'), 'true');
  });

  test('weather cache save/get', () async {
    const key = '30.0450,72.3500';
    expect(await db.getCache(key), isNull);
    await db.saveCache(key, '{"temp":18}');
    expect(await db.getCache(key), '{"temp":18}');
    expect(await db.getCacheRawForTest(key), '{"temp":18}');
  });
}
