import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:weather_app/models/weather.dart';
import 'package:weather_app/screens/map_screen.dart';
import 'package:weather_app/services/database_helper.dart';
import 'package:weather_app/services/sample_data.dart';
import 'package:weather_app/services/weather_api.dart';

/// Map title + favourite chips (v1.2.49): the sidebar's `.map-head`
/// ("Map" + "Esri World Street Map · free, no API key") and `.map-chips`
/// (current place + favourites, with "18° · Overcast" temps) above the
/// map. Tapping a chip loads that place's weather — the screen pops
/// with the place, like tapping a favourite pin.
///
/// Seeding follows the search-screen rule (see
/// test/search_screen_test.dart): seed in a setUp, never in the test
/// body — a sqflite write inside the test's fake-async zone poisons
/// the next pumpWidget.
void main() {
  late Directory tmp;
  late DatabaseHelper db;
  late WeatherApi api;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // flutter_map's TileLayer asks path_provider for the cache
    // directory — no implementation in tests, so mock the channel
    // (see test/map_zoom_test.dart). Tile loads fail gracefully and
    // are swallowed by the tile layer.
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall call) async {
        if (call.method == 'getApplicationCacheDirectory') return '/tmp';
        return null;
      },
    );
  });

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('weather_app_map_test_');
    db = DatabaseHelper(dbPath: p.join(tmp.path, 'test.db'));
    await db.init();
    api = WeatherApi();
    await db.addFavorite(
      const SearchResult(
        name: 'Lahore',
        region: 'Punjab',
        country: 'Pakistan',
        lat: 31.5204,
        lon: 74.3587,
      ),
    );
  });

  tearDown(() async {
    await db.close();
    await tmp.delete(recursive: true);
  });

  Future<void> pumpMap(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MapScreen(
          db: db,
          api: api,
          weather: SampleData.vehari(),
        ),
      ),
    );
    // initState loads favourites from the db asynchronously.
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  group('Map title + chips (v1.2.49)', () {
    testWidgets('title and subtitle render above the map',
        (tester) async {
      await pumpMap(tester);
      expect(find.text('Map'), findsOneWidget);
      expect(
        find.text('Esri World Street Map · free, no API key'),
        findsOneWidget,
      );
    });

    testWidgets('chips show the current place and favourites with temps',
        (tester) async {
      await pumpMap(tester);
      // Current place first (loaded weather), then favourites.
      expect(find.text('Vehari'), findsOneWidget);
      expect(find.text('18° · Overcast'), findsOneWidget);
      expect(find.text('Lahore'), findsOneWidget);
      expect(find.text('21° · Hazy sunshine'), findsOneWidget);
      // The map search is still there, below the chips.
      // v1.2.52: hint is "Search city" now (was "Search city…") —
      // the box matches the Locations search box.
      expect(find.text('Search city'), findsOneWidget);
    });

    testWidgets('tapping a chip pops with that place', (tester) async {
      SearchResult? popped;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    popped = await Navigator.of(context).push<SearchResult>(
                      MaterialPageRoute(
                        builder: (_) => MapScreen(
                          db: db,
                          api: api,
                          weather: SampleData.vehari(),
                        ),
                      ),
                    );
                  },
                  child: const Text('open map'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open map'));
      // Pump once so the tap is processed and the pushed screen is
      // built (its favourites load starts), then drain the REAL async
      // load — the fake-time pumps below never complete it, so the
      // chips would not be there to tap yet.
      await tester.pump();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      await tester.tap(find.text('Lahore'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(popped, isNotNull);
      expect(popped!.name, 'Lahore');
      expect(popped!.lat, 31.5204);
      expect(popped!.lon, 74.3587);
    });
  });
}
