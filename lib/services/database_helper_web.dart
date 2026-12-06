import '../config.dart';
import '../models/saved_location.dart';
import '../models/weather.dart';

/// In-memory backend used ONLY on web (dart:ffi is unavailable there).
/// Same public API as database_helper_io.dart, so screens and services do
/// not need to know which backend is active. Data lives for the browser
/// session; on native platforms the real SQLite backend is used instead.
class DatabaseHelper {
  DatabaseHelper({String? dbPath});

  final List<FavoriteLocation> _favorites = [];
  final List<RecentLocation> _recents = [];
  final Map<String, String> _settings = {};
  final Map<String, ({String json, DateTime fetchedAt})> _cache = {};
  int _nextId = 1;

  Future<void> init() async {}

  Future<List<FavoriteLocation>> listFavorites() async =>
      List<FavoriteLocation>.from(_favorites)
        ..sort((a, b) => b.addedAt.compareTo(a.addedAt));

  Future<void> addFavorite(SearchResult loc, {bool isCurrent = false}) async {
    _favorites.removeWhere(
      (f) => f.name == loc.name && f.lat == loc.lat && f.lon == loc.lon,
    );
    _favorites.add(
      FavoriteLocation(
        id: _nextId++,
        name: loc.name,
        region: loc.region,
        country: loc.country,
        lat: loc.lat,
        lon: loc.lon,
        isCurrent: isCurrent,
        addedAt: DateTime.now(),
      ),
    );
  }

  Future<void> removeFavorite(int id) async {
    _favorites.removeWhere((f) => f.id == id);
  }

  Future<bool> isFavorite(double lat, double lon) async =>
      _favorites.any((f) => f.lat == lat && f.lon == lon);

  Future<List<RecentLocation>> listRecents() async {
    final list = List<RecentLocation>.from(_recents)
      ..sort((a, b) => b.searchedAt.compareTo(a.searchedAt));
    return list.take(10).toList();
  }

  Future<void> addRecent(SearchResult loc) async {
    _recents.removeWhere(
      (r) => r.name == loc.name && r.lat == loc.lat && r.lon == loc.lon,
    );
    _recents.add(
      RecentLocation(
        id: _nextId++,
        name: loc.name,
        region: loc.region,
        country: loc.country,
        lat: loc.lat,
        lon: loc.lon,
        searchedAt: DateTime.now(),
      ),
    );
    _recents.sort((a, b) => b.searchedAt.compareTo(a.searchedAt));
    if (_recents.length > 10) _recents.removeRange(10, _recents.length);
  }

  Future<void> clearRecents() async => _recents.clear();

  Future<String?> getSetting(String key) async => _settings[key];

  Future<void> setSetting(String key, String value) async {
    _settings[key] = value;
  }

  Future<String?> getCache(String locationKey) async {
    final entry = _cache[locationKey];
    if (entry == null) return null;
    if (DateTime.now().difference(entry.fetchedAt) > Config.cacheTtl) {
      return null;
    }
    return entry.json;
  }

  Future<void> saveCache(String locationKey, String json) async {
    _cache[locationKey] = (json: json, fetchedAt: DateTime.now());
  }

  Future<String?> getCacheRawForTest(String locationKey) async =>
      _cache[locationKey]?.json;

  Future<void> close() async {}

  Future<void> deleteAllForTest() async {
    _favorites.clear();
    _recents.clear();
    _settings.clear();
    _cache.clear();
  }

  static String cacheKeyFor(double lat, double lon) =>
      '${lat.toStringAsFixed(4)},${lon.toStringAsFixed(4)}';
  static String cacheKeyForCity(String city) =>
      'city:${city.trim().toLowerCase()}';
}
