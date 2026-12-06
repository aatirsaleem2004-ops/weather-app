import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:weather_app/main.dart';
import 'package:weather_app/screens/map_screen.dart';
import 'package:weather_app/screens/search_screen.dart';
import 'package:weather_app/screens/settings_screen.dart';

/// Header navigation (v1.2.48): the globe / search / gear buttons in
/// the Home header must actually open the Map / Search / Settings
/// screens. Regression test for the bug the user hit on 2026-12-03
/// (Flutter web build on localhost:7357): tapping any of the three
/// did NOTHING — `_openSearch` / `_openMap` / `_openSettings` in
/// main.dart called `Navigator.of(context)` where `context` is the
/// `_WeatherAppState` context, and the WeatherApp widget is the ROOT
/// that builds MaterialApp, so there is no Navigator above it. The
/// call threw "Navigator operation requested with a context that does
/// not include a Navigator" and the route never opened. The fix
/// pushes through a navigator key held on the MaterialApp.
///
/// These tests were written FIRST and verified FAILING against the
/// unfixed wiring (all three failed with exactly that Navigator
/// error) before the fix landed.
void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // flutter_map's tile cache asks path_provider for the cache dir —
    // no implementation in tests (MissingPluginException). Mock it so
    // the Map route can build.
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

  Future<void> pumpHome(WidgetTester tester) async {
    await tester.pumpWidget(const WeatherApp());
    await tester.tap(find.text("Don't allow"));
    // Poll in real time until the home screen appears (first SQLite
    // open is slow in the test VM — up to ~6s). Same pattern as
    // test/widget_test.dart.
    for (var i = 0;
        i < 10 && find.text('Vehari').evaluate().isEmpty;
        i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump();
    }
    expect(find.text('Vehari'), findsOneWidget);
  }

  /// The pushed screen loads favourites from SQLite on open (real
  /// I/O). Drain real async before the test ends, or an in-flight
  /// query's 10 s sqflite lock timer is still pending when the tree
  /// is disposed and the test fails ("A Timer is still pending") —
  /// the same drain search_screen_test's pumpSearch uses, but in
  /// several rounds: the Search screen loads favourites AND recents
  /// sequentially, and one round only ever lets the first query
  /// finish (the second was still pending after a single 2 s drain).
  Future<void> drainDb(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pump();
  }

  testWidgets('tapping the header globe opens the Map screen',
      (tester) async {
    await pumpHome(tester);

    await tester.tap(find.byTooltip('Map'));
    // Route transition is 300 ms; the map's animations loop forever,
    // so pump past it in steps instead of pumpAndSettle.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(MapScreen), findsOneWidget);
    expect(
      find.text('Tap anywhere on the map to see its weather'),
      findsOneWidget,
    );
    await drainDb(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping the header search opens the Search screen',
      (tester) async {
    await pumpHome(tester);

    await tester.tap(find.byTooltip('Search & favourites'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(SearchScreen), findsOneWidget);
    expect(find.text('Locations'), findsOneWidget);
    await drainDb(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping the header gear opens the Settings screen',
      (tester) async {
    await pumpHome(tester);

    await tester.tap(find.byTooltip('Settings'));
    // v1.2.21: the gear plays a little and Settings opens after a
    // 350 ms delay (or immediately if the icon has not loaded yet).
    // Pump past the delay AND the 300 ms route transition.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'v1.2.53: a pointer-down on Home (first-tap audio unlock) does '
      'not break navigation', (tester) async {
    await pumpHome(tester);

    // The v1.2.53 top-level Listener observes every pointer-down to
    // unlock audio on the first tap. It must never consume or block
    // the event: tapping an inert spot on Home (the city name has no
    // tap handler) fires the unlock, and the very next tap on the
    // header search must still open the Search screen. In tests the
    // unlock's preview call is a no-op (no real player is ever
    // created under flutter test).
    await tester.tap(find.text('Vehari'));
    await tester.pump();

    await tester.tap(find.byTooltip('Search & favourites'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(SearchScreen), findsOneWidget);
    expect(find.text('Locations'), findsOneWidget);
    await drainDb(tester);
    expect(tester.takeException(), isNull);
  });
}
