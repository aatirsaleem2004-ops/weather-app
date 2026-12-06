import '../models/weather.dart';

/// Built-in demo data — EXACTLY the values in the reference screenshots
/// (Vehari, 1 Dec 2026, 9:05 PM). Used when no WeatherAPI key is configured
/// or when the live API call fails. The UI always labels this as demo data.
class SampleData {
  static const List<SearchResult> cities = [
    SearchResult(
      name: 'Vehari',
      region: 'Punjab',
      country: 'Pakistan',
      lat: 30.045,
      lon: 72.35,
    ),
    SearchResult(
      name: 'Lahore',
      region: 'Punjab',
      country: 'Pakistan',
      lat: 31.5204,
      lon: 74.3587,
    ),
    SearchResult(
      name: 'Karachi',
      region: 'Sindh',
      country: 'Pakistan',
      lat: 24.8607,
      lon: 67.0011,
    ),
    SearchResult(
      name: 'Islamabad',
      region: 'Islamabad',
      country: 'Pakistan',
      lat: 33.6844,
      lon: 73.0479,
    ),
    SearchResult(
      name: 'Multan',
      region: 'Punjab',
      country: 'Pakistan',
      lat: 30.1575,
      lon: 71.5249,
    ),
    SearchResult(
      name: 'Rawalpindi',
      region: 'Punjab',
      country: 'Pakistan',
      lat: 33.5651,
      lon: 73.0169,
    ),
    SearchResult(
      name: 'Faisalabad',
      region: 'Punjab',
      country: 'Pakistan',
      lat: 31.4504,
      lon: 73.1350,
    ),
  ];

  static WeatherData vehari({DateTime? now}) {
    final base = now ?? DateTime.now();
    final today = DateTime(base.year, base.month, base.day);
    // First 6 hourly temps match the screenshot: Now 18, 10PM 17, 11PM 16,
    // 12AM 17, 1AM 17, 2AM 16. The rest continue the night/day curve.
    const hourlyTemps = [
      18.0,
      17.0,
      16.0,
      17.0,
      17.0,
      16.0,
      15.0,
      15.0,
      14.0,
      14.0,
      14.0,
      15.0,
      17.0,
      19.0,
      21.0,
      23.0,
      25.0,
      26.0,
      25.0,
      23.0,
      21.0,
      19.0,
      18.0,
      17.0,
    ];
    final startHour = DateTime(base.year, base.month, base.day, base.hour);
    final hourly = List<HourlyForecast>.generate(24, (i) {
      return HourlyForecast(
        time: startHour.add(Duration(hours: i)),
        tempC: hourlyTemps[i],
        conditionText: 'Overcast',
        conditionIcon: '',
      );
    });
    // Daily values match the screenshots: Today 14/26, Dec 2 15/25,
    // Dec 3 13/25, Dec 4 14/26 Cloudy, Dec 5 15/25, Dec 6 13/24 Fair,
    // Dec 7 13/23 Cloudy. (v1.2.50: 7-day forecast restored — the
    // account is in its 7-day Business trial, so days=7 works.)
    const dailySpec = [
      (14.0, 26.0, 'Overcast'),
      (15.0, 25.0, 'Overcast'),
      (13.0, 25.0, 'Overcast'),
      (14.0, 26.0, 'Cloudy'),
      (15.0, 25.0, 'Overcast'),
      (13.0, 24.0, 'Fair'),
      (13.0, 23.0, 'Cloudy'),
    ];
    final daily = List<DailyForecast>.generate(7, (i) {
      return DailyForecast(
        date: today.add(Duration(days: i)),
        minTempC: dailySpec[i].$1,
        maxTempC: dailySpec[i].$2,
        conditionText: dailySpec[i].$3,
        conditionIcon: '',
      );
    });
    return WeatherData(
      locationName: 'Vehari',
      region: 'Punjab',
      country: 'Pakistan',
      lat: 30.045,
      lon: 72.35,
      tempC: 18,
      feelsLikeC: 18,
      conditionText: 'Overcast',
      conditionIcon: '',
      humidity: 27,
      windKph: 2.8,
      windDir: 'SEW',
      uv: 1,
      visKm: 10,
      pressureMb: 1015,
      cloud: 100,
      precipMm: 0.0,
      aqiUsEpaIndex: 5, // US EPA index 5 = "Very Unhealthy" (~231 AQI)
      sunrise: '6:48 AM',
      sunset: '5:10 PM',
      // v1.2.34: demo moonrise/moonset span the whole demo night
      // (sunset 5:10 PM, sunrise 6:48 AM), so the demo moon is
      // visible and moving all night.
      moonrise: '5:00 PM',
      moonset: '7:00 AM',
      // v1.2.35: tonight is Last Quarter, illumination ~45%.
      moonPhase: 0.75,
      moonIllumination: 45,
      hourly: hourly,
      daily: daily,
      lastUpdated: base,
    );
  }

  /// Demo temp + condition for the four cities in the sidebar's
  /// CITIES data — the only temps the app knows without a live API
  /// call (v1.2.49: Locations rows + Map chips). A city NOT in this
  /// map gets NO temp shown, never a made-up one: live search
  /// results and unlisted cities show no temp.
  ///   Vehari 18° Overcast · Lahore 21° Hazy sunshine ·
  ///   Karachi 26° Clear & warm · Islamabad 13° Clear & cool.
  static ({double tempC, String condition})? demoCity(String name) {
    switch (name.toLowerCase()) {
      case 'vehari':
        return (tempC: 18, condition: 'Overcast');
      case 'lahore':
        return (tempC: 21, condition: 'Hazy sunshine');
      case 'karachi':
        return (tempC: 26, condition: 'Clear & warm');
      case 'islamabad':
        return (tempC: 13, condition: 'Clear & cool');
      default:
        return null;
    }
  }

  /// AQI display value shown in the reference (231). WeatherAPI returns the
  /// US EPA index (1-6); the reference's 231 is the US AQI number, so for
  /// demo data we show it directly. Live data shows the EPA index label.
  static const int demoAqiNumber = 231;
}
