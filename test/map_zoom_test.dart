import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:weather_app/screens/map_screen.dart';
import 'package:weather_app/services/database_helper.dart';
import 'package:weather_app/services/weather_api.dart';
import 'package:weather_app/theme/app_theme.dart';
import 'package:weather_app/widgets/animated_icon.dart';

/// Map screen navigation icons (v1.2.42): the header back button is the
/// animated chevron-left Lottie (was the static arrow_back), and the map
/// gains functional animated + / − zoom buttons (plus-circle / minus)
/// in one rounded pill with a subtle divider between + and − and plain
/// white glyphs. v1.2.51: both pills are the sidebar's `.leaflet-bar`
/// glass — dark navy at 0.6 alpha with a 14px backdrop blur, NOT the
/// 0.92 alpha from v1.2.42 (pixel-measured: the pill looks light grey
/// only because the 0.6 alpha lets the cream Esri tiles show through;
/// there are no dark glyphs anywhere in it). The zoom pill is fully
/// round (radius 999) with a 30px white 0.28 divider; the back pill is
/// 44px with a 22px radius.
///
/// The catalog has NO plain "+" icon (only plus-circle / plus-square /
/// plus-to-x), so plus-circle (a "+" inside a circle ring) is the
/// closest match and is what the + button uses.
void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // flutter_map's TileLayer uses a built-in tile-caching provider
    // that asks path_provider for the cache directory — which has no
    // implementation in tests (MissingPluginException). Mock the
    // channel so the map can build; tile loads themselves fail
    // gracefully (the test HttpClient returns 400) and are swallowed
    // by the tile layer, as the passing zoom tests prove.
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

  group('clampedZoom (v1.2.42)', () {
    test('moves one level in and out', () {
      expect(clampedZoom(10, 1), 11);
      expect(clampedZoom(10, -1), 9);
    });

    test('clamps to the 3–18 range', () {
      expect(clampedZoom(18, 1), 18);
      expect(clampedZoom(3, -1), 3);
      expect(clampedZoom(17.5, 1), 18);
      expect(clampedZoom(3.5, -1), 3);
    });
  });

  group('Map screen navigation icons (v1.2.42)', () {
    Future<void> pumpMap(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MapScreen(db: DatabaseHelper(), api: WeatherApi()),
        ),
      );
      // Let the favourites load and the Lottie compositions arrive.
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    /// The keyed (foreground) AnimatedAppIcon for [asset] — each zoom
    /// button also renders an unkeyed black shadow copy of the same
    /// icon behind it, so the finder must select the keyed one.
    Finder keyedIcon(String asset) => find.byWidgetPredicate(
          (w) =>
              w is AnimatedAppIcon &&
              w.asset == asset &&
              w.key is GlobalKey<AnimatedAppIconState>,
        );

    testWidgets('back button is the animated white chevron-left on a pill',
        (tester) async {
      await pumpMap(tester);

      final chevron = keyedIcon('assets/animations/chevron-left.json');
      expect(chevron, findsOneWidget);
      final icon = tester.widget<AnimatedAppIcon>(chevron);
      expect(icon.color, Colors.white);
      // v1.2.47: 26px (was 24) — the sidebar's `.map-head
      // .back-btn .ua-icon`.
      expect(icon.size, 26);
      expect(icon.autoStart, isFalse);
      // The old static back arrow is gone.
      expect(find.byIcon(Icons.arrow_back), findsNothing);

      // The back button sits on its OWN dark pill — the sidebar's
      // `.leaflet-bar` glass (darkCard 0.6, white 0.25 border, 22px
      // radius on the 44px button), NOT transparent any more (the
      // follow-up to the zoom pill changed it). v1.2.51: the alpha is
      // 0.6, not 0.92 — see the header comment.
      final chevronElement = tester.element(chevron);
      final pill =
          chevronElement.findAncestorWidgetOfExactType<Container>();
      expect(pill, isNotNull, reason: 'back button needs its pill');
      final decoration = pill!.decoration;
      expect(decoration, isA<BoxDecoration>());
      final box = decoration as BoxDecoration;
      expect(
        box.color,
        AuroraColors.darkBg.withValues(alpha: 0.6),
      );
      expect(box.borderRadius, BorderRadius.circular(22));
      expect(
        box.border,
        Border.all(color: Colors.white.withValues(alpha: 0.25)),
      );
    });

    testWidgets('zoom buttons exist and zoom the map one level',
        (tester) async {
      await pumpMap(tester);

      final plus = keyedIcon('assets/animations/plus-circle.json');
      final minus = keyedIcon('assets/animations/minus.json');
      expect(plus, findsOneWidget);
      expect(minus, findsOneWidget);
      expect(
        tester.widget<AnimatedAppIcon>(plus).color,
        Colors.white,
      );
      expect(
        tester.widget<AnimatedAppIcon>(minus).color,
        Colors.white,
      );

      double zoom() {
        final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
        return map.mapController!.camera.zoom;
      }

      expect(zoom(), 10);
      await tester.tap(plus);
      await tester.pump();
      expect(zoom(), 11);
      await tester.tap(minus);
      await tester.pump();
      expect(zoom(), 10);
      expect(tester.takeException(), isNull);
    });

    testWidgets('zoom buttons sit in the dark chip-style pill',
        (tester) async {
      await pumpMap(tester);

      // The pill is the Container wrapping the Column that holds both
      // buttons: the sidebar's `.leaflet-bar` glass (darkCard at 0.6
      // alpha, v1.2.51 — was 0.92), fully round (radius 999, was 22),
      // white 0.25 border.
      final plusElement = tester.element(
        keyedIcon('assets/animations/plus-circle.json'),
      );
      final column =
          plusElement.findAncestorWidgetOfExactType<Column>()!;
      final columnElement = tester.element(find.byWidget(column));
      var pill = columnElement.findAncestorWidgetOfExactType<Container>();
      expect(pill, isNotNull, reason: 'zoom buttons need the pill');
      final decoration = pill!.decoration;
      expect(decoration, isA<BoxDecoration>());
      final box = decoration as BoxDecoration;
      expect(
        box.color,
        AuroraColors.darkBg.withValues(alpha: 0.6),
      );
      expect(box.borderRadius, BorderRadius.circular(999));
      expect(
        box.border,
        Border.all(color: Colors.white.withValues(alpha: 0.25)),
      );

      // A subtle divider sits between + and −: a 1px-high, 30px-wide
      // white 0.28 line (v1.2.51: was 28px white 0.25).
      final divider = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.constraints?.maxHeight == 1 &&
            w.constraints?.maxWidth == 30 &&
            w.color == Colors.white.withValues(alpha: 0.28),
      );
      expect(divider, findsOneWidget);

      // No shadow copies any more: exactly one icon per zoom asset,
      // and both glyphs are plain white (no dark shadow).
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is AnimatedAppIcon &&
              w.asset == 'assets/animations/plus-circle.json',
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is AnimatedAppIcon &&
              w.asset == 'assets/animations/minus.json',
        ),
        findsOneWidget,
      );
    });

    testWidgets('tapping back pops the Map screen', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => MapScreen(
                        db: DatabaseHelper(),
                        api: WeatherApi(),
                      ),
                    ),
                  );
                },
                child: const Text('Open map'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open map'));
      // No pumpAndSettle: the map's tile loading never settles
      // deterministically in tests. (The old crosshair marker that
      // looped forever is gone in v1.2.51 — the current-location
      // marker is a static pin bubble now.) Pump past the 300 ms
      // route transition instead.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.byType(MapScreen), findsOneWidget);

      // The chevron plays once and the screen pops ~350 ms later
      // (or immediately if the icon has not loaded yet) — and the
      // pop transition itself takes 300 ms, so pump past both.
      await tester.tap(keyedIcon('assets/animations/chevron-left.json'));
      for (var i = 0;
          i < 5 && find.byType(MapScreen).evaluate().isNotEmpty;
          i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.byType(MapScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });

  group('Map search box (v1.2.52)', () {
    testWidgets('matches the Locations glass pill + morph icon on the left',
        (tester) async {
      await pumpMap(tester);
      final fieldFinder = find.byType(TextField);
      expect(fieldFinder, findsOneWidget);
      final field = tester.widget<TextField>(fieldFinder);
      expect(field.decoration?.hintText, 'Search city');
      expect(
        field.decoration?.hintStyle?.color,
        Colors.white.withValues(alpha: 0.65),
      );
      expect(field.style?.fontSize, 16);
      expect(field.decoration?.filled, isTrue);
      expect(
        field.decoration?.fillColor,
        Colors.white.withValues(alpha: 0.12),
      );
      // 50px tall, glass pill (blurred, radius 999).
      expect(
        find.ancestor(
          of: fieldFinder,
          matching: find.byWidgetPredicate(
            (w) => w is SizedBox && w.height == 50,
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: fieldFinder,
          matching: find.byType(BackdropFilter),
        ),
        findsOneWidget,
      );
      // The search-to-x morph icon is on the LEFT (prefix), 28px cyan,
      // sitting on the magnifier at rest — no static search icon
      // anywhere, and nothing on the right.
      expect(find.byIcon(Icons.search), findsNothing);
      final searchIcon = keyedIcon('assets/animations/search-to-x.json');
      expect(searchIcon, findsOneWidget);
      final icon = tester.widget<AnimatedAppIcon>(searchIcon);
      expect(icon.size, 28);
      expect(icon.color, AuroraColors.cyan);
      expect(icon.repeat, isFalse);
      expect(icon.autoStart, isFalse);
      final state = tester.state<AnimatedAppIconState>(searchIcon);
      expect(state.progress, closeTo(0.0, 0.01));
    });

    testWidgets('focusing morphs to X, unfocusing morphs back',
        (tester) async {
      await pumpMap(tester);
      final searchIcon = keyedIcon('assets/animations/search-to-x.json');
      final state = tester.state<AnimatedAppIconState>(searchIcon);
      await tester.tap(find.byType(TextField));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(state.progress, closeTo(1.0, 0.01));
      tester.binding.focusManager.primaryFocus?.unfocus();
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(state.progress, closeTo(0.0, 0.01));
    });

    testWidgets('tapping the X clears the text and unfocuses',
        (tester) async {
      await pumpMap(tester);
      final fieldFinder = find.byType(TextField);
      final searchIcon = keyedIcon('assets/animations/search-to-x.json');
      await tester.enterText(fieldFinder, 'Lahore');
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        tester.widget<TextField>(fieldFinder).controller?.text,
        'Lahore',
      );
      expect(tester.binding.focusManager.primaryFocus, isNotNull);
      await tester.tap(searchIcon);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.widget<TextField>(fieldFinder).controller?.text, '');
      // Unfocused means the field's own FocusNode lost focus — the
      // FocusManager's primary focus itself is the root scope after an
      // unfocus, not null, so assert on the field's node (same as the
      // Locations test, v1.2.44).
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
  });
  });
}
