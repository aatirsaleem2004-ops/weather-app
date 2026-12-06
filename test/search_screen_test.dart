import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:weather_app/models/weather.dart';
import 'package:weather_app/screens/search_screen.dart';
import 'package:weather_app/services/database_helper.dart';
import 'package:weather_app/services/location_service.dart';
import 'package:weather_app/services/sample_data.dart';
import 'package:weather_app/services/weather_api.dart';
import 'package:weather_app/theme/app_theme.dart';
import 'package:weather_app/widgets/animated_icon.dart';

/// Search (Location) page icons (v1.2.43): the AppBar back button is the
/// animated chevron-left (plays once on tap, then pops), and the
/// favourite heart is cyan when favourited / white when not, replaying
/// on toggle. v1.2.51: recent searches show a heart too (the clock is
/// gone — the sidebar's recents have hearts, and the catalog has no
/// "history" icon anyway), and the inline pin marks the current city on
/// EVERY row where it appears, not just the current-location row.
/// (v1.2.44: the search-field icon is the search-to-x morph —
/// focused it morphs into an X, unfocused it morphs back, and tapping
/// the X clears the text and unfocuses the field; the morph never loops.
/// The back chevron is 28 px white, the search icon 28 px, and the
/// focused border is the cyan accent border.)
///
/// SEEDING RULE (v1.2.43 hang diagnosis): the db MUST be seeded in a
/// setUp (real async), never in the test body — a sqflite write inside
/// the test's fake-async zone poisons the next pumpWidget, which then
/// hangs forever (bisect 8 reproduced it, bisect 9 confirmed setUp
/// seeding works). So each group seeds what it needs in its own setUp.
void main() {
  late Directory tmp;
  late DatabaseHelper db;
  late WeatherApi api;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('weather_app_test_');
    db = DatabaseHelper(dbPath: p.join(tmp.path, 'test.db'));
    await db.init();
    api = WeatherApi();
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

  Future<void> pumpSearch(
    WidgetTester tester, {
    LocationService? location,
    WeatherData? currentWeather,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SearchScreen(
          db: db,
          api: api,
          location: location,
          currentWeather: currentWeather,
        ),
      ),
    );
    // initState loads favourites/recents from the db asynchronously.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // The screen's db load is real I/O, not fake time: drain real
    // async before the test ends, so tearDown's db.close() never
    // races the in-flight load — a query on the closed db thrown
    // after the test ends fails the test ("database_closed"). The
    // drain is a generous 2 s: under the full suite's parallel load
    // a 500 ms drain once proved too short (v1.2.44 verification).
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(seconds: 2));
    });
    await tester.pump();
  }

  Finder animatedIconWithAsset(String asset) =>
      find.byWidgetPredicate((w) => w is AnimatedAppIcon && w.asset == asset);

  group('Search screen icons (v1.2.43, empty screen)', () {
    testWidgets('back button is the animated white chevron-left, 28 px', (
      tester,
    ) async {
      await pumpSearch(tester);
      expect(find.byIcon(Icons.arrow_back), findsNothing);
      final chevron = animatedIconWithAsset(
        'assets/animations/chevron-left.json',
      );
      expect(chevron, findsOneWidget);
      final icon = tester.widget<AnimatedAppIcon>(chevron);
      expect(icon.size, 28);
      expect(icon.color, Colors.white);
      expect(icon.repeat, isFalse);
      expect(icon.autoStart, isFalse);
    });

    testWidgets('tapping back pops the screen', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SearchScreen(db: db, api: api),
                    ),
                  ),
                  child: const Text('open search'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open search'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(SearchScreen), findsOneWidget);
      // The AppBar leading is the only IconButton on the empty
      // search screen (no tiles seeded).
      await tester.tap(find.byType(IconButton).first);
      // The tap is processed on the next pump; the pop is scheduled
      // on a 350 ms timer and the route transition takes 300 ms —
      // pump until the screen is gone (bounded at 2 s of fake time).
      // A fixed pump count proved load-dependent (the tap + timer +
      // transition frame ordering eats more fake time than the bare
      // 350 + 300 ms suggests), so loop on the actual condition.
      for (
        var i = 0;
        i < 20 && find.byType(SearchScreen).evaluate().isNotEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(SearchScreen), findsNothing);
      // Drain real async so the pushed screen's in-flight db load
      // (see pumpSearch) cannot race tearDown's db.close() — 2 s,
      // matching pumpSearch (a 500 ms drain once proved too short
      // under the full suite's parallel load).
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 2));
      });
    });
  });

  group('Search screen icons with saved data (v1.2.43)', () {
    // Seeded here, in setUp — never in the test body (see the
    // SEEDING RULE at the top of this file).
    setUp(() async {
      await db.addFavorite(vehari);
      await db.addRecent(lahore);
    });

    testWidgets('recent searches show a heart, not the clock', (tester) async {
      await pumpSearch(tester);
      // v1.2.51: the sidebar's recents have hearts (the clock is gone),
      // so there is no clock anywhere on the page — and the recent
      // tile's heart is white because Lahore is not a favourite.
      expect(find.byIcon(Icons.history), findsNothing);
      expect(
        animatedIconWithAsset('assets/animations/clock.json'),
        findsNothing,
      );
      final hearts = tester.widgetList<AnimatedAppIcon>(
        animatedIconWithAsset('assets/animations/heart.json'),
      );
      // Two hearts: Vehari (favourite, cyan) and Lahore (recent, white).
      expect(hearts.length, 2);
      expect(hearts.map((h) => h.color), contains(AuroraColors.cyan));
      expect(hearts.map((h) => h.color), contains(Colors.white));
    });

    testWidgets('favourite tile heart is cyan, recent tile heart is white', (
      tester,
    ) async {
      await pumpSearch(tester);
      // Both tiles have hearts now (v1.2.51): Vehari's is cyan because
      // it is favourited, Lahore's is white because it is not.
      final hearts = tester.widgetList<AnimatedAppIcon>(
        animatedIconWithAsset('assets/animations/heart.json'),
      );
      expect(hearts.length, 2);
      final colors = hearts.map((h) => h.color).toList();
      expect(colors, contains(AuroraColors.cyan));
      expect(colors, contains(Colors.white));
      expect(
        animatedIconWithAsset('assets/animations/clock.json'),
        findsNothing,
      );
    });

    testWidgets('result tile heart is white when not favourited', (
      tester,
    ) async {
      await pumpSearch(tester);
      // Searching replaces the favourites/recents lists with the
      // result tiles, so the only heart is Lahore's — white, because
      // Lahore is not a favourite. (No API key in tests, so the search
      // runs on the local demo cities — no network.)
      await tester.enterText(find.byType(TextField), 'Lahore');
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final hearts = tester.widgetList<AnimatedAppIcon>(
        animatedIconWithAsset('assets/animations/heart.json'),
      );
      expect(hearts.length, 1);
      expect(hearts.first.color, Colors.white);
    });

    testWidgets('result tile heart is cyan when favourited', (tester) async {
      await pumpSearch(tester);
      await tester.enterText(find.byType(TextField), 'Vehari');
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final hearts = tester.widgetList<AnimatedAppIcon>(
        animatedIconWithAsset('assets/animations/heart.json'),
      );
      expect(hearts.length, 1);
      expect(hearts.first.color, AuroraColors.cyan);
    });
  });

  group('Search-to-x morph (v1.2.44)', () {
    testWidgets('search icon is the 28 px morph icon, magnifier at rest', (
      tester,
    ) async {
      await pumpSearch(tester);
      expect(find.byIcon(Icons.search), findsNothing);
      final searchIcon = animatedIconWithAsset(
        'assets/animations/search-to-x.json',
      );
      expect(searchIcon, findsOneWidget);
      final icon = tester.widget<AnimatedAppIcon>(searchIcon);
      expect(icon.size, 28);
      expect(icon.color, AuroraColors.cyan);
      expect(icon.repeat, isFalse);
      expect(icon.autoStart, isFalse);
      // At rest (unfocused) the icon sits on its first frame — the
      // magnifier, not the X.
      final state = tester.state<AnimatedAppIconState>(searchIcon);
      expect(state.progress, closeTo(0.0, 0.01));
    });

    testWidgets('focusing morphs to X, unfocusing morphs back', (tester) async {
      await pumpSearch(tester);
      final searchIcon = animatedIconWithAsset(
        'assets/animations/search-to-x.json',
      );
      final state = tester.state<AnimatedAppIconState>(searchIcon);
      // Focus the field: the magnifier morphs into an X (the 1 s
      // morph plays at normal speed — pump past it in steps).
      await tester.tap(find.byType(TextField));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(state.progress, closeTo(1.0, 0.01));
      // Unfocus: the X morphs back into the magnifier.
      tester.binding.focusManager.primaryFocus?.unfocus();
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(state.progress, closeTo(0.0, 0.01));
    });

    testWidgets('tapping the X clears the text and unfocuses', (tester) async {
      await pumpSearch(tester);
      final fieldFinder = find.byType(TextField);
      final searchIcon = animatedIconWithAsset(
        'assets/animations/search-to-x.json',
      );
      // Type a query (no API key in tests, so the search runs on the
      // local demo cities — no network). The field is focused and
      // the icon has morphed to X.
      await tester.enterText(fieldFinder, 'Lahore');
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.widget<TextField>(fieldFinder).controller?.text, 'Lahore');
      expect(tester.binding.focusManager.primaryFocus, isNotNull);
      // Tap the X.
      await tester.tap(searchIcon);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      // Text cleared AND the field unfocused (keyboard closed).
      expect(tester.widget<TextField>(fieldFinder).controller?.text, isEmpty);
      // Unfocused means the field's own FocusNode lost focus — the
      // FocusManager's primary focus itself is the root scope after an
      // unfocus, not null, so assert on the field's node.
      expect(
        tester.widget<TextField>(fieldFinder).focusNode?.hasFocus,
        isFalse,
      );
      // The reverse morph has played back to the magnifier.
      final state = tester.state<AnimatedAppIconState>(searchIcon);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(state.progress, closeTo(0.0, 0.01));
    });

    testWidgets('focused border is the cyan accent border', (tester) async {
      await pumpSearch(tester);
      final decoration = tester
          .widget<TextField>(find.byType(TextField))
          .decoration!;
      final focused = decoration.focusedBorder as OutlineInputBorder;
      expect(focused.borderSide.color, AuroraColors.cyan);
      expect(focused.borderSide.width, 2);
      // Inactive, the border is the normal white one.
      final enabled = decoration.enabledBorder as OutlineInputBorder;
      expect(enabled.borderSide.color, Colors.white.withValues(alpha: 0.25));
    });
  });

  /// "Use my current location" (v1.2.49): the sidebar's `.loc-btn`.
  /// A fake LocationService stands in for the real permission +
  /// position flow (Geolocator has no implementation under test).
  group('Locate button (v1.2.49)', () {
    Position vehariPosition() => Position(
      latitude: 30.045,
      longitude: 72.35,
      timestamp: DateTime.now(),
      accuracy: 10,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

    testWidgets('the locate button exists, crosshair + label', (tester) async {
      await pumpSearch(tester);
      expect(find.text('Use my current location'), findsOneWidget);
      final crosshair = animatedIconWithAsset(
        'assets/animations/crosshair.json',
      );
      expect(crosshair, findsOneWidget);
      final icon = tester.widget<AnimatedAppIcon>(crosshair);
      expect(icon.size, 19);
      expect(icon.color, AuroraColors.cyan);
    });

    testWidgets('tapping it pops with the position', (tester) async {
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
                        builder: (_) => SearchScreen(
                          db: db,
                          api: api,
                          location: _FixedLocation(vehariPosition()),
                        ),
                      ),
                    );
                  },
                  child: const Text('open search'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open search'));
      // Pump once so the tap is processed and the pushed screen is
      // built (its db load starts), then drain the REAL async load —
      // the fake-time pumps below never complete it, and tearDown's
      // db.close() would otherwise race it (database_closed).
      await tester.pump();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump();
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(find.text('Use my current location'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(popped, isNotNull);
      expect(popped!.name, 'Current location');
      expect(popped!.lat, 30.045);
      expect(popped!.lon, 72.35);
    });

    testWidgets('denied location shows a message and stays', (tester) async {
      await pumpSearch(tester, location: _FixedLocation(null));
      await tester.tap(find.text('Use my current location'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        find.text('Location unavailable — search for a city instead.'),
        findsOneWidget,
      );
      // Still on the Locations screen.
      expect(find.text('Locations'), findsOneWidget);
    });
  });

  /// Temps in city rows (v1.2.49): the sidebar's `.ctemp` — the
  /// current row shows the loaded temp, favourites/recents show the
  /// demo dataset's temp, unlisted cities show none.
  group('City row temps (v1.2.49)', () {
    const multan = SearchResult(
      name: 'Multan',
      region: 'Punjab',
      country: 'Pakistan',
      lat: 30.1575,
      lon: 71.5249,
    );

    setUp(() async {
      await db.addFavorite(vehari);
      await db.addFavorite(lahore);
      await db.addRecent(
        const SearchResult(
          name: 'Karachi',
          region: 'Sindh',
          country: 'Pakistan',
          lat: 24.8607,
          lon: 67.0011,
        ),
      );
      await db.addRecent(multan);
    });

    testWidgets('current row + favourites + recents show known temps', (
      tester,
    ) async {
      await pumpSearch(tester, currentWeather: SampleData.vehari());
      expect(find.text('CURRENT LOCATION'), findsOneWidget);
      // Vehari is both the current row and a favourite: 18° twice.
      expect(find.text('18°'), findsNWidgets(2));
      expect(find.text('21°'), findsOneWidget);
      expect(find.text('26°'), findsOneWidget);
      // ...and the condition/region subtitles match the sidebar.
      expect(find.text('Overcast · Punjab, Pakistan'), findsNWidgets(2));
      expect(find.text('Hazy sunshine · Punjab, Pakistan'), findsOneWidget);
      expect(find.text('Clear & warm · Sindh, Pakistan'), findsOneWidget);
      // The current row AND the favourite row both carry the inline
      // pin (v1.2.51: the pin marks the current city on every row
      // where it appears), and neither has a heart button on the
      // current row — the favourite row's heart is the cyan one.
      // v1.2.52: the pin is the animated map-pin, not Icons.place.
      expect(
        animatedIconWithAsset('assets/animations/map-pin.json'),
        findsNWidgets(2),
      );
    });

    testWidgets('unlisted cities show no temp', (tester) async {
      await pumpSearch(tester, currentWeather: SampleData.vehari());
      // Multan is in the demo search list but has no demo temp.
      expect(find.byKey(const ValueKey('temp:Multan')), findsNothing);
      expect(find.text('Punjab, Pakistan'), findsOneWidget);
      // Known temps are still there.
      expect(find.byKey(const ValueKey('temp:Vehari')), findsWidgets);
      expect(find.byKey(const ValueKey('temp:Lahore')), findsOneWidget);
      expect(find.byKey(const ValueKey('temp:Karachi')), findsOneWidget);
    });
  });

  /// Locations exact-match (v1.2.51): the custom header, the pin on
  /// every current-city row, hearts on recents, no Clear button.
  group('Locations exact-match (v1.2.51)', () {
    setUp(() async {
      await db.addFavorite(vehari);
      await db.addRecent(vehari);
      await db.addRecent(lahore);
    });

    testWidgets('back circle is 44px glass, search box 50px, hint set', (
      tester,
    ) async {
      await pumpSearch(tester, currentWeather: SampleData.vehari());

      // The back chevron sits in a 44px glass circle (white 0.12,
      // 22px radius) — the sidebar's `.back-btn`.
      final chevron = animatedIconWithAsset(
        'assets/animations/chevron-left.json',
      );
      expect(chevron, findsOneWidget);
      final circle = tester
          .element(chevron)
          .findAncestorWidgetOfExactType<Container>()!;
      // Container stores width/height as tight constraints.
      expect(circle.constraints?.maxWidth, 44);
      expect(circle.constraints?.maxHeight, 44);
      final box = circle.decoration as BoxDecoration;
      expect(box.color, Colors.white.withValues(alpha: 0.12));
      expect(box.borderRadius, BorderRadius.circular(22));

      // The search box is 50px tall with the sidebar's hint.
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.decoration?.hintText, 'Search city');
      expect(
        find.ancestor(
          of: find.byType(TextField),
          matching: find.byWidgetPredicate(
            (w) => w is SizedBox && w.height == 50,
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('pin marks the current city on every row it appears on', (
      tester,
    ) async {
      await pumpSearch(tester, currentWeather: SampleData.vehari());

      // Vehari is the current row, a favourite AND a recent — the
      // inline pin marks it on all three rows (the sidebar's
      // `cityRow` adds the pin whenever `d.current`). v1.2.52: the
      // pin is the animated map-pin, not Icons.place.
      expect(
        animatedIconWithAsset('assets/animations/map-pin.json'),
        findsNWidgets(3),
      );
      // And the name itself appears three times.
      expect(find.text('Vehari'), findsNWidgets(3));
    });

    testWidgets('recents have hearts and there is no Clear button', (
      tester,
    ) async {
      await pumpSearch(tester, currentWeather: SampleData.vehari());

      // Three hearts: favourite Vehari (cyan), recent Vehari (cyan —
      // it is favourited) and recent Lahore (white). No clock anywhere.
      final hearts = tester.widgetList<AnimatedAppIcon>(
        animatedIconWithAsset('assets/animations/heart.json'),
      );
      expect(hearts.length, 3);
      expect(hearts.where((h) => h.color == AuroraColors.cyan).length, 2);
      expect(hearts.where((h) => h.color == Colors.white).length, 1);
      expect(
        animatedIconWithAsset('assets/animations/clock.json'),
        findsNothing,
      );
      // The sidebar's RECENT SEARCHES header has no clear control.
      expect(find.text('Clear'), findsNothing);
    });
  });

  /// Empty saved sections (v1.2.51): the sidebar never hides an empty
  /// section — it shows the section's own empty message instead.
  group('Locations empty sections (v1.2.51)', () {
    testWidgets('empty favourites and recents show their messages', (
      tester,
    ) async {
      await pumpSearch(tester);
      expect(find.text('FAVOURITES'), findsOneWidget);
      expect(find.text('RECENT SEARCHES'), findsOneWidget);
      expect(
        find.text(
          'No favourites yet — tap the heart on a city to save it here.',
        ),
        findsOneWidget,
      );
      expect(find.text('No recent searches.'), findsOneWidget);
    });

    testWidgets('section labels sit 22px from the edge', (tester) async {
      await pumpSearch(tester);
      // The nearest Padding ancestor of the label is the label's own
      // padding (find.ancestor would also match Padding widgets
      // further up the tree).
      final label = tester
          .element(find.text('FAVOURITES'))
          .findAncestorWidgetOfExactType<Padding>()!;
      expect(label.padding, const EdgeInsets.fromLTRB(22, 24, 22, 4));
    });
  });

  group('Locations icons (v1.2.52)', () {
    testWidgets('locate crosshair loops at half speed', (tester) async {
      await pumpSearch(tester);
      final crosshair = animatedIconWithAsset(
        'assets/animations/crosshair.json',
      );
      expect(crosshair, findsOneWidget);
      final icon = tester.widget<AnimatedAppIcon>(crosshair);
      expect(icon.size, 19);
      expect(icon.color, AuroraColors.cyan);
      // Was a static first frame (repeat: false, autoStart: false);
      // now it loops like the Map marker.
      expect(icon.repeat, isTrue);
      expect(icon.autoStart, isTrue);
    });

    testWidgets('city-row pin is the animated map-pin', (tester) async {
      await pumpSearch(
        tester,
        currentWeather: SampleData.vehari(now: DateTime(2026, 12, 4, 8, 0)),
      );
      // The current-location row shows the inline pin after "Vehari".
      expect(find.text('Vehari'), findsWidgets);
      final pin = animatedIconWithAsset('assets/animations/map-pin.json');
      expect(pin, findsOneWidget);
      final icon = tester.widget<AnimatedAppIcon>(pin);
      expect(icon.size, 14);
      expect(icon.color, AuroraColors.cyan);
      expect(icon.repeat, isTrue);
      // The old static place glyph is gone.
      expect(find.byIcon(Icons.place), findsNothing);
    });
  });
}

/// LocationService that returns a fixed position (or null, for the
/// denied/unavailable path) — the real Geolocator has no
/// implementation under flutter test (v1.2.49).
class _FixedLocation extends LocationService {
  final Position? _position;

  _FixedLocation(this._position);

  @override
  Future<Position?> getCurrentPosition() async => _position;
}
