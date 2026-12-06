import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:weather_app/screens/home_screen.dart';
import 'package:weather_app/screens/map_screen.dart';
import 'package:weather_app/screens/settings_screen.dart';
import 'package:weather_app/services/database_helper.dart';
import 'package:weather_app/services/sample_data.dart';
import 'package:weather_app/services/weather_api.dart';
import 'package:weather_app/services/weather_background.dart';
import 'package:weather_app/widgets/ken_burns.dart';

/// Background photo fills the screen + Ken Burns pauses on scroll
/// (v1.2.60).
///
/// The band bug: AnimatedSwitcher builds a Stack with alignment
/// center and NO fit (StackFit.loose), so the background
/// Image.network — with no width/height — sized to its intrinsic
/// 1080x720 clamped to the screen width: a 720x720 box CENTERED on
/// the tall phone, leaving ~420px of no-photo at the top. The fix
/// gives every background Image width/height double.infinity so it
/// truly fills. These tests pump a tall 390x844 phone viewport and
/// assert the photo's render box IS the screen.
void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // flutter_map's TileLayer asks path_provider for its cache
    // directory — no implementation in tests (see map_zoom_test).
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

  // A tall phone viewport (480x844 logical, DPR 1.0 so physical ==
  // logical) — the bug only shows on a screen taller than the
  // photo's 720px intrinsic height. 480 wide (not 390): at 390 the
  // humidity/sun row overflows in debug mode, a pre-existing
  // narrow-screen layout issue unrelated to this fix.
  void setTallPhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(480, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Finder pexelsImage() => find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is NetworkImage &&
            (w.image as NetworkImage).url.contains('pexels.com'),
      );

  Future<void> pumpHome(WidgetTester tester) async {
    final demo = SampleData.vehari(now: DateTime(2026, 12, 4, 18, 16));
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          weather: demo,
          isDemo: true,
          fromCache: false,
          isLoading: false,
          error: null,
          unit: 'celsius',
          isFavorite: false,
          onRefresh: () {},
          onOpenSearch: () {},
          onOpenSettings: () {},
          onToggleFavorite: () {},
          onOpenMap: () {},
        ),
      ),
    );
  }

  group('background photo fills the screen (v1.2.60)', () {
    testWidgets('Home background Image is the full screen size',
        (tester) async {
      setTallPhone(tester);
      await pumpHome(tester);
      // Read the size right after the first frame: the network
      // image fails to load in tests (the test HttpClient returns
      // 400) and the errorBuilder would swap it out on a later
      // pump, so no extra pump before measuring.
      expect(pexelsImage(), findsOneWidget);
      expect(tester.getSize(pexelsImage()), const Size(480, 844));
    });

    testWidgets('Map background Image is the full screen size',
        (tester) async {
      setTallPhone(tester);
      final demo = SampleData.vehari(now: DateTime(2026, 12, 4, 18, 16));
      await tester.pumpWidget(
        MaterialApp(
          home: MapScreen(
            db: DatabaseHelper(),
            api: WeatherApi(),
            weather: demo,
            currentLat: 30.045,
            currentLon: 72.353,
          ),
        ),
      );
      expect(pexelsImage(), findsOneWidget);
      expect(tester.getSize(pexelsImage()), const Size(480, 844));
    });

    testWidgets('Settings background Image is the full screen size',
        (tester) async {
      setTallPhone(tester);
      const testBackground = WeatherBackground(
        imageUrl:
            'https://images.pexels.com/photos/11987205/pexels-photo-11987205.jpeg?auto=compress&w=1080',
        label: 'Hot & Sunny',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: SettingsScreen(
            temperatureUnit: 'celsius',
            updateWithMobileData: true,
            soundEffects: true,
            onTemperatureUnitChanged: (_) {},
            onMobileDataChanged: (_) {},
            onSoundEffectsChanged: (_) {},
            background: testBackground,
          ),
        ),
      );
      expect(pexelsImage(), findsOneWidget);
      expect(tester.getSize(pexelsImage()), const Size(480, 844));
    });
  });

  group('Ken Burns pauses while scrolling Home (v1.2.60)', () {
    double kenBurnsScale(WidgetTester tester) {
      final transform = tester.widget<Transform>(
        find.descendant(
          of: find.byType(KenBurns),
          matching: find.byType(Transform),
        ),
      );
      return transform.transform.getMaxScaleOnAxis();
    }

    bool kenBurnsPaused(WidgetTester tester) =>
        tester.widget<KenBurns>(find.byType(KenBurns)).paused;

    testWidgets('scroll start freezes the zoom, scroll end resumes it',
        (tester) async {
      setTallPhone(tester);
      await pumpHome(tester);

      // 5 s in: zooming out, scale 1.06, animating.
      await tester.pump(const Duration(seconds: 5));
      expect(kenBurnsScale(tester), closeTo(1.06, 0.01));
      expect(kenBurnsPaused(tester), isFalse);

      // Hold a scroll drag: ScrollStart pauses the zoom.
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(SingleChildScrollView)),
      );
      await gesture.moveBy(const Offset(0, -60));
      await tester.pump();
      expect(kenBurnsPaused(tester), isTrue);

      // Two more seconds of held scroll: the zoom stays frozen.
      await tester.pump(const Duration(seconds: 2));
      expect(kenBurnsScale(tester), closeTo(1.06, 0.01));

      // Release: let the fling settle (ScrollEnd resumes the zoom).
      await gesture.up();
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (!kenBurnsPaused(tester)) break;
      }
      expect(kenBurnsPaused(tester), isFalse);

      // Five more seconds: the zoom has moved on past 1.06.
      await tester.pump(const Duration(seconds: 5));
      expect(kenBurnsScale(tester), greaterThan(1.08));
    });
  });
}
