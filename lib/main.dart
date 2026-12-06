import 'dart:async';

import 'package:flutter/material.dart';

import 'config.dart';
import 'models/weather.dart';
import 'screens/home_screen.dart';
import 'screens/map_screen.dart';
import 'screens/permission_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'services/database_helper.dart';
import 'services/location_service.dart';
import 'services/reverse_geocode.dart';
import 'services/weather_api.dart';
import 'services/weather_background.dart';
import 'services/weather_sound.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const WeatherApp());
}

/// v1.2.53: first-interaction audio unlock (Chrome autoplay policy).
///
/// Chrome blocks `HTMLAudioElement.play()` until the user has tapped
/// the page, so the Home 7-second preview — which fires on arrival,
/// before any tap — is silently swallowed and the app stays quiet
/// (the Map 5-second preview fires on Map open, already after a tap,
/// so it is not affected). The fix: on the FIRST pointer-down
/// anywhere in the app, start the preview for the screen currently
/// showing. A tiny pure helper so the once-only logic is unit-testable
/// without a real player (see test/audio_unlock_test.dart).
class AudioUnlock {
  bool _used = false;

  /// True once the unlock has fired.
  bool get used => _used;

  /// Runs [action] on the first call made while [soundEnabled] is
  /// true, and returns true. Returns false without doing anything
  /// when sound is off — and does NOT consume the unlock, so a later
  /// tap after the user turns sound on still fires it. Calls after
  /// a successful unlock also return false.
  bool tryUnlock({
    required bool soundEnabled,
    required void Function() action,
  }) {
    if (_used || !soundEnabled) return false;
    _used = true;
    action();
    return true;
  }
}

/// v1.2.57: auto-refresh guard — a pure function so the tick
/// decision is unit-testable without a real widget (same pattern as
/// [AudioUnlock] above). A tick may reload only once the app is
/// mounted, weather has loaded at least once (never on the permission
/// screen, where there is nothing to refresh yet), and no load is
/// already in flight.
bool shouldAutoRefresh({
  required bool mounted,
  required WeatherData? weather,
  required bool loading,
}) =>
    mounted && weather != null && !loading;

class WeatherApp extends StatefulWidget {
  const WeatherApp({
    super.key,
    this.refreshInterval = const Duration(minutes: 15),
  });

  /// v1.2.57: how often Home re-fetches the weather on its own, so
  /// the "Updated" time moves without a pull-to-refresh. A
  /// constructor parameter (not a hard-coded value) so widget tests
  /// can pass a short interval.
  final Duration refreshInterval;

  @override
  State<WeatherApp> createState() => _WeatherAppState();
}

class _WeatherAppState extends State<WeatherApp> {
  // v1.2.48: the Navigator lives INSIDE the MaterialApp this state
  // builds, so `Navigator.of(context)` from this state (whose context
  // is ABOVE the MaterialApp) finds no Navigator and throws —
  // which is why tapping the header globe / search / gear did
  // NOTHING on the user's machine (2026-12-03). All route pushes go
  // through this key instead.
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final DatabaseHelper _db = DatabaseHelper();
  late final WeatherApi _api = WeatherApi(db: _db);
  final LocationService _location = LocationService();
  // v1.2.26: looping weather ambience (rain / thunder / wind / birds).
  final WeatherSoundPlayer _soundPlayer = WeatherSoundPlayer();
  // v1.2.53: first-interaction audio unlock (see AudioUnlock above)
  // + whether the Map route is currently on top, so the first tap
  // replays the right preview (Home 7 s, Map 5 s).
  final AudioUnlock _audioUnlock = AudioUnlock();
  bool _isMapOpen = false;
  // v1.2.57: periodic auto-refresh — re-fetches the weather every
  // [WeatherApp.refreshInterval] so the "Updated" time moves on its
  // own. Cancelled in dispose.
  Timer? _autoRefreshTimer;

