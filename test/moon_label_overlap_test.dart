import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/models/weather.dart';
import 'package:weather_app/screens/home_screen.dart';
import 'package:weather_app/services/sample_data.dart';

/// Hero moon phase label vs the header region line (v1.2.60).
///
/// The user's Dec 5 screenshot: on a notched phone the low moon's
/// label ("Last Quarter · 45% lit", 10px above the moon) landed on
/// the "Punjab, Pakistan" region line. The label is lifted clear of
/// the region line when it would cross it (see moonLabelTop); the
/// moon itself never moves.
void main() {
  String clock(DateTime t) {
    final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final ampm = t.hour < 12 ? 'AM' : 'PM';
    return '$hour:${t.minute.toString().padLeft(2, '0')} $ampm';
  }

  /// Night weather with the moon 1h into a 14h night — low on the
  /// left of the arc, progress ~0.07, exactly the screenshot's
  /// position. Times are relative to now so the test runs at any
  /// hour (the moon/arc math only reads clock times).
  WeatherData nightWeatherLowLeftMoon() {
    final now = DateTime.now();
    final base = SampleData.vehari();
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
      sunrise: clock(now.subtract(const Duration(hours: 14))),
      sunset: clock(now.subtract(const Duration(hours: 2))),
      moonrise: clock(now.subtract(const Duration(hours: 1))),
      moonset: clock(now.add(const Duration(hours: 13))),
      moonPhase: base.moonPhase,
      moonIllumination: base.moonIllumination,
      hourly: base.hourly,
      daily: base.daily,
      lastUpdated: base.lastUpdated,
    );
  }

  Future<void> pumpHome(WidgetTester tester, WeatherData w) async {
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
  }

  testWidgets(
      'low-left moon label does not intersect the region line on a notched phone',
      (tester) async {
    // Tall phone with a 44px status-bar inset (the screenshot's
    // phone): the label used to land on the region line here.
    tester.view.physicalSize = const Size(480, 844);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 44);
    addTearDown(tester.view.reset);

    await pumpHome(tester, nightWeatherLowLeftMoon());

    final label = find.text('Last Quarter · 45% lit');
    final region = find.text('Punjab, Pakistan');
    expect(label, findsOneWidget);
    expect(region, findsOneWidget);
    final labelRect = tester.getRect(label);
    final regionRect = tester.getRect(region);
    expect(labelRect.overlaps(regionRect), isFalse,
        reason: 'label $labelRect vs region $regionRect');

    // The label is still above the moon (at least the 10px gap).
    final moon = find.byKey(const ValueKey('hero-moon'));
    expect(moon, findsOneWidget);
    expect(labelRect.bottom,
        lessThanOrEqualTo(tester.getRect(moon).top - 10 + 0.5));
  });
}
