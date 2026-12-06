/// Place name for a tapped map point.
///
/// Two sources, in order:
///   1. A built-in gazetteer of ~50 Pakistani cities/towns
///      ([nearestPlaceName]) — instant, works offline. Within 25 km the
///      full name is used ("Gujranwala, Punjab, Pakistan"), within
///      60 km "Near ..." (the full name prefixed with "Near"), else null.
///   2. Esri's free reverse-geocode endpoint — no API key, no billing:
///        GET geocode.arcgis.com/arcgis/rest/services/World/GeocodeServer/
///            reverseGeocode?location={lon},{lat}&f=json
///        (note: location is lon,lat)
///
/// The response carries an `address` object with `City`, `Region`,
/// `CntryName`, `PlaceName`, … and a `location` object with `x` (lon) /
/// `y` (lat).
/// [parseReverseGeocodeName] is pure and unit-tested; [fetchPlaceName]
/// does the network call with a 5s timeout and falls back to the
/// coordinates label on any error, so the sheet always has a title.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import 'map_query.dart';

/// One gazetteer entry: a Pakistani city/town with its province and
/// approximate coordinates (good to a few km — the gazetteer is only
/// used to name a tapped point, never for navigation).
class _GazetteerPlace {
  const _GazetteerPlace(this.name, this.province, this.lat, this.lon);
  final String name;
  final String province;
  final double lat;
  final double lon;

  /// Full display name: "City, Province, Pakistan".
  String get fullName => '$name, $province, Pakistan';
}