  bool _showPermission = true;
  bool _loading = false;
  WeatherData? _weather;
  bool _isDemo = true;
  bool _fromCache = false;
  String? _error;
  String _unit = 'celsius';
  bool _mobileData = true;
  bool _soundEffects = true;
  bool _isFavorite = false;
  SearchResult? _currentLocation;

  @override
  void initState() {
    super.initState();
    _initSettings();
    // v1.2.57: the "Updated" time never moved on its own — weather
    // was fetched only on launch, location/search picks and
    // pull-to-refresh. Re-run the exact same reload the
    // pull-to-refresh uses, guarded by shouldAutoRefresh (no reload
    // on the permission screen, never two loads at once).
    _autoRefreshTimer = Timer.periodic(widget.refreshInterval, (_) {
      if (!shouldAutoRefresh(
        mounted: mounted,
        weather: _weather,
        loading: _loading,
      )) {
        return;
      }
      unawaited(_loadWeather(
        lat: _currentLocation?.lat,
        lon: _currentLocation?.lon,
        city: _currentLocation == null ? 'Vehari' : null,
      ));
    });
  }

  Future<void> _initSettings() async {
    try {
      await _db.init();
      final unit = await _db.getSetting('temperature_unit');
      final mobile = await _db.getSetting('update_with_mobile_data');
      final sound = await _db.getSetting('sound_effects');
      if (!mounted) return;
      setState(() {
        if (unit != null) _unit = unit;
        if (mobile != null) _mobileData = mobile == 'true';
        if (sound != null) _soundEffects = sound == 'true';
      });
    } catch (_) {
      // Settings are optional — defaults above keep the app usable.
    }
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    _soundPlayer.dispose();
    super.dispose();
  }

  /// v1.2.27: Home arrival — the matching ambience plays for exactly
  /// 7 seconds, then fades out and stops. Every return to Home
  /// replays it. Only called once weather has loaded on Home — never
  /// before the user reaches the Home screen.
  Future<void> _playHomePreview() async {
    final w = _weather;
    if (!_soundEffects || w == null) {
      await _soundPlayer.stop();
      return;
    }
    await _soundPlayer.playForDuration(
      w.conditionText,
      WeatherSoundPlayer.homePreview,
    );
  }

  /// v1.2.41: Map opening — the matching ambience plays for exactly
  /// 5 seconds, then fades out over the last second and stops.
  /// Opening the Map again replays it; it never loops continuously
  /// any more (the old behaviour before v1.2.41).
  Future<void> _startMapSound() async {
    final w = _weather;
    if (!_soundEffects || w == null) {
      await _soundPlayer.stop();
      return;
    }
    await _soundPlayer.playForDuration(
      w.conditionText,
      WeatherSoundPlayer.mapPreview,
    );
  }

  /// v1.2.53: first pointer-down anywhere in the app. Chrome's
  /// autoplay policy blocks audio until the user has tapped the page,
  /// so the arrival previews fired before any tap are silently
  /// swallowed. The first tap replays the preview for the screen
  /// showing right now — Home 7 s, Map 5 s — from inside a real user
  /// gesture, so Chrome allows it. The Listener (see build) only
  /// observes (translucent): it never consumes or blocks the event,
  /// so navigation and taps work exactly as before. The unlock fires
  /// once per app run; a preview already playing is not restarted by
  /// it (the flag is the only trigger).
  void _onFirstPointerDown() {
    _audioUnlock.tryUnlock(
      soundEnabled: _soundEffects,
      action: () {
        if (_isMapOpen) {
          unawaited(_startMapSound());
        } else {
          unawaited(_playHomePreview());
        }
      },
    );
  }

