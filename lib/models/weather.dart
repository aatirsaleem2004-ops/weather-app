// Weather models — parsed from WeatherAPI.com forecast.json / search.json.
// All temperatures are stored in Celsius; the UI converts to Fahrenheit
// when the user picks Fahrenheit in Settings.

import '../services/moon_phase.dart' as moon_phase;

double _asDouble(dynamic v, [double fallback = 0]) {
  if (v == null) return fallback;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? fallback;
}

int _asInt(dynamic v, [int fallback = 0]) {
  if (v == null) return fallback;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ?? fallback;
}

DateTime _parseTime(dynamic v, {DateTime? fallback}) {
  if (v == null) return fallback ?? DateTime.now();
  final parsed = DateTime.tryParse(v.toString());
  return parsed ?? (fallback ?? DateTime.now());
}

class SearchResult {
  final String name;
  final String region;
  final String country;
  final double lat;
  final double lon;

  const SearchResult({
    required this.name,
    required this.region,
    required this.country,
    required this.lat,
    required this.lon,
  });

  factory SearchResult.fromJson(Map<String, dynamic> json) => SearchResult(
    name: json['name']?.toString() ?? '',
    region: json['region']?.toString() ?? '',
    country: json['country']?.toString() ?? '',
    lat: _asDouble(json['lat']),
    lon: _asDouble(json['lon']),
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'region': region,
    'country': country,
    'lat': lat,
    'lon': lon,
  };

  String get displayName => region.isEmpty ? name : '$name, $region';
}

class HourlyForecast {
  final DateTime time;
  final double tempC;
  final String conditionText;
  final String conditionIcon;

  const HourlyForecast({
    required this.time,
    required this.tempC,
    required this.conditionText,
    required this.conditionIcon,
  });

  factory HourlyForecast.fromJson(Map<String, dynamic> json) {
    final cond = json['condition'] as Map<String, dynamic>? ?? {};
    return HourlyForecast(
      time: _parseTime(json['time']),
      tempC: _asDouble(json['temp_c']),
      conditionText: cond['text']?.toString() ?? '',
      conditionIcon: cond['icon']?.toString() ?? '',
    );
  }
}

class DailyForecast {
  final DateTime date;
  final double maxTempC;
  final double minTempC;
  final String conditionText;
  final String conditionIcon;

  const DailyForecast({
    required this.date,
    required this.maxTempC,
    required this.minTempC,
    required this.conditionText,
    required this.conditionIcon,
  });

  factory DailyForecast.fromJson(Map<String, dynamic> json) {
    final day = json['day'] as Map<String, dynamic>? ?? {};
    final cond = day['condition'] as Map<String, dynamic>? ?? {};
    return DailyForecast(
      date: _parseTime(json['date']),
      maxTempC: _asDouble(day['maxtemp_c']),
      minTempC: _asDouble(day['mintemp_c']),
      conditionText: cond['text']?.toString() ?? '',
      conditionIcon: cond['icon']?.toString() ?? '',
    );
  }
}

class WeatherData {
  final String locationName;
  final String region;
  final String country;
  final double lat;
  final double lon;
  final double tempC;
  final double feelsLikeC;
  final String conditionText;
  final String conditionIcon;
  final int humidity;
  final double windKph;
  final String windDir;
  final double uv;
  final double visKm;
  final double pressureMb;
  final int cloud;
  final double precipMm;
  final int? aqiUsEpaIndex;
  final String sunrise;
  final String sunset;
  // v1.2.34: moonrise/moonset drive the moon's nightly movement
  // across the Home screen (moonProgress in moon_phase.dart).
  final String moonrise;
  final String moonset;
  // v1.2.35: the moon's phase as a 0..1 number (0 = New Moon,
  // 0.5 = Full Moon) and the illuminated percentage, from the
  // forecast astro block — drives the MoonPhase widget in the hero.
  final double moonPhase;
  final int moonIllumination;
  final List<HourlyForecast> hourly;
  final List<DailyForecast> daily;
  final DateTime lastUpdated;

  const WeatherData({
    required this.locationName,
    required this.region,
    required this.country,
    required this.lat,
    required this.lon,
    required this.tempC,
    required this.feelsLikeC,
    required this.conditionText,
    required this.conditionIcon,
    required this.humidity,
    required this.windKph,
    required this.windDir,
    required this.uv,
    required this.visKm,
    required this.pressureMb,
    required this.cloud,
    required this.precipMm,
    required this.aqiUsEpaIndex,
    required this.sunrise,
    required this.sunset,
    required this.moonrise,
    required this.moonset,
    required this.moonPhase,
    required this.moonIllumination,
    required this.hourly,
    required this.daily,
    required this.lastUpdated,
  });

