import 'dart:io' as io;

import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../config.dart';
import '../models/saved_location.dart';
import '../models/weather.dart';

/// Real SQLite backend (Android / iOS / Linux / Windows / macOS).
///
/// Schema (version 1):
///   favorite_locations(id PK, name, region, country, lat, lon,
///     is_current, added_at)
///   recent_searches(id PK, name, region, country, lat, lon, searched_at)
///   settings(key PK, value)
///   weather_cache(location_key PK, response_json, fetched_at)
class DatabaseHelper {
  DatabaseHelper({String? dbPath}) : _dbPathOverride = dbPath;

  final String? _dbPathOverride;
  Database? _db;
  Future<Database>? _dbFuture;
  bool _ffiInitialised = false;

  // Cached future: concurrent callers (e.g. settings init + weather load
  // at startup) share one open instead of opening the same file twice.
  Future<Database> get _database => _dbFuture ??= _open();

  Future<Database> _open() async {
    if (!_ffiInitialised) {
      sqfliteFfiInit();
      _ffiInitialised = true;
    }
    final path = _dbPathOverride ?? await _defaultDbPath();
    await io.Directory(p.dirname(path)).create(recursive: true);
    _db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE favorite_locations(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL, region TEXT NOT NULL, country TEXT NOT NULL,
              lat REAL NOT NULL, lon REAL NOT NULL,
              is_current INTEGER NOT NULL DEFAULT 0,
              added_at TEXT NOT NULL)
          ''');
          await db.execute('''
            CREATE TABLE recent_searches(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL, region TEXT NOT NULL, country TEXT NOT NULL,
              lat REAL NOT NULL, lon REAL NOT NULL,
              searched_at TEXT NOT NULL)
          ''');
          await db.execute(
            'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
          await db.execute('''
            CREATE TABLE weather_cache(
              location_key TEXT PRIMARY KEY,
              response_json TEXT NOT NULL, fetched_at TEXT NOT NULL)
          ''');
        },
      ),
    );
    return _db!;
  }

  /// Default DB file. Desktop uses a pure-Dart path (the method-channel
  /// getDatabasesPath() never returns under flutter_test, which hung the
  /// app on its loading spinner); mobile keeps the platform databases dir.
  Future<String> _defaultDbPath() async {
    if (io.Platform.isLinux) {
      final home = io.Platform.environment['HOME'] ?? '.';
      return p.join(home, '.local', 'share', 'weather_app', 'weather_app.db');
    }
    if (io.Platform.isMacOS) {
      final home = io.Platform.environment['HOME'] ?? '.';
      return p.join(
        home,
        'Library',
        'Application Support',
        'weather_app',
        'weather_app.db',
      );
    }
    if (io.Platform.isWindows) {
      final local = io.Platform.environment['LOCALAPPDATA'] ?? '.';
      return p.join(local, 'weather_app', 'weather_app.db');
    }
    return p.join(
      await databaseFactoryFfi.getDatabasesPath(),
      'weather_app.db',
    );
  }

  Future<void> init() async {
    await _database;
  }

  // -- Favourites -----------------------------------------------------------
  Future<List<FavoriteLocation>> listFavorites() async {
    final db = await _database;
    final rows = await db.query('favorite_locations', orderBy: 'added_at DESC');
    return rows.map(FavoriteLocation.fromMap).toList();
  }

  Future<void> addFavorite(SearchResult loc, {bool isCurrent = false}) async {
    final db = await _database;
    await db.delete(
      'favorite_locations',
      where: 'name = ? AND lat = ? AND lon = ?',
      whereArgs: [loc.name, loc.lat, loc.lon],
    );
    await db.insert(
      'favorite_locations',
      FavoriteLocation.fromSearch(loc, isCurrent: isCurrent).toMap(),
    );
  }

  Future<void> removeFavorite(int id) async {
    final db = await _database;
    await db.delete('favorite_locations', where: 'id = ?', whereArgs: [id]);
  }

  Future<bool> isFavorite(double lat, double lon) async {
    final db = await _database;
    final rows = await db.query(
      'favorite_locations',
      where: 'lat = ? AND lon = ?',
      whereArgs: [lat, lon],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  // -- Recent searches (max 10, newest first) -------------------------------
  Future<List<RecentLocation>> listRecents() async {
    final db = await _database;
    final rows = await db.query(
      'recent_searches',
      orderBy: 'searched_at DESC',
      limit: 10,
    );
    return rows.map(RecentLocation.fromMap).toList();
  }

  Future<void> addRecent(SearchResult loc) async {
    final db = await _database;
    await db.delete(
      'recent_searches',
      where: 'name = ? AND lat = ? AND lon = ?',
      whereArgs: [loc.name, loc.lat, loc.lon],
    );
    await db.insert('recent_searches', RecentLocation.fromSearch(loc).toMap());
    // Trim to the 10 newest.
    await db.execute('''
      DELETE FROM recent_searches WHERE id NOT IN
      (SELECT id FROM recent_searches ORDER BY searched_at DESC LIMIT 10)
    ''');
  }

  Future<void> clearRecents() async {
    final db = await _database;
    await db.delete('recent_searches');
  }

  // -- Settings -------------------------------------------------------------
  Future<String?> getSetting(String key) async {
    final db = await _database;
    final rows = await db.query(
      'settings',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value']?.toString();
  }

  Future<void> setSetting(String key, String value) async {
    final db = await _database;
    await db.insert('settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // -- Weather cache (30-min TTL) -------------------------------------------
  Future<String?> getCache(String locationKey) async {
    final db = await _database;
    final rows = await db.query(
      'weather_cache',
      where: 'location_key = ?',
      whereArgs: [locationKey],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final fetchedAt = DateTime.tryParse(
      rows.first['fetched_at']?.toString() ?? '',
    );
    if (fetchedAt == null) return null;
    if (DateTime.now().difference(fetchedAt) > Config.cacheTtl) return null;
    return rows.first['response_json']?.toString();
  }

  Future<void> saveCache(String locationKey, String json) async {
    final db = await _database;
    await db.insert('weather_cache', {
      'location_key': locationKey,
      'response_json': json,
      'fetched_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Raw cache read ignoring TTL — used only by tests / diagnostics.
  Future<String?> getCacheRawForTest(String locationKey) async {
    final db = await _database;
    final rows = await db.query(
      'weather_cache',
      where: 'location_key = ?',
      whereArgs: [locationKey],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['response_json']?.toString();
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
    _dbFuture = null;
  }

  Future<void> deleteAllForTest() async {
    final db = await _database;
    await db.delete('favorite_locations');
    await db.delete('recent_searches');
    await db.delete('settings');
    await db.delete('weather_cache');
  }

  static String cacheKeyFor(double lat, double lon) =>
      '${lat.toStringAsFixed(4)},${lon.toStringAsFixed(4)}';
  static String cacheKeyForCity(String city) =>
      'city:${city.trim().toLowerCase()}';
}
