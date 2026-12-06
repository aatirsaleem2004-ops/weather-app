import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/models/weather.dart';
import 'package:weather_app/screens/home_screen.dart';
import 'package:weather_app/services/moon_phase.dart' as moon_phase;
import 'package:weather_app/services/sample_data.dart';
import 'package:weather_app/widgets/animated_icon.dart';
import 'package:weather_app/widgets/moon_phase_widget.dart';
import 'package:weather_app/widgets/weather_widgets.dart';

/// SUN card night moon (v1.2.56): at night, while the moon is up, a
/// small MoonPhase travels the SUN card arc (the sidebar's behaviour)
/// and the sun disc is hidden; by day, or with the moon down, the sun
/// stays — resting dimmed just below the horizon at night (v1.2.15).
void main() {
  group('sunCardMoonProgress (v1.2.56)', () {
    test('night + moon up returns the moon progress', () {
      final p = sunCardMoonProgress(
        now: DateTime(2026, 12, 4, 22, 0),
        sunrise: '6:48 AM',
        sunset: '5:10 PM',
        moonrise: '8:00 PM',
        moonset: '6:00 AM',
      );
      // (22:00 - 20:00) / 10h span = 0.2.
      expect(p, closeTo(0.2, 0.001));
    });

    test('night + moon down returns null (Dec 4 real case: moon set '
        '1:51 PM, rises 2:13 AM)', () {
      expect(
        sunCardMoonProgress(
          now: DateTime(2026, 12, 4, 22, 0),
          sunrise: '6:48 AM',
          sunset: '5:10 PM',
          moonrise: '2:13 AM',
          moonset: '1:51 PM',
        ),
        isNull,
      );
    });

    test('day returns null even when the moon is up', () {
      expect(
        sunCardMoonProgress(
          now: DateTime(2026, 12, 4, 10, 0),
          sunrise: '6:48 AM',
          sunset: '5:10 PM',
          moonrise: '8:00 AM',
          moonset: '8:00 PM',
        ),
        isNull,
      );
    });

    test('unparseable times return null', () {
      expect(
        sunCardMoonProgress(
          now: DateTime(2026, 12, 4, 22, 0),
          sunrise: '',
          sunset: '5:10 PM',
          moonrise: '8:00 PM',
          moonset: '6:00 AM',
        ),
        isNull,
      );
      expect(
        sunCardMoonProgress(
          now: DateTime(2026, 12, 4, 22, 0),
          sunrise: '6:48 AM',
          sunset: '5:10 PM',
          moonrise: '',
          moonset: '6:00 AM',
        ),
        isNull,
      );
    });

    test('SunCardMoonLayout centres the moon on the arc (ends and '
        'noon)', () {
      const delegate = SunCardMoonLayout(progress: 0.5, moonSize: 20);
      // Noon: arc centre is (0.5W, 0.06W) in a 200x84 box — the moon's
      // top-left is the centre minus half its size.
      final noon = delegate.getPositionForChild(
        const Size(200, 84),
        const Size(20, 20),
      );
      expect(noon.dx, closeTo(100 - 10, 0.001));
      expect(noon.dy, closeTo(12 - 10, 0.001));
      // Moonrise: left end, on the horizon (y = 74 in viewBox units).
      final rise = const SunCardMoonLayout(progress: 0, moonSize: 20)
          .getPositionForChild(const Size(200, 84), const Size(20, 20));
      expect(rise.dx, closeTo(14 - 10, 0.001));
      expect(rise.dy, closeTo(74 - 10, 0.001));
    });
  });

  group('SUN card moon widget (v1.2.56)', () {
    testWidgets('night + moon up shows the moon on the arc, sun hidden',
        (tester) async {
      final now = DateTime.now();
      final w = _withTimes(
        SampleData.vehari(),
        sunrise: _clock(now.subtract(const Duration(hours: 14))),
        sunset: _clock(now.subtract(const Duration(hours: 2))),
        moonrise: _clock(now.subtract(const Duration(hours: 3))),
        moonset: _clock(now.add(const Duration(hours: 5))),
      );
      await _pumpHome(tester, w);
      // v1.2.58: at night the header is the MOON card, even while the
      // moon is up on the arc.
      expect(find.text('MOON'), findsOneWidget);
      expect(find.text('SUN'), findsNothing);
      expect(_headerIcon(), findsOneWidget);
      expect(_headerIconAsset(tester), 'assets/animations/moon.json');
      _expectSunTimesRow(tester, w);

      // The moon on the SUN card arc, phase from the weather data,
      // fixed 20px (see sunCardMoonSize).
      // (The hero moon is a second MoonPhase elsewhere on the screen,
      // so the finder is scoped to the SUN card arc Stack.)
      final moon = _cardMoon();
      expect(moon, findsOneWidget);
      expect(tester.widget<MoonPhase>(moon).phase, 0.75);
      expect(tester.widget<MoonPhase>(moon).size, sunCardMoonSize);

      // On the arc at the expected position: the moon's centre sits on
      // sunArcCenter for the moon's progress (the sun's ellipse).
      final stackTopLeft = tester.getTopLeft(_arcStack);
      final stackSize = tester.getSize(_arcStack);
      final progress = moon_phase.moonProgress(
        now: DateTime.now(),
        moonrise: w.moonrise,
        moonset: w.moonset,
      )!;
      final expected = sunArcCenter(size: stackSize, progress: progress);
      final center = tester.getCenter(moon);
      // 2px tolerance: the widget and the test read the clock up to a
      // minute apart, and the moon moves ~0.6px per minute.
      expect(center.dx, closeTo(stackTopLeft.dx + expected.dx, 2.0));
      expect(center.dy, closeTo(stackTopLeft.dy + expected.dy, 2.0));

      // The sun disc is hidden while the moon takes the arc.
      expect(_sunPainter(tester).showSun, isFalse);
    });

    testWidgets('night + moon down keeps the sun resting below the '
        'horizon', (tester) async {
      final now = DateTime.now();
      final w = _withTimes(
        SampleData.vehari(),
        sunrise: _clock(now.subtract(const Duration(hours: 14))),
        sunset: _clock(now.subtract(const Duration(hours: 2))),
        moonrise: _clock(now.add(const Duration(hours: 2))),
        moonset: _clock(now.add(const Duration(hours: 9))),
      );
      await _pumpHome(tester, w);
      // v1.2.58: at night the header is the MOON card even when the
      // moon is down and the arc shows the resting sun.
      expect(find.text('MOON'), findsOneWidget);
      expect(find.text('SUN'), findsNothing);
      expect(_headerIcon(), findsOneWidget);
      expect(_headerIconAsset(tester), 'assets/animations/moon.json');
      _expectSunTimesRow(tester, w);
      expect(_cardMoon(), findsNothing);
      final painter = _sunPainter(tester);
      expect(painter.showSun, isTrue);
      // After sunset: the sun rests just below the horizon (v1.2.15).
      expect(painter.progress, greaterThan(1.0));
    });

    testWidgets('day shows no moon', (tester) async {
      final now = DateTime.now();
      final w = _withTimes(
        SampleData.vehari(),
        sunrise: _clock(now.subtract(const Duration(hours: 2))),
        sunset: _clock(now.add(const Duration(hours: 3))),
        moonrise: _clock(now.subtract(const Duration(hours: 1))),
        moonset: _clock(now.add(const Duration(hours: 6))),
      );
      await _pumpHome(tester, w);
      // v1.2.58: by day the header stays the SUN card.
      expect(find.text('SUN'), findsOneWidget);
      expect(find.text('MOON'), findsNothing);
      expect(_headerIcon(), findsOneWidget);
      expect(
        _headerIconAsset(tester),
        'assets/animations/sunrise.json',
      );
      _expectSunTimesRow(tester, w);
      expect(_cardMoon(), findsNothing);
      final painter = _sunPainter(tester);
      expect(painter.showSun, isTrue);
      expect(painter.progress, inInclusiveRange(0.0, 1.0));
    });
  });
}

