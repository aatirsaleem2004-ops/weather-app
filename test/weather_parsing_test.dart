import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/models/weather.dart';

Map<String, dynamic> forecastFixture() => {
  'location': {
    'name': 'Vehari',
    'region': 'Punjab',
    'country': 'Pakistan',
    'lat': 30.045,
    'lon': 72.35,
  },
  'current': {
    'last_updated': '2026-12-01 21:05',
    'temp_c': 18.0,
    'feelslike_c': 17.0,
    'condition': {
      'text': 'Overcast',
      'icon': '//cdn.weatherapi.com/weather/64x64/day/122.png',
    },
    'humidity': 27,
    'wind_kph': 2.8,
    'wind_dir': 'SEW',
    'uv': 1.0,
    'vis_km': 10.0,
    'pressure_mb': 1015.0,
    'cloud': 100,
    'precip_mm': 0.0,
    'air_quality': {'us-epa-index': 5},
  },
  'forecast': {
    'forecastday': [
      {
        'date': '2026-12-01',
        'day': {
          'maxtemp_c': 26.0,
          'mintemp_c': 14.0,
          'condition': {'text': 'Overcast', 'icon': ''},
        },
        'astro': {
          'sunrise': '06:48 AM',
          'sunset': '05:10 PM',
          'moonrise': '05:00 PM',
          'moonset': '07:00 AM',
          'moon_phase': 'Last Quarter',
          'moon_illumination': '45',
        },
        'hour': [
          {
            'time': '2026-12-01 21:00',
            'temp_c': 18.0,
            'condition': {'text': 'Overcast', 'icon': ''},
          },
          {
            'time': '2026-12-01 22:00',
            'temp_c': 17.0,
            'condition': {'text': 'Overcast', 'icon': ''},
          },
        ],
      },
      {
        'date': '2026-12-02',
        'day': {
          'maxtemp_c': 25.0,
          'mintemp_c': 15.0,
          'condition': {'text': 'Overcast', 'icon': ''},
        },
        'astro': {'sunrise': '06:49 AM', 'sunset': '05:10 PM'},
        'hour': [],
      },
    ],
  },
};

void main() {
  test('parses WeatherAPI forecast.json into WeatherData', () {
    final w = WeatherData.fromForecastJson(forecastFixture());
    expect(w.locationName, 'Vehari');
    expect(w.region, 'Punjab');
    expect(w.tempC, 18.0);
    expect(w.feelsLikeC, 17.0);
    expect(w.conditionText, 'Overcast');
    expect(w.humidity, 27);
    expect(w.windKph, 2.8);
    expect(w.windDir, 'SEW');
    expect(w.uv, 1.0);
    expect(w.visKm, 10.0);
    expect(w.pressureMb, 1015.0);
    expect(w.cloud, 100);
    expect(w.precipMm, 0.0);
    expect(w.aqiUsEpaIndex, 5);
    expect(w.sunrise, '06:48 AM');
    expect(w.sunset, '05:10 PM');
    expect(w.moonrise, '05:00 PM');
    expect(w.moonset, '07:00 AM');
    // v1.2.35: astro moon_phase text -> 0..1 number, illumination %.
    expect(w.moonPhase, 0.75);
    expect(w.moonIllumination, 45);
    expect(w.daily.length, 2);
    expect(w.daily[0].maxTempC, 26.0);
    expect(w.daily[0].minTempC, 14.0);
    expect(w.daily[1].maxTempC, 25.0);
    expect(w.hourly.length, 2);
    expect(w.hourly[0].tempC, 18.0);
    expect(w.hourly[1].tempC, 17.0);
  });

  test('parses WeatherAPI search.json results', () {
    final r = SearchResult.fromJson({
      'name': 'Lahore',
      'region': 'Punjab',
      'country': 'Pakistan',
      'lat': 31.5204,
      'lon': 74.3587,
    });
    expect(r.name, 'Lahore');
    expect(r.displayName, 'Lahore, Punjab');
    expect(r.lat, 31.5204);
  });

  test('temperature conversion', () {
    expect(celsiusToFahrenheit(0), 32.0);
    expect(celsiusToFahrenheit(18), closeTo(64.4, 0.01));
    expect(celsiusToFahrenheit(100), 212.0);
    expect(displayTemp(18, 'celsius'), 18.0);
    expect(displayTemp(18, 'fahrenheit'), closeTo(64.4, 0.01));
    expect(formatTemp(18, 'celsius'), '18°');
    expect(formatTemp(18, 'fahrenheit'), '64°');
    expect(tempUnitLabel('fahrenheit'), '°F');
    expect(tempUnitLabel('celsius'), '°C');
  });
}
