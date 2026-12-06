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
import 'package:weather_app/theme/app_theme.dart';

/// Map pin bubbles + attribution footer (v1.2.51): the current place and
/// each favourite get a pin BUBBLE (the sidebar's `.wx-pin .pin-bubble`
/// — dark navy pill, cyan 0.55 border, 9px dot, name 12.5 w800, temp
/// 12.5 w600 #bfefff, tail pointing down), not a bare icon: the dot is
/// amber for the current place and cyan for a favourite, and the tapped
/// point's bubble is cyan with dark text. The attribution footer line
/// sits BELOW the map card, always visible (the sidebar's `.map-credit`),
/// with the demo-data suffix in demo mode — the "i" button and its
/// popup stay as well.
///
/// Seeding follows the v1.2.43 rule: the db is seeded in setUp, never
/// in the test body.
void main() {
  late Directory tmp;
  late DatabaseHelper db;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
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
    await db.addFavorite(
      // Named Lahore (so the demo temp 21° applies — the bubble temp
      // comes from the NAME lookup) but placed ~7 km from Vehari:
      // flutter_map culls markers outside the viewport, and the real
      // Lahore is ~250 km away, so a favourite at its true
      // coordinates would never render its bubble in tests. The
      // marker position is what is under test here, not the geography.
      const SearchResult(
        name: 'Lahore',
        region: 'Punjab',
        country: 'Pakistan',
        lat: 30.10,
        lon: 72.40,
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
          api: WeatherApi(),
          currentLat: 30.045,
          currentLon: 72.35,
          weather: SampleData.vehari(),
        ),
      ),
    );
    // initState loads favourites from the db asynchronously; drain
    // real async (see the v1.2.43 seeding rule) then pump.
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(seconds: 2));
    });
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  /// A pin-bubble dot: a 9×9 circle Container. The chips' dots are
  /// 8×8, so the size separates bubbles from chips. (Container stores
  /// width/height as tight constraints — there are no width/height
  /// getters on the widget.)
  Finder bubbleDot(Color color) => find.byWidgetPredicate(
    (w) =>
        w is Container &&
        w.constraints?.maxWidth == 9 &&
        w.constraints?.maxHeight == 9 &&
        w.decoration is BoxDecoration &&
        (w.decoration as BoxDecoration).shape == BoxShape.circle &&
        (w.decoration as BoxDecoration).color == color,
  );

  group('Map pin bubbles (v1.2.51)', () {
    testWidgets('current place gets an amber-dot bubble with its temp', (
      tester,
    ) async {
      await pumpMap(tester);

      // One amber dot: the current place is not a favourite.
      expect(bubbleDot(AuroraColors.amber), findsOneWidget);
      // The name appears twice — the header chip and the bubble —
      // and the bubble's temp is its own Text (the chip shows
      // "18° · Overcast" as one string instead).
      expect(find.text('Vehari'), findsNWidgets(2));
      expect(find.text('18°'), findsOneWidget);
      expect(find.text('18° · Overcast'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('favourite gets a cyan-dot bubble with its name and temp', (
      tester,
    ) async {
      await pumpMap(tester);

      // One cyan 9px dot: the Lahore bubble (the chips' dots are 8px).
      expect(bubbleDot(AuroraColors.cyan), findsOneWidget);
      expect(find.text('Lahore'), findsNWidgets(2));
      expect(find.text('21°'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tapping the current bubble opens the weather sheet', (
      tester,
    ) async {
      await pumpMap(tester);
      expect(find.text('View details'), findsNothing);

      // The bubble's name is the LAST 'Vehari' in the tree (the
      // header chip comes first); tapping it opens the sheet.
      await tester.tap(find.text('Vehari').last);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.text('View details'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tapping a favourite bubble pops with that favourite', (
      tester,
    ) async {
      SearchResult? popped;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  popped = await Navigator.of(context).push<SearchResult>(
                    MaterialPageRoute<SearchResult>(
                      builder: (_) => MapScreen(
                        db: db,
                        api: WeatherApi(),
                        currentLat: 30.045,
                        currentLon: 72.35,
                        weather: SampleData.vehari(),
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
      // The MapScreen is created by this tap, so drain real async
      // AFTER the first pump (its initState starts the db load) —
      // draining before the pump would drain nothing.
      await tester.pump();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 2));
      });
      await tester.pump();
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.byType(MapScreen), findsOneWidget);

      // The favourite bubble's name is the LAST 'Lahore' in the tree
      // (the header chip comes first).
      await tester.tap(find.text('Lahore').last);
      for (
        var i = 0;
        i < 5 && find.byType(MapScreen).evaluate().isNotEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.byType(MapScreen), findsNothing);
      expect(popped, isNotNull);
      expect(popped!.name, 'Lahore');
      expect(tester.takeException(), isNull);
    });
  });

  group('Map attribution footer (v1.2.51)', () {
    testWidgets('footer line is visible below the map card', (tester) async {
      await pumpMap(tester);

      // The footer is always visible (the sidebar's `.map-credit`),
      // not hidden behind the "i" button — and in demo mode (no API
      // key in tests) it carries the demo-data suffix.
      expect(
        find.textContaining('Esri, HERE, Garmin, OpenStreetMap contributors'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Weather shown here is demo data'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('"i" button is a dark serif italic i and opens the popup', (
      tester,
    ) async {
      await pumpMap(tester);

      final i = find.text('i');
      expect(i, findsOneWidget);
      final style = tester.widget<Text>(i).style!;
      expect(style.color, const Color(0xFF14213D));
      expect(style.fontSize, 15);
      expect(style.fontWeight, FontWeight.w700);
      expect(style.fontStyle, FontStyle.italic);
      // 28×28 button (the sidebar's `.map-credit-btn`).
      final button = tester.widget<IconButton>(
        find.ancestor(of: i, matching: find.byType(IconButton)),
      );
      expect(button.constraints?.maxWidth, 28);
      expect(button.constraints?.maxHeight, 28);

      // The popup is closed at first: the close button (tooltip
      // 'Close attribution') is not in the tree yet. (The attribution
      // Text itself IS always in the tree — flutter_map builds it
      // eagerly inside the popup, which starts hidden — so the text
      // alone cannot tell open from closed.)
      expect(find.byTooltip('Close attribution'), findsNothing);
      await tester.tap(i);
      await tester.pump();
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.byTooltip('Close attribution'), findsOneWidget);
      expect(
        find.textContaining('Esri, HERE, Garmin, © OpenStreetMap contributors'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