  Future<void> _loadWeather({double? lat, double? lon, String? city}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await _api.fetchWeather(lat: lat, lon: lon, city: city);
    if (!mounted) return;
    // v1.2.55: GPS loads (lat+lon) — WeatherAPI names the exact GPS
    // point ("Lot Number Two"), so prefer the gazetteer city name
    // ("Vehari") when the point is near a known city. City-name
    // loads (no lat/lon) are untouched, and region/country stay
    // from the API.
    var data = result.data;
    if (lat != null && lon != null) {
      final cityName = nearestCityName(lat, lon);
      if (cityName != null) {
        data = data.copyWith(locationName: cityName);
      }
    }
    final fav = await _db
        .isFavorite(data.lat, data.lon)
        .catchError((_) => false);
    setState(() {
      _weather = data;
      _isDemo = result.isDemo;
      _fromCache = result.fromCache;
      _error = result.error;
      _loading = false;
      _isFavorite = fav;
      _currentLocation = SearchResult(
        name: data.locationName,
        region: data.region,
        country: data.country,
        lat: data.lat,
        lon: data.lon,
      );
    });
    // Weather loaded on Home — play the 7-second preview.
    await _playHomePreview();
  }

  Future<void> _onPermissionChoice({required bool requestLocation}) async {
    setState(() => _showPermission = false);
    if (requestLocation) {
      final granted = await _location.requestPermission();
      if (granted) {
        final pos = await _location.getCurrentPosition();
        if (pos != null) {
          await _loadWeather(lat: pos.latitude, lon: pos.longitude);
          return;
        }
      }
    }
    // Denied / unavailable / "Don't allow": Vehari by default, manual
    // search is always available from the home header.
    await _loadWeather(city: 'Vehari');
  }

  Future<void> _openSearch() async {
    // v1.2.48: push through the navigator key (see the field above)
    // — Navigator.of(context) has no Navigator above this state.
    final selected = await _navigatorKey.currentState!.push<SearchResult>(
      MaterialPageRoute(
        builder: (_) => SearchScreen(
          db: _db,
          api: _api,
          // v1.2.49: the Locations screen gets the location service
          // (locate button), the loaded weather (CURRENT LOCATION
          // row) and the unit (row temps).
          location: _location,
          currentWeather: _weather,
          unit: _unit,
        ),
      ),
    );
    if (selected != null) {
      await _loadWeather(lat: selected.lat, lon: selected.lon);
    } else {
      // Back on Home with no pick — replay the 7-second preview.
      await _playHomePreview();
    }
  }

  Future<void> _openMap() async {
    // v1.2.48: sound must NEVER gate navigation — the push starts
    // first, and the 5-second Map preview is fired off alongside it
    // (unawaited) so it still starts the moment the Map opens, while
    // a slow or failing audio call can no longer block the route.
    // The 350 ms gear-style delay does not apply here; the globe
    // opens the Map at once, as before.
    // v1.2.53: the Map is now open — the first-tap audio unlock (see
    // _onFirstPointerDown) replays the Map preview while it is.
    _isMapOpen = true;
    final pushed = _navigatorKey.currentState!.push<SearchResult>(
      MaterialPageRoute(
        builder: (_) => MapScreen(
          db: _db,
          api: _api,
          currentLat: _currentLocation?.lat,
          currentLon: _currentLocation?.lon,
          unit: _unit,
          // The weather currently on Home — the Map page background is
          // the same dynamic photo as Home's (v1.2.7).
          weather: _weather,
        ),
      ),
    );
    unawaited(_startMapSound());
    final selected = await pushed;
    // The Map route popped — the first-tap unlock goes back to the
    // Home preview from here on.
    _isMapOpen = false;
    if (selected != null) {
      await _loadWeather(lat: selected.lat, lon: selected.lon);
    } else {
      // Back on Home — replay the 7-second preview.
      await _playHomePreview();
    }
  }

