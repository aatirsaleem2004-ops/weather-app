import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/weather.dart';
import 'database_helper.dart';
import 'sample_data.dart';

/// Result of a weather fetch: live data, cached data, or demo data.
class WeatherResult {
  final WeatherData data;
  final bool isDemo;
  final bool fromCache;
  final String? error;

  const WeatherResult({
    required this.data,
    required this.isDemo,
    this.fromCache = false,
    this.error,
  });
}

/// WeatherAPI.com client — the ONLY weather provider used by this app.
///
/// Endpoints (Free plan):
///   GET /v1/forecast.json?q=[lat,lon or city]&days=7&aqi=yes&alerts=no
///   GET /v1/search.json?q=[query]
/// The key comes from --dart-define=WEATHER_API_KEY (see lib/config.dart).
/// With no key, or when the network/API fails, built-in sample data is
/// returned and [WeatherResult.isDemo] is true.
class WeatherApi {
  WeatherApi({http.Client? client, DatabaseHelper? db})
    : _client = client ?? http.Client(),
      _db = db ?? DatabaseHelper();

  final http.Client _client;
  final DatabaseHelper _db;

  Future<WeatherResult> fetchWeather({
    double? lat,
    double? lon,
    String? city,
  }) async {
    final query = city?.trim().isNotEmpty == true
        ? city!.trim()
        : (lat != null && lon != null
              ? '${lat.toStringAsFixed(4)},${lon.toStringAsFixed(4)}'
              : 'Vehari');
    final cacheKey = lat != null && lon != null
        ? DatabaseHelper.cacheKeyFor(lat, lon)
        : DatabaseHelper.cacheKeyForCity(query);

    if (!Config.hasApiKey) {
      return WeatherResult(data: SampleData.vehari(), isDemo: true);
    }

    try {
      final uri = Uri.parse('${Config.weatherApiBase}/forecast.json').replace(
        queryParameters: {
          'key': Config.apiKey,
          'q': query,
          'days': '7',
          'aqi': 'yes',
          'alerts': 'no',
        },
      );
      final response = await _client
          .get(uri)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        return await _fallback(
          cacheKey,
          'WeatherAPI error ${response.statusCode}',
        );
      }
      await _db.saveCache(cacheKey, response.body);
      final data = WeatherData.fromForecastJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
      return WeatherResult(data: data, isDemo: false);
    } catch (e) {
      return await _fallback(cacheKey, e.toString());
    }
  }

  Future<WeatherResult> _fallback(String cacheKey, String error) async {
    try {
      final cached = await _db.getCache(cacheKey);
      if (cached != null) {
        return WeatherResult(
          data: WeatherData.fromForecastJson(
            jsonDecode(cached) as Map<String, dynamic>,
          ),
          isDemo: false,
          fromCache: true,
          error: error,
        );
      }
    } catch (_) {
      // Fall through to demo data.
    }
    return WeatherResult(data: SampleData.vehari(), isDemo: true, error: error);
  }

  /// City search. Without a key, filters the built-in sample city list.
  Future<List<SearchResult>> searchCities(String query) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return [];
    if (!Config.hasApiKey) {
      return SampleData.cities
          .where(
            (c) =>
                c.name.toLowerCase().contains(q) ||
                c.region.toLowerCase().contains(q) ||
                c.country.toLowerCase().contains(q),
          )
          .toList();
    }
    try {
      final uri = Uri.parse(
        '${Config.weatherApiBase}/search.json',
      ).replace(queryParameters: {'key': Config.apiKey, 'q': query.trim()});
      final response = await _client
          .get(uri)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return [];
      final list = jsonDecode(response.body) as List;
      return list
          .map((e) => SearchResult.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }
}