/// Built-in gazetteer (~50 Pakistani cities/towns). The online
/// reverse-geocode fetch sometimes does not complete in time (or the
/// device is offline), so the sheet resolves the name locally first —
/// the user sees "Gujranwala, Punjab, Pakistan" instantly instead of
/// bare coordinates.
const List<_GazetteerPlace> _gazetteer = [
  _GazetteerPlace('Vehari', 'Punjab', 30.045, 72.353),
  _GazetteerPlace('Lahore', 'Punjab', 31.5204, 74.3587),
  _GazetteerPlace('Gujranwala', 'Punjab', 32.161, 74.186),
  _GazetteerPlace('Sheikhupura', 'Punjab', 31.708, 74.004),
  _GazetteerPlace('Faisalabad', 'Punjab', 31.4187, 73.0791),
  _GazetteerPlace(
    'Islamabad',
    'Islamabad Capital Territory',
    33.6844,
    73.0479,
  ),
  _GazetteerPlace('Rawalpindi', 'Punjab', 33.6261, 73.0681),
  _GazetteerPlace('Karachi', 'Sindh', 24.8607, 67.0011),
  _GazetteerPlace('Multan', 'Punjab', 30.1575, 71.5249),
  _GazetteerPlace('Peshawar', 'Khyber Pakhtunkhwa', 34.0151, 71.5249),
  _GazetteerPlace('Quetta', 'Balochistan', 30.1798, 66.9750),
  _GazetteerPlace('Sargodha', 'Punjab', 32.0837, 72.6711),
  _GazetteerPlace('Bahawalpur', 'Punjab', 29.3956, 71.6836),
  _GazetteerPlace('Sialkot', 'Punjab', 32.4945, 74.5229),
  _GazetteerPlace('Hyderabad', 'Sindh', 25.3960, 68.3578),
  _GazetteerPlace('Abbottabad', 'Khyber Pakhtunkhwa', 34.1688, 73.2215),
  _GazetteerPlace('Murree', 'Punjab', 33.9047, 73.3903),
  _GazetteerPlace('Skardu', 'Gilgit-Baltistan', 35.2971, 75.6333),
  _GazetteerPlace('Gilgit', 'Gilgit-Baltistan', 35.9208, 74.3080),
  _GazetteerPlace(
    'Muzaffarabad',
    'Azad Jammu and Kashmir',
    34.3700,
    73.4710,
  ),
  _GazetteerPlace('Larkana', 'Sindh', 27.5580, 68.2120),
  _GazetteerPlace('Sukkur', 'Sindh', 27.7052, 68.8574),
  _GazetteerPlace('Mardan', 'Khyber Pakhtunkhwa', 34.1983, 72.0408),
  _GazetteerPlace('Mingora', 'Khyber Pakhtunkhwa', 34.7717, 72.3607),
  _GazetteerPlace('Chitral', 'Khyber Pakhtunkhwa', 35.8519, 71.7864),
  _GazetteerPlace('Jhelum', 'Punjab', 32.9425, 73.7279),
  _GazetteerPlace('Gujrat', 'Punjab', 32.5731, 74.1005),
  _GazetteerPlace('Kasur', 'Punjab', 31.1156, 74.4467),
  _GazetteerPlace('Okara', 'Punjab', 30.8081, 73.4457),
  _GazetteerPlace('Sahiwal', 'Punjab', 30.6682, 73.1116),
  _GazetteerPlace('Rahim Yar Khan', 'Punjab', 28.4202, 70.2989),
  _GazetteerPlace('Dera Ghazi Khan', 'Punjab', 30.0567, 70.6343),
  _GazetteerPlace('Kohat', 'Khyber Pakhtunkhwa', 33.5869, 71.4427),
  _GazetteerPlace('Bannu', 'Khyber Pakhtunkhwa', 32.9854, 70.6024),
  _GazetteerPlace('Zhob', 'Balochistan', 31.3400, 69.4500),
  _GazetteerPlace('Turbat', 'Balochistan', 26.0044, 63.0537),
  _GazetteerPlace('Gwadar', 'Balochistan', 25.1264, 62.3225),
  _GazetteerPlace('Chaman', 'Balochistan', 30.9210, 66.4520),
  _GazetteerPlace('Nowshera', 'Khyber Pakhtunkhwa', 34.0109, 71.9850),
  _GazetteerPlace('Attock', 'Punjab', 33.7689, 72.3600),
  _GazetteerPlace('Chakwal', 'Punjab', 32.9334, 72.8574),
  _GazetteerPlace('Mandi Bahauddin', 'Punjab', 32.5876, 73.4909),
  _GazetteerPlace('Hafizabad', 'Punjab', 32.0695, 73.6856),
  _GazetteerPlace('Khanewal', 'Punjab', 30.2864, 71.9320),
  _GazetteerPlace('Lodhran', 'Punjab', 29.5406, 71.6336),
  _GazetteerPlace('Pakpattan', 'Punjab', 30.3411, 73.3870),
  _GazetteerPlace('Toba Tek Singh', 'Punjab', 30.9728, 72.4851),
  _GazetteerPlace('Jhang', 'Punjab', 31.2781, 72.3116),
  _GazetteerPlace('Narowal', 'Punjab', 32.1020, 74.8730),
  _GazetteerPlace('Dera Ismail Khan', 'Khyber Pakhtunkhwa', 31.8327, 70.9028),
];

/// Equirectangular distance in km — plenty accurate for "which town is
/// this tap near" over tens of km.
double _distanceKm(double lat1, double lon1, double lat2, double lon2) {
  const earthRadiusKm = 6371.0;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLon = (lon2 - lon1) * math.pi / 180;
  final meanLat = (lat1 + lat2) / 2 * math.pi / 180;
  final x = dLon * math.cos(meanLat);
  final y = dLat;
  return math.sqrt(x * x + y * y) * earthRadiusKm;
}

/// Shared nearest-gazetteer lookup: the closest place and its
/// distance in km. Returns (null, infinity) when the gazetteer is
/// empty (it never is — kept for safety).
(_GazetteerPlace?, double) _nearestGazetteerPlace(
  double lat,
  double lon,
) {
  _GazetteerPlace? nearest;
  var nearestKm = double.infinity;
  for (final place in _gazetteer) {
    final d = _distanceKm(lat, lon, place.lat, place.lon);
    if (d < nearestKm) {
      nearestKm = d;
      nearest = place;
    }
  }
  return (nearest, nearestKm);
}

