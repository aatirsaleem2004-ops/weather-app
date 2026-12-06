import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/models/weather.dart';
import 'package:weather_app/screens/map_screen.dart';
import 'package:weather_app/services/weather_background.dart';

WeatherData _sampleWeather({
  required double tempC,
  required String conditionText,
}) {
  return WeatherData(
    locationName: 'Vehari',
    region: 'Punjab',
    country: 'Pakistan',
    lat: 30.045,
    lon: 72.353,
    tempC: tempC,
    feelsLikeC: tempC,
    conditionText: conditionText,
    conditionIcon: '',
    humidity: 27,
    windKph: 2.8,
    windDir: 'SE',
    uv: 1,
    visKm: 10,
    pressureMb: 1015,
    cloud: 50,
    precipMm: 0,
    aqiUsEpaIndex: null,
    sunrise: '6:48 AM',
    sunset: '5:10 PM',
    moonrise: '5:00 PM',
    moonset: '7:00 AM',
    moonPhase: 0.75,
    moonIllumination: 45,
    hourly: const [],
    daily: const [],
    lastUpdated: DateTime(2026, 12, 2, 10, 0),
  );
}

void main() {
  group('mapBackgroundFor', () {
    test('no weather yet returns null (Aurora gradient shows)', () {
      expect(mapBackgroundFor(null), isNull);
    });

    test('returns the same photo as backgroundFor for hot weather', () {
      final weather = _sampleWeather(tempC: 32, conditionText: 'Sunny');
      final mapBg = mapBackgroundFor(weather);
      final homeBg = backgroundFor(tempC: 32, conditionText: 'Sunny');
      expect(mapBg, isNotNull);
      expect(mapBg!.imageUrl, homeBg.imageUrl);
      expect(mapBg.label, homeBg.label);
    });

    test('returns the same photo as backgroundFor for cool overcast', () {
      final weather = _sampleWeather(tempC: 18, conditionText: 'Overcast');
      final mapBg = mapBackgroundFor(weather);
      final homeBg = backgroundFor(tempC: 18, conditionText: 'Overcast');
      expect(mapBg, isNotNull);
      expect(mapBg!.imageUrl, homeBg.imageUrl);
      expect(mapBg.label, homeBg.label);
    });

    test('rain at 32 still picks the rainy photo, like Home', () {
      final weather =
          _sampleWeather(tempC: 32, conditionText: 'Light rain');
      final mapBg = mapBackgroundFor(weather);
      final homeBg =
          backgroundFor(tempC: 32, conditionText: 'Light rain');
      expect(mapBg, isNotNull);
      expect(mapBg!.imageUrl, homeBg.imageUrl);
      expect(mapBg.label, 'Rainy');
    });

    test('at night the map photo matches the Home night photo', () {
      final weather = _sampleWeather(tempC: 18, conditionText: 'Overcast');
      final night = DateTime(2026, 12, 2, 21, 0);
      final mapBg = mapBackgroundFor(weather, now: night);
      final homeBg = backgroundFor(
        tempC: 18,
        conditionText: 'Overcast',
        now: night,
        sunrise: '6:48 AM',
        sunset: '5:10 PM',
      );
      expect(mapBg, isNotNull);
      expect(mapBg!.imageUrl, homeBg.imageUrl);
      expect(mapBg.label, 'Cloudy Night');
    });
  });
}