  Future<void> _openSettings() async {
    // v1.2.45: Settings shows the SAME background as Home — the
    // current dynamic photo, computed here with the same
    // `backgroundFor` call Home's _DynamicBackground makes (null
    // while Home has no weather yet, like Home's null case).
    final w = _weather;
    final background = w == null
        ? null
        : backgroundFor(
            tempC: w.tempC,
            conditionText: w.conditionText,
            now: DateTime.now(),
            sunrise: w.sunrise,
            sunset: w.sunset,
          );
    // v1.2.48: push through the navigator key (see the field above)
    // — Navigator.of(context) has no Navigator above this state.
    await _navigatorKey.currentState!.push<void>(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          temperatureUnit: _unit,
          updateWithMobileData: _mobileData,
          soundEffects: _soundEffects,
          background: background,
          onTemperatureUnitChanged: (v) async {
            await _db.setSetting('temperature_unit', v);
            if (mounted) setState(() => _unit = v);
          },
          onMobileDataChanged: (v) async {
            await _db.setSetting('update_with_mobile_data', v.toString());
            if (mounted) setState(() => _mobileData = v);
          },
          onSoundEffectsChanged: (v) async {
            await _db.setSetting('sound_effects', v.toString());
            if (mounted) setState(() => _soundEffects = v);
            // Toggle flipped — stop at once, or play the 7 s preview
            // so the user hears it works. Returning to Home replays it.
            if (v) {
              await _playHomePreview();
            } else {
              await _soundPlayer.stop();
            }
          },
        ),
      ),
    );
    // Back on Home — replay the 7-second preview.
    await _playHomePreview();
  }

  Future<void> _toggleFavorite() async {
    final loc = _currentLocation;
    if (loc == null) return;
    if (_isFavorite) {
      final favs = await _db.listFavorites();
      for (final f in favs) {
        if (f.lat == loc.lat && f.lon == loc.lon && f.id != null) {
          await _db.removeFavorite(f.id!);
        }
      }
    } else {
      await _db.addFavorite(loc);
    }
    if (!mounted) return;
    setState(() => _isFavorite = !_isFavorite);
  }

  @override
  Widget build(BuildContext context) {
    // v1.2.53: first-interaction audio unlock (Chrome autoplay
    // policy — see _onFirstPointerDown). The Listener wraps the
    // whole MaterialApp, not just the Home screen: a Listener around
    // only the home route would never see taps while the opaque Map
    // route is on top, which would make the Map branch of the unlock
    // dead code. `translucent` only observes — it never consumes or
    // blocks the pointer event, so every tap, scroll and navigation
    // works exactly as before.
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _onFirstPointerDown(),
      child: MaterialApp(
        title: Config.appName,
        debugShowCheckedModeBanner: false,
        // v1.2.48: the key the header navigation pushes through (the
        // state that owns the open-methods sits ABOVE this MaterialApp,
        // so Navigator.of(context) there finds nothing).
        navigatorKey: _navigatorKey,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF38E1FF),
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
          // v1.2.48: Plus Jakarta Sans everywhere — the screenshot
          // app's font (bundled in pubspec.yaml). Every screen inherits
          // this default; no TextStyle in the app sets its own family.
          fontFamily: 'Plus Jakarta Sans',
        ),
        home: _showPermission
            ? PermissionScreen(
                onWhileUsing: () => _onPermissionChoice(requestLocation: true),
                onOnlyThisTime: () =>
                    _onPermissionChoice(requestLocation: true),
                onDontAllow: () => _onPermissionChoice(requestLocation: false),
              )
            : HomeScreen(
                weather: _weather,
                isDemo: _isDemo,
                fromCache: _fromCache,
                isLoading: _loading,
                error: _error,
                unit: _unit,
                isFavorite: _isFavorite,
                onRefresh: () => _loadWeather(
                  lat: _currentLocation?.lat,
                  lon: _currentLocation?.lon,
                  city: _currentLocation == null ? 'Vehari' : null,
                ),
                onOpenSearch: _openSearch,
                onOpenSettings: _openSettings,
                onToggleFavorite: _toggleFavorite,
                onOpenMap: _openMap,
              ),
      ),
    );
  }
}