  /// v1.2.55: copy with a different display name only — used after
  /// a GPS current-location load, where the gazetteer city name
  /// replaces WeatherAPI's tiny locality name ("Lot Number Two").
  /// Every other field is copied unchanged.
  WeatherData copyWith({String? locationName}) {
    return WeatherData(
      locationName: locationName ?? this.locationName,
      region: region,
      country: country,
      lat: lat,
      lon: lon,
      tempC: tempC,
      feelsLikeC: feelsLikeC,
      conditionText: conditionText,
      conditionIcon: conditionIcon,
      humidity: humidity,
      windKph: windKph,
      windDir: windDir,
      uv: uv,
      visKm: visKm,
      pressureMb: pressureMb,
      cloud: cloud,
      precipMm: precipMm,
      aqiUsEpaIndex: aqiUsEpaIndex,
      sunrise: sunrise,
      sunset: sunset,
      moonrise: moonrise,
      moonset: moonset,
      moonPhase: moonPhase,
      moonIllumination: moonIllumination,
      hourly: hourly,
      daily: daily,
      lastUpdated: lastUpdated,
    );
  }

  /// The next-24-hours slice, starting at the current hour.
  List<HourlyForecast> get next24Hours {
    final now = DateTime.now();
    final start = hourly
        .where(
          (h) => !h.time.isBefore(
            DateTime(now.year, now.month, now.day, now.hour),
          ),
        )
        .toList();
    final list = start.isEmpty ? hourly : start;
    return list.take(24).toList();
  }

  factory WeatherData.fromForecastJson(Map<String, dynamic> json) {
    final loc = json['location'] as Map<String, dynamic>? ?? {};
    final cur = json['current'] as Map<String, dynamic>? ?? {};
    final cond = cur['condition'] as Map<String, dynamic>? ?? {};
    final aq = cur['air_quality'] as Map<String, dynamic>?;
    final forecast = json['forecast'] as Map<String, dynamic>? ?? {};
    final days = (forecast['forecastday'] as List? ?? [])
        .map((e) => e as Map<String, dynamic>)
        .toList();

    final hours = <HourlyForecast>[];
    for (final d in days) {
      for (final h in (d['hour'] as List? ?? [])) {
        hours.add(HourlyForecast.fromJson(h as Map<String, dynamic>));
      }
    }
    String sunrise = '';
    String sunset = '';
    String moonrise = '';
    String moonset = '';
    String moonPhaseText = '';
    dynamic moonIlluminationRaw;
    DateTime forecastDate = DateTime.now();
    if (days.isNotEmpty) {
      final astro = days.first['astro'] as Map<String, dynamic>? ?? {};
      sunrise = astro['sunrise']?.toString() ?? '';
      sunset = astro['sunset']?.toString() ?? '';
      moonrise = astro['moonrise']?.toString() ?? '';
      moonset = astro['moonset']?.toString() ?? '';
      moonPhaseText = astro['moon_phase']?.toString() ?? '';
      moonIlluminationRaw = astro['moon_illumination'];
      forecastDate = _parseTime(days.first['date']);
    }
    // v1.2.35: phase from the astro moon_phase text (moonPhaseFromText);
    // when the text is missing or unknown, fall back to the date-based
    // phase, and likewise for the illumination percent — the widget
    // never shows a wrong phase because a field was absent.
    // (Imported under an alias: the field below is also called
    // moonPhase, which would shadow the function inside this class.)
    final computed = moon_phase.moonPhase(forecastDate);
    final moonPhaseValue =
        moon_phase.moonPhaseFromText(moonPhaseText) ??
        computed.ageDays / moon_phase.synodicMonthDays;
    final moonIlluminationValue = moonIlluminationRaw == null
        ? (computed.illumination * 100).round()
        : _asInt(moonIlluminationRaw);
    return WeatherData(
      locationName: loc['name']?.toString() ?? '',
      region: loc['region']?.toString() ?? '',
      country: loc['country']?.toString() ?? '',
      lat: _asDouble(loc['lat']),
      lon: _asDouble(loc['lon']),
      tempC: _asDouble(cur['temp_c']),
      feelsLikeC: _asDouble(cur['feelslike_c']),
      conditionText: cond['text']?.toString() ?? '',
      conditionIcon: cond['icon']?.toString() ?? '',
      humidity: _asInt(cur['humidity']),
      windKph: _asDouble(cur['wind_kph']),
      windDir: cur['wind_dir']?.toString() ?? '',
      uv: _asDouble(cur['uv']),
      visKm: _asDouble(cur['vis_km']),
      pressureMb: _asDouble(cur['pressure_mb']),
      cloud: _asInt(cur['cloud']),
      precipMm: _asDouble(cur['precip_mm']),
      aqiUsEpaIndex: aq == null
          ? null
          : _asInt(aq['us-epa-index'], -1) == -1
          ? null
          : _asInt(aq['us-epa-index']),
      sunrise: sunrise,
      sunset: sunset,
      moonrise: moonrise,
      moonset: moonset,
      moonPhase: moonPhaseValue,
      moonIllumination: moonIlluminationValue,
      hourly: hours,
      daily: days.map(DailyForecast.fromJson).toList(),
      lastUpdated: _parseTime(cur['last_updated']),
    );
  }
}

/// Temperature helpers — pure, unit-tested.
double celsiusToFahrenheit(double c) => c * 9 / 5 + 32;

double displayTemp(double tempC, String unit) =>
    unit == 'fahrenheit' ? celsiusToFahrenheit(tempC) : tempC;

String tempUnitLabel(String unit) => unit == 'fahrenheit' ? '°F' : '°C';

String formatTemp(double tempC, String unit) =>
    '${displayTemp(tempC, unit).round()}°';