/// Nearest gazetteer place for a tapped point, or null when nothing is
/// close: within 25 km the full name ("Gujranwala, Punjab, Pakistan"),
/// within 60 km "Near ..." (the full name prefixed with "Near").
/// Pure and unit-tested; instant, no network.
String? nearestPlaceName(double lat, double lon) {
  final (nearest, nearestKm) = _nearestGazetteerPlace(lat, lon);
  if (nearest == null) return null;
  if (nearestKm <= 25) return nearest.fullName;
  if (nearestKm <= 60) return 'Near ${nearest.fullName}';
  return null;
}

/// Nearest gazetteer city name for a GPS point, or null when nothing
/// is close: within 25 km just the city name ("Vehari"), within
/// 60 km "Near ..." ("Near Vehari"). Used after a GPS
/// current-location load, where WeatherAPI names the exact GPS point
/// ("Lot Number Two", "Chak Eighteen-Four R") instead of the city —
/// the header shows this city name instead. Pure and unit-tested.
String? nearestCityName(double lat, double lon) {
  final (nearest, nearestKm) = _nearestGazetteerPlace(lat, lon);
  if (nearest == null) return null;
  if (nearestKm <= 25) return nearest.name;
  if (nearestKm <= 60) return 'Near ${nearest.name}';
  return null;
}

/// Picks the display name out of an Esri reverse-geocode JSON payload.
///
/// Builds the full address from the `address` fields, skipping any
/// part that is missing: `City` + `Region` + `CntryName`
/// ("Faisalabad, Punjab, Pakistan"), city without region
/// ("Lahore, Pakistan" when the country is present), city alone when
/// neither region nor country is present, `PlaceName` (+ country when
/// present) when there is no city, then [fallback] (the coordinates
/// label the caller passes in, e.g. "Pinned location 31.71, 74.00").
/// When [fallback] is empty and the payload carries
/// `location.x`/`location.y`, the coordinates label is derived from
/// those.
String parseReverseGeocodeName(
  Map<String, dynamic> json, {
  String fallback = '',
}) {
  final address = json['address'];
  if (address is Map<String, dynamic>) {
    final city = _text(address['City']);
    final region = _text(address['Region']);
    final country = _text(address['CntryName']);
    if (city.isNotEmpty) {
      final parts = <String>[
        city,
        if (region.isNotEmpty) region,
        if (country.isNotEmpty) country,
      ];
      return parts.join(', ');
    }
    final place = _text(address['PlaceName']);
    if (place.isNotEmpty) {
      return country.isNotEmpty ? '$place, $country' : place;
    }
  }
  if (fallback.isNotEmpty) return fallback;
  final location = json['location'];
  if (location is Map<String, dynamic>) {
    final x = location['x'];
    final y = location['y'];
    if (x is num && y is num) {
      return pinnedLabel(y.toDouble(), x.toDouble());
    }
  }
  return fallback;
}

String _text(Object? value) {
  if (value is String) return value.trim();
  return '';
}

/// Reverse-geocodes [lat]/[lon] to a place name.
///
/// Returns the coordinates label (see [pinnedLabel]) when the request
/// fails, times out, or the response has no usable address — never
/// throws.
Future<String> fetchPlaceName({
  required double lat,
  required double lon,
  http.Client? client,
}) async {
  final fallback = pinnedLabel(lat, lon);
  final ownedClient = client == null;
  final httpClient = client ?? http.Client();
  try {
    final uri = Uri.https(
      'geocode.arcgis.com',
      '/arcgis/rest/services/World/GeocodeServer/reverseGeocode',
      {
        'location':
            '${lon.toStringAsFixed(6)},${lat.toStringAsFixed(6)}',
        'f': 'json',
      },
    );
    final response = await httpClient
        .get(uri)
        .timeout(const Duration(seconds: 5));
    if (response.statusCode != 200) return fallback;
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) return fallback;
    return parseReverseGeocodeName(decoded, fallback: fallback);
  } catch (_) {
    return fallback;
  } finally {
    if (ownedClient) httpClient.close();
  }
}
