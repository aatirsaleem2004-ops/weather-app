import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:weather_app/main.dart';
import 'package:weather_app/services/weather_background.dart';
import 'package:weather_app/theme/app_theme.dart';
import 'package:weather_app/widgets/animated_icon.dart';
import 'package:weather_app/widgets/weather_widgets.dart';

/// SUN card exact-match (v1.2.54): the Flutter card now matches the
/// sidebar's SVG card line by line — cyan 21px header icon, 200:84
/// aspect arc, and the 22px cyan sunrise/sunset icons above the times
/// (the old card had no icons there at all).
void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets('SUN card (v1.2.54): header icon, aspect arc, sun-times '
      'icons', (tester) async {
    await tester.pumpWidget(const WeatherApp());
    await tester.tap(find.text("Don't allow"));
    // Poll in real time until the home screen appears (first SQLite open
    // is slow in the test VM — up to ~6s). Same pattern as widget_test.
    for (var i = 0;
        i < 10 && find.text('6:48').evaluate().isEmpty;
        i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump();
    }
    // v1.2.58: at night the header is the MOON card (moon icon +
    // 'MOON'); by day it is the SUN card. Demo data: sunrise 6:48 AM,
    // sunset 5:10 PM — derive the expectation from the same pure
    // helper the app uses, so this test passes at any hour.
    final night = isNight(
      now: DateTime.now(),
      sunrise: '6:48 AM',
      sunset: '5:10 PM',
    );
    expect(find.text(night ? 'MOON' : 'SUN'), findsOneWidget);
    expect(find.text(night ? 'SUN' : 'MOON'), findsNothing);
    expect(find.text('6:48'), findsOneWidget);
    expect(find.text('5:10'), findsOneWidget);

    // Header icon: cyan 21px — moon at night, sunrise by day
    // (v1.2.58; was always sunrise, amber 20px before v1.2.54).
    bool isIcon(Widget w, String asset, double size) =>
        w is AnimatedAppIcon &&
        w.asset == asset &&
        w.size == size &&
        w.color == AuroraColors.cyan;
    expect(
      find.byWidgetPredicate((w) => isIcon(
          w,
          night
              ? 'assets/animations/moon.json'
              : 'assets/animations/sunrise.json',
          21)),
      findsOneWidget,
    );

    // Sun-times icons: 22px cyan sunrise (left) and sunset (right)
    // above the times.
    expect(
      find.byWidgetPredicate(
          (w) => isIcon(w, 'assets/animations/sunrise.json', 22)),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
          (w) => isIcon(w, 'assets/animations/sunset.json', 22)),
      findsOneWidget,
    );

    // The arc is a 200:84 aspect box, exactly like the sidebar's SVG
    // viewBox — the old card used a flexed CustomPaint with a circular
    // arc instead.
    final sunPaint = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is SunArcPainter,
    );
    expect(sunPaint, findsOneWidget);
    final ratio = find.ancestor(of: sunPaint, matching: find.byType(
      AspectRatio,
    ));
    expect(ratio, findsOneWidget);
    expect(
      tester.widget<AspectRatio>(ratio).aspectRatio,
      closeTo(200 / 84, 0.001),
    );
  });
}