/// 'h:mm AM/PM' clock string for a DateTime (WeatherAPI astro format).
String _clock(DateTime t) {
  var h = t.hour % 12;
  if (h == 0) h = 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} '
      '${t.hour >= 12 ? 'PM' : 'AM'}';
}

/// Demo weather with the sun/moon times overridden — same pattern as
/// _withDaily in widget_test.dart (WeatherData has no full copyWith).
WeatherData _withTimes(
  WeatherData base, {
  required String sunrise,
  required String sunset,
  required String moonrise,
  required String moonset,
}) {
  return WeatherData(
    locationName: base.locationName,
    region: base.region,
    country: base.country,
    lat: base.lat,
    lon: base.lon,
    tempC: base.tempC,
    feelsLikeC: base.feelsLikeC,
    conditionText: base.conditionText,
    conditionIcon: base.conditionIcon,
    humidity: base.humidity,
    windKph: base.windKph,
    windDir: base.windDir,
    uv: base.uv,
    visKm: base.visKm,
    pressureMb: base.pressureMb,
    cloud: base.cloud,
    precipMm: base.precipMm,
    aqiUsEpaIndex: base.aqiUsEpaIndex,
    sunrise: sunrise,
    sunset: sunset,
    moonrise: moonrise,
    moonset: moonset,
    moonPhase: base.moonPhase,
    moonIllumination: base.moonIllumination,
    hourly: base.hourly,
    daily: base.daily,
    lastUpdated: base.lastUpdated,
  );
}

