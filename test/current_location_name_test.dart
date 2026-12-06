import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/services/reverse_geocode.dart';
import 'package:weather_app/services/sample_data.dart';

void main() {
  group('nearestCityName', () {
    test('Vehari centre returns just the city name', () {
      expect(nearestCityName(30.045, 72.353), 'Vehari');
    });

    test('~35 km north of Vehari returns Near Vehari', () {
      // 0.315 degrees of latitude ~ 35 km; the next nearest
      // gazetteer city (Khanewal) is ~41 km away, so Vehari stays
      // nearest and the 25-60 km band applies.
      expect(nearestCityName(30.36, 72.353), 'Near Vehari');
    });

    test('far from every gazetteer city returns null', () {
      expect(nearestCityName(0, 0), isNull);
    });
  });

  group('WeatherData.copyWith', () {
    test('overrides only locationName, keeps everything else', () {
      final data = SampleData.vehari();
      expect(data.hourly, isNotEmpty);
      expect(data.daily, isNotEmpty);

      final renamed = data.copyWith(locationName: 'Lahore');

      expect(renamed.locationName, 'Lahore');
      // Everything else identical — same values, same lists.
      expect(renamed.region, data.region);
      expect(renamed.country, data.country);
      expect(renamed.lat, data.lat);
      expect(renamed.lon, data.lon);
      expect(renamed.tempC, data.tempC);
      expect(renamed.feelsLikeC, data.feelsLikeC);
      expect(renamed.conditionText, data.conditionText);
      expect(renamed.conditionIcon, data.conditionIcon);
      expect(renamed.humidity, data.humidity);
      expect(renamed.windKph, data.windKph);
      expect(renamed.windDir, data.windDir);
      expect(renamed.uv, data.uv);
      expect(renamed.visKm, data.visKm);
      expect(renamed.pressureMb, data.pressureMb);
      expect(renamed.cloud, data.cloud);
      expect(renamed.precipMm, data.precipMm);
      expect(renamed.aqiUsEpaIndex, data.aqiUsEpaIndex);
      expect(renamed.sunrise, data.sunrise);
      expect(renamed.sunset, data.sunset);
      expect(renamed.moonrise, data.moonrise);
      expect(renamed.moonset, data.moonset);
      expect(renamed.moonPhase, data.moonPhase);
      expect(renamed.moonIllumination, data.moonIllumination);
      expect(renamed.hourly, same(data.hourly));
      expect(renamed.daily, same(data.daily));
      expect(renamed.lastUpdated, data.lastUpdated);
    });

    test('no arguments keeps the original name', () {
      final data = SampleData.vehari();
      expect(data.copyWith().locationName, data.locationName);
    });
  });
}
