import 'weather.dart';

/// A saved / recently-searched location row (shared by both DB backends).
class FavoriteLocation {
  final int? id;
  final String name;
  final String region;
  final String country;
  final double lat;
  final double lon;
  final bool isCurrent;
  final DateTime addedAt;

  const FavoriteLocation({
    this.id,
    required this.name,
    required this.region,
    required this.country,
    required this.lat,
    required this.lon,
    this.isCurrent = false,
    required this.addedAt,
  });

  factory FavoriteLocation.fromSearch(
    SearchResult s, {
    bool isCurrent = false,
  }) => FavoriteLocation(
    name: s.name,
    region: s.region,
    country: s.country,
    lat: s.lat,
    lon: s.lon,
    isCurrent: isCurrent,
    addedAt: DateTime.now(),
  );

  factory FavoriteLocation.fromMap(Map<String, dynamic> m) => FavoriteLocation(
    id: m['id'] as int?,
    name: m['name']?.toString() ?? '',
    region: m['region']?.toString() ?? '',
    country: m['country']?.toString() ?? '',
    lat: (m['lat'] as num?)?.toDouble() ?? 0,
    lon: (m['lon'] as num?)?.toDouble() ?? 0,
    isCurrent: (m['is_current'] as int? ?? 0) == 1,
    addedAt:
        DateTime.tryParse(m['added_at']?.toString() ?? '') ?? DateTime.now(),
  );

  Map<String, dynamic> toMap() => {
    'name': name,
    'region': region,
    'country': country,
    'lat': lat,
    'lon': lon,
    'is_current': isCurrent ? 1 : 0,
    'added_at': addedAt.toIso8601String(),
  };

  SearchResult toSearchResult() => SearchResult(
    name: name,
    region: region,
    country: country,
    lat: lat,
    lon: lon,
  );
}

class RecentLocation {
  final int? id;
  final String name;
  final String region;
  final String country;
  final double lat;
  final double lon;
  final DateTime searchedAt;

  const RecentLocation({
    this.id,
    required this.name,
    required this.region,
    required this.country,
    required this.lat,
    required this.lon,
    required this.searchedAt,
  });

  factory RecentLocation.fromSearch(SearchResult s) => RecentLocation(
    name: s.name,
    region: s.region,
    country: s.country,
    lat: s.lat,
    lon: s.lon,
    searchedAt: DateTime.now(),
  );

  factory RecentLocation.fromMap(Map<String, dynamic> m) => RecentLocation(
    id: m['id'] as int?,
    name: m['name']?.toString() ?? '',
    region: m['region']?.toString() ?? '',
    country: m['country']?.toString() ?? '',
    lat: (m['lat'] as num?)?.toDouble() ?? 0,
    lon: (m['lon'] as num?)?.toDouble() ?? 0,
    searchedAt:
        DateTime.tryParse(m['searched_at']?.toString() ?? '') ?? DateTime.now(),
  );

  Map<String, dynamic> toMap() => {
    'name': name,
    'region': region,
    'country': country,
    'lat': lat,
    'lon': lon,
    'searched_at': searchedAt.toIso8601String(),
  };

  SearchResult toSearchResult() => SearchResult(
    name: name,
    region: region,
    country: country,
    lat: lat,
    lon: lon,
  );
}