Future<void> _pumpHome(WidgetTester tester, WeatherData w) async {
  await tester.pumpWidget(
    MaterialApp(
      home: HomeScreen(
        weather: w,
        isDemo: false,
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
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// The SUN card's arc Stack, and the MoonPhase inside it (if any).
final _arcStack = find.byKey(const ValueKey('sun-arc-stack'));

Finder _cardMoon() =>
    find.descendant(of: _arcStack, matching: find.byType(MoonPhase));

/// The SUN/MOON card header icon (v1.2.58): the 21px AnimatedAppIcon
/// inside the card that holds the arc Stack. Size picks the header
/// out — the sun-times icons in the same card are 22px.
Finder _headerIcon() => find.descendant(
      of: find
          .ancestor(of: _arcStack, matching: find.byType(GlassCard))
          .first,
      matching: find.byWidgetPredicate(
        (w) => w is AnimatedAppIcon && w.size == 21,
      ),
    );

String _headerIconAsset(WidgetTester tester) =>
    tester.widget<AnimatedAppIcon>(_headerIcon()).asset;

/// The sun-times row is untouched by the v1.2.58 header switch: its
/// 22px sunrise/sunset icons, the times, and the 'am · sunrise' /
/// 'pm · sunset' labels are all still there. Times render with the
/// AM/PM suffix stripped, exactly like the app does.
void _expectSunTimesRow(WidgetTester tester, WeatherData w) {
  bool isIcon(Widget widget, String asset) =>
      widget is AnimatedAppIcon &&
      widget.asset == asset &&
      widget.size == 22;
  expect(
    find.byWidgetPredicate(
        (widget) => isIcon(widget, 'assets/animations/sunrise.json')),
    findsOneWidget,
  );
  expect(
    find.byWidgetPredicate(
        (widget) => isIcon(widget, 'assets/animations/sunset.json')),
    findsOneWidget,
  );
  // The times render with the AM/PM suffix stripped, exactly like the
  // app does. findsWidgets, not findsOneWidget: in these tests sunrise
  // and sunset are exactly 12h apart (now-14h / now-2h), so both strip
  // to the same string (e.g. '1:24' for 1:24 AM and 1:24 PM).
  expect(
    find.text(w.sunrise.replaceAll(' AM', '').replaceAll(' am', '')),
    findsWidgets,
  );
  expect(
    find.text(w.sunset.replaceAll(' PM', '').replaceAll(' pm', '')),
    findsWidgets,
  );
  expect(find.text('am · sunrise'), findsOneWidget);
  expect(find.text('pm · sunset'), findsOneWidget);
}

SunArcPainter _sunPainter(WidgetTester tester) {
  final paint = find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is SunArcPainter,
  );
  expect(paint, findsOneWidget);
  return tester.widget<CustomPaint>(paint).painter as SunArcPainter;
}
