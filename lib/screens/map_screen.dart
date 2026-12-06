import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../config.dart';
import '../models/saved_location.dart';
import '../models/weather.dart';
import '../services/database_helper.dart';
import '../services/map_query.dart';
import '../services/reverse_geocode.dart';
import '../services/sample_data.dart';
import '../services/weather_api.dart';
import '../services/weather_background.dart';
import '../theme/app_theme.dart';
import '../widgets/animated_icon.dart';
import '../widgets/ken_burns.dart';
import '../widgets/moon_phase_widget.dart';

/// Picks the Map page background for [weather] — the exact same photo
/// the home page shows for the same temperature/condition, so the two
/// pages always match. Returns null when there is no weather yet, in
/// which case the Aurora gradient shows.
///
/// v1.2.27: [now] is the moment to judge day/night by — when it is
/// given, the night photo is picked at night, like Home. Without it
/// the day photo is picked (keeps existing tests deterministic).
WeatherBackground? mapBackgroundFor(WeatherData? weather, {DateTime? now}) {
  if (weather == null) return null;
  return backgroundFor(
    tempC: weather.tempC,
    conditionText: weather.conditionText,
    now: now,
    sunrise: weather.sunrise,
    sunset: weather.sunset,
  );
}

/// Clamps a zoom change to the [3, 18] range used by the Map screen's
/// + / − buttons (v1.2.42). Pure, so the zoom math is unit-testable.
double clampedZoom(double current, double delta) {
  final next = current + delta;
  if (next < 3.0) return 3.0;
  if (next > 18.0) return 18.0;
  return next;
}

/// Esri World Street Map screen (v1.2.3) — free, no API key, no billing.
///
/// Map tiles come from server.arcgisonline.com (Esri World Street Map);
/// weather data still comes only from WeatherAPI.com. The map is for
/// picking / viewing locations:
///  - cyan pin = current location (when permission was granted)
///  - amber pins = saved favourite locations (tap one → its weather on Home)
///  - tap anywhere → drop a pin and see that point's weather in a sheet
///    ("View details" closes the map and shows it on Home)
///  - search field at the top reuses the existing city search and moves
///    the map to the picked city.
///
/// Background (v1.2.7): the screen sits on the same dynamic photo as
/// the home page — [weather] is the weather currently shown on Home, so
/// whenever Home's photo changes, the Map page's photo changes the same
/// way. The Esri map itself stays fully interactive inside a rounded
/// 28px card on top of the photo.
class MapScreen extends StatefulWidget {
  final DatabaseHelper db;
  final WeatherApi api;
  final double? currentLat;
  final double? currentLon;
  final String unit;

  /// The weather currently shown on Home — drives the page background.
  final WeatherData? weather;

  const MapScreen({
    super.key,
    required this.db,
    required this.api,
    this.currentLat,
    this.currentLon,
    this.unit = 'celsius',
    this.weather,
  });

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  static const _vehari = LatLng(30.045, 72.353);

  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();

  // v1.2.52: search-to-x morph on the map search box, the same
  // behaviour as the Locations page (v1.2.44) — focused morphs the
  // magnifier into an X, unfocused morphs it back; tapping the X
  // clears the text and unfocuses; the gentle bob keeps running
  // underneath. The morph never loops on its own.
  final _searchFocusNode = FocusNode();
  final _searchIconKey = GlobalKey<AnimatedAppIconState>();
  bool _searchActive = false;

  List<FavoriteLocation> _favorites = [];
  List<SearchResult> _searchResults = [];
  bool _searching = false;
  LatLng? _pinned;

  /// Instant label for the pinned marker — the gazetteer name when the
  /// tap is near a listed place, "Here" otherwise. Never waits on the
  /// network, so the pin is named the moment it drops.
  String? _pinnedLabel;

  // v1.2.27: re-check day/night every 5 minutes so the page background
  // switches at sunset/sunrise by itself, like Home. Cancelled in
  // dispose (a pending timer fails widget tests).
  Timer? _dayNightTimer;

  // v1.2.42: animated header back icon (chevron-left) — plays once on
  // tap, then goes back after ~350 ms, the same pattern as the Home
  // settings gear (v1.2.21). A second tap while the delay is pending
  // is ignored.
  final _backIconKey = GlobalKey<AnimatedAppIconState>();
  bool _backPending = false;

  // v1.2.42: animated + / − zoom buttons (plus-circle / minus) —
  // each plays once on tap while zooming one level.
  final _plusIconKey = GlobalKey<AnimatedAppIconState>();
  final _minusIconKey = GlobalKey<AnimatedAppIconState>();

  LatLng get _initialCenter => widget.currentLat != null
      ? LatLng(widget.currentLat!, widget.currentLon!)
      : _vehari;

  @override
  void initState() {
    super.initState();
    _searchFocusNode.addListener(_onSearchFocusChanged);
    _loadFavorites();
    _dayNightTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _loadFavorites() async {
    try {
      final favs = await widget.db.listFavorites();
      if (mounted) setState(() => _favorites = favs);
    } catch (_) {
      // Favourites are optional — the map works without them.
    }
  }

  /// Demo temp + condition for a favourite chip, or null. Only in
  /// demo mode (no API key) — in live mode a static demo temp would
  /// be stale, so live chips show just the name (v1.2.49: "no temp
  /// rather than a wrong one").
  ({double tempC, String condition})? _demoChipInfo(String name) =>
      Config.hasApiKey ? null : SampleData.demoCity(name);

  /// Favourite chips (v1.2.49: the sidebar's `.map-chips`) — the
  /// current place first (its temp + condition come from the
  /// actually-loaded weather), then the favourites. A favourite that
  /// IS the current place is not listed twice.
  List<({SearchResult result, double? tempC, String? condition})> get _chips {
    final chips = <({SearchResult result, double? tempC, String? condition})>[];
    final w = widget.weather;
    if (w != null) {
      chips.add((
        result: SearchResult(
          name: w.locationName,
          region: w.region,
          country: w.country,
          lat: w.lat,
          lon: w.lon,
        ),
        tempC: w.tempC,
        condition: w.conditionText,
      ));
    }
    for (final fav in _favorites) {
      if (w != null && fav.lat == w.lat && fav.lon == w.lon) continue;
      final demo = _demoChipInfo(fav.name);
      chips.add((
        result: fav.toSearchResult(),
        tempC: demo?.tempC,
        condition: demo?.condition,
      ));
    }
    return chips;
  }

  @override
  void dispose() {
    _dayNightTimer?.cancel();
    _searchFocusNode.removeListener(_onSearchFocusChanged);
    _searchFocusNode.dispose();
    _mapController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// Focus change → morph (v1.2.52, Locations pattern v1.2.44).
  void _onSearchFocusChanged() {
    final focused = _searchFocusNode.hasFocus;
    if (focused == _searchActive) return;
    setState(() => _searchActive = focused);
    final state = _searchIconKey.currentState;
    if (focused) {
      state?.playForward();
    } else {
      state?.playReverse();
    }
  }

  /// Tapping the search icon: while the field is active the icon is
  /// an X — clear the text AND unfocus the field, so the reverse
  /// morph plays and the keyboard closes (v1.2.44). While inactive
  /// the icon is a magnifier — tapping it focuses the field.
  void _onSearchIconTap() {
    if (_searchFocusNode.hasFocus) {
      _searchController.clear();
      _onSearchChanged('');
      FocusScope.of(context).unfocus();
    } else {
      _searchFocusNode.requestFocus();
    }
  }

  /// Zooms the map one level in ([delta] = +1) or out (−1), clamped
  /// to [3, 18] by [clampedZoom] so the tiles stay sensible.
  void _zoomBy(double delta) {
    final zoom = clampedZoom(_mapController.camera.zoom, delta);
    _mapController.move(_mapController.camera.center, zoom);
  }

  Future<void> _onSearchChanged(String query) async {
    if (query.trim().length < 2) {
      if (_searchResults.isNotEmpty || _searching) {
        setState(() {
          _searchResults = [];
          _searching = false;
        });
      }
      return;
    }
    setState(() => _searching = true);
    final results = await widget.api.searchCities(query);
    if (!mounted) return;
    setState(() {
      _searchResults = results;
      _searching = false;
    });
  }

  void _onPickSearchResult(SearchResult result) {
    final point = LatLng(result.lat, result.lon);
    _mapController.move(point, 12);
    _searchController.clear();
    setState(() => _searchResults = []);
    FocusScope.of(context).unfocus();
  }

  void _onMapTap(TapPosition _, LatLng point) {
    setState(() {
      _pinned = point;
      _pinnedLabel =
          nearestPlaceName(point.latitude, point.longitude) ?? 'Here';
    });
    _showSheet(point.latitude, point.longitude);
  }

  /// True when [lat]/[lon] is the currently-loaded place — used to
  /// dedupe the favourite markers (the sidebar shows ONE pin per
  /// city: the current place's bubble, not a second favourite bubble
  /// on top of it) and to pick the current bubble's dot colour.
  bool _isCurrentPlace(double lat, double lon) =>
      (widget.currentLat != null &&
          lat == widget.currentLat &&
          lon == widget.currentLon) ||
      (widget.weather != null &&
          lat == widget.weather!.lat &&
          lon == widget.weather!.lon);

  /// Opens the pinned-weather sheet for [lat]/[lon] — used by a map
  /// tap (which also drops the pin) and by tapping the current-place
  /// bubble (the sidebar opens its sheet when a city pin is tapped).
  void _showSheet(double lat, double lon) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _PinnedWeatherSheet(
        api: widget.api,
        lat: lat,
        lon: lon,
        unit: widget.unit,
        onViewDetails: () {
          Navigator.of(sheetContext).pop();
          Navigator.of(context).pop<SearchResult>(
            SearchResult(
              name: pinnedLabel(lat, lon),
              region: '',
              country: '',
              lat: lat,
              lon: lon,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // v1.2.51: pin BUBBLES, not bare icons — the sidebar's `.wx-pin`
    // `.pin-bubble`: a dark navy pill (cyan 0.55 border) with a 9px
    // dot, the place name (12.5 w800) and the temp (12.5 w600
    // #bfefff), tail pointing down at the exact spot. The current
    // place + favourites get bubbles (the old crosshair / amber
    // map-pin glyphs are gone); the tapped point's bubble is cyan
    // with dark text (`.wx-pin.tap`). Only ONE bubble per place —
    // a favourite that IS the current place is not drawn twice.
    final markers = <Marker>[
      if (widget.currentLat != null)
        Marker(
          point: LatLng(widget.currentLat!, widget.currentLon!),
          width: 260,
          height: 40,
          alignment: Alignment.bottomCenter,
          child: _PinBubble(
            name: widget.weather?.locationName ?? 'Current location',
            tempC: widget.weather?.tempC,
            unit: widget.unit,
            isFavorite: _favorites.any(
              (f) => f.lat == widget.currentLat && f.lon == widget.currentLon,
            ),
            onTap: () => _showSheet(widget.currentLat!, widget.currentLon!),
          ),
        ),
      for (final fav in _favorites)
        if (!_isCurrentPlace(fav.lat, fav.lon))
          Marker(
            point: LatLng(fav.lat, fav.lon),
            width: 260,
            height: 40,
            alignment: Alignment.bottomCenter,
            child: _PinBubble(
              name: fav.name,
              // Demo temp only (v1.2.49: no temp rather than a wrong
              // one in live mode).
              tempC: _demoChipInfo(fav.name)?.tempC,
              unit: widget.unit,
              isFavorite: true,
              onTap: () =>
                  Navigator.of(context).pop<SearchResult>(fav.toSearchResult()),
            ),
          ),
      if (_pinned != null)
        Marker(
          point: _pinned!,
          width: 260,
          height: 40,
          alignment: Alignment.bottomCenter,
          child: _PinBubble(
            name: _pinnedLabel ?? 'Here',
            // Demo temp for a known place only — the sheet fetches
            // the live temp for the tapped point.
            tempC: Config.hasApiKey
                ? null
                : SampleData.demoCity(_pinnedLabel ?? '')?.tempC,
            unit: widget.unit,
            isTap: true,
          ),
        ),
    ];

    // Same dynamic background photo as the home page for the current
    // weather (v1.2.7) — when Home's photo changes, this page's photo
    // changes the same way. Aurora gradient when there is no weather
    // yet, or the photo fails to load (offline).
    // v1.2.27: judged at the current time, so the night photo shows
    // at night, and the 5-minute timer above flips it at sunset.
    final bg = mapBackgroundFor(widget.weather, now: DateTime.now());
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 800),
              child: bg == null
                  ? const AuroraBackground(
                      key: ValueKey('aurora'),
                      child: SizedBox.expand(),
                    )
                  // v1.2.26: same slow Ken Burns zoom as Home.
                  : KenBurns(
                      key: ValueKey(bg.imageUrl),
                      child: Image.network(
                        bg.imageUrl,
                        width: double.infinity,
                        height: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            const AuroraBackground(child: SizedBox.expand()),
                      ),
                    ),
            ),
          ),
          // Dark scrim (v1.2.47): the sidebar's `.map-bg-scrim` —
          // rgba(10, 12, 38) 46% / 30% / 52% (same values as Home).
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.38, 1.0],
                  colors: [
                    const Color(0xFF0A0C26).withValues(alpha: 0.46),
                    const Color(0xFF0A0C26).withValues(alpha: 0.30),
                    const Color(0xFF0A0C26).withValues(alpha: 0.52),
                  ],
                ),
              ),
            ),
          ),
          // v1.2.47: no aurora blobs over the photo (see Home).
          // v1.2.35: MoonPhase (the user's own moon photo, real phase)
          // in the header strip at top-right, fixed position,
          // night-only as before — no illumination text here.
          // v1.2.47: 81px (was 78) — the sidebar's `#mapMoon`.
          if (bg != null && bg.isNight && widget.weather != null)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 10,
              right: 16,
              child: MoonPhase(phase: widget.weather!.moonPhase, size: 81),
            ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // v1.2.49: "Map" title + subtitle — the
                // sidebar's `.map-head` (h1 23px weight
                // 800, letter-spacing -0.3; `.map-sub`
                // 12.5px weight 600 ink-dim). The search
                // bar moved below the chips; the header
                // row is back button + title now.
                // v1.2.51: header padding-top 20 (was 12)
                // — the sidebar's `.map-head` padding is
                // 20px 20px 12px.
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: Row(
                    children: [
                      // v1.2.51: the back pill is the sidebar's
                      // `.map-head .back-btn` — 44px (was 48),
                      // rgba(15, 18, 38, 0.6) (was darkCard 0.92)
                      // with a 14px backdrop blur. Pixel-measured
                      // against the screenshot: the pill reads as a
                      // dark navy circle, NOT light — the 0.6 alpha
                      // over the dark photo is what makes it dark.
                      ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: BackdropFilter(
                          filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFF0F1226,
                              ).withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.25),
                              ),
                            ),
                            // Animated chevron-left (was the static
                            // arrow_back). Plays once on tap, then goes back
                            // after ~350 ms — the same pattern as the Home
                            // settings gear (v1.2.21). If the icon has not
                            // loaded yet, go back straight away. A second
                            // tap while the delay is pending is ignored.
                            child: Tooltip(
                              message: 'Back',
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  if (_backPending) return;
                                  final state = _backIconKey.currentState;
                                  if (state != null && state.isLoaded) {
                                    _backPending = true;
                                    state.playOnce();
                                    // Capture the navigator before the
                                    // async gap (use_build_context_synchronously).
                                    final navigator = Navigator.of(context);
                                    Future.delayed(
                                      const Duration(milliseconds: 350),
                                      () {
                                        if (!mounted) return;
                                        _backPending = false;
                                        navigator.pop();
                                      },
                                    );
                                  } else {
                                    Navigator.of(context).pop();
                                  }
                                },
                                child: Center(
                                  child: AnimatedAppIcon(
                                    key: _backIconKey,
                                    asset:
                                        'assets/animations/chevron-left.json',
                                    // v1.2.47: 26px (was 24) — the sidebar's
                                    // `.map-head .back-btn .ua-icon`.
                                    size: 26,
                                    color: Colors.white,
                                    repeat: false,
                                    autoStart: false,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            Text(
                              'Map',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 23,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                            ),
                            SizedBox(height: 3),
                            Text(
                              'Esri World Street Map · free, no API key',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Color(0xC7FFFFFF),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // v1.2.49: favourite chips — the sidebar's
                // `.map-chips` (current place + favourites,
                // horizontal scroll, `.map-chip` pills).
                // Tapping a chip loads that place's
                // weather, like tapping a favourite pin.
                if (_chips.isNotEmpty)
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _chips.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, i) {
                        final chip = _chips[i];
                        return _MapChip(
                          result: chip.result,
                          tempC: chip.tempC,
                          condition: chip.condition,
                          unit: widget.unit,
                          onTap: () => Navigator.of(
                            context,
                          ).pop<SearchResult>(chip.result),
                        );
                      },
                    ),
                  ),
                if (_chips.isNotEmpty) const SizedBox(height: 12),
                // v1.2.52: the map search is the Locations search box
                // now — the same glass pill (50px, radius 999, 18px
                // blur, white 0.12 fill, white 0.25 border, cyan 2px
                // border on focus), the same "Search city" hint and
                // the search-to-x morph icon on the LEFT (was a dark
                // navy box with a static search icon on the right).
                // Position on the Map screen is unchanged.
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: BackdropFilter(
                      filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                      child: SizedBox(
                        height: 50,
                        child: TextField(
                          controller: _searchController,
                          focusNode: _searchFocusNode,
                          onChanged: _onSearchChanged,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Search city',
                            hintStyle: TextStyle(
                              color: Colors.white.withValues(alpha: 0.65),
                            ),
                            prefixIcon: BobbingIcon(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: _onSearchIconTap,
                                child: AnimatedAppIcon(
                                  key: _searchIconKey,
                                  asset:
                                      'assets/animations/search-to-x.json',
                                  size: 28,
                                  color: AuroraColors.cyan,
                                  repeat: false,
                                  autoStart: false,
                                ),
                              ),
                            ),
                            suffixIcon: _searching
                                ? const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  )
                                : null,
                            filled: true,
                            fillColor: Colors.white.withValues(alpha: 0.12),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(999),
                              borderSide: BorderSide(
                                color: Colors.white.withValues(alpha: 0.25),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(999),
                              borderSide: BorderSide(
                                color: Colors.white.withValues(alpha: 0.25),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(999),
                              borderSide: const BorderSide(
                                color: AuroraColors.cyan,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (_searchResults.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
                      margin: const EdgeInsets.only(top: 8),
                      decoration: BoxDecoration(
                        color: AuroraColors.darkCard.withValues(alpha: 0.95),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AuroraColors.cyan.withValues(alpha: 0.3),
                        ),
                      ),
                      constraints: const BoxConstraints(maxHeight: 240),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: _searchResults.length,
                        itemBuilder: (context, i) {
                          final r = _searchResults[i];
                          return ListTile(
                            // v1.2.9: animated map-pin (was location_on).
                            leading: const AnimatedAppIcon(
                              asset: 'assets/animations/map-pin.json',
                              size: 24,
                              color: AuroraColors.cyan,
                              repeat: false,
                            ),
                            title: Text(
                              r.displayName,
                              style: const TextStyle(color: Colors.white),
                            ),
                            subtitle: Text(
                              r.country,
                              style: const TextStyle(color: Colors.white54),
                            ),
                            onTap: () => _onPickSearchResult(r),
                          );
                        },
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                // The Esri map itself, fully interactive
                // (pan / zoom / tap), inside a rounded
                // 28px card — the sidebar's `.map-wrap`.
                // v1.2.51: the card carries the sidebar's
                // 1px white 0.22 border and 0 14px 34px
                // black 0.35 shadow (was borderless), and
                // its bottom padding is 0 (was 12) — the
                // attribution footer below provides the gap.
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.35),
                            offset: const Offset(0, 14),
                            blurRadius: 34,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(28),
                        child: Stack(
                          children: [
                            FlutterMap(
                              mapController: _mapController,
                              options: MapOptions(
                                initialCenter: _initialCenter,
                                initialZoom: 10,
                                onTap: _onMapTap,
                              ),
                              children: [
                                TileLayer(
                                  urlTemplate:
                                      'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
                                ),
                                MarkerLayer(markers: markers),
                                RichAttributionWidget(
                                  // v1.2.8: the credit is NOT always visible any more —
                                  // only a small "i" glyph sits in the
                                  // bottom-right corner. Tapping it opens a popup with
                                  // the Esri / OpenStreetMap credit; tapping the map
                                  // anywhere else closes it again (flutter_map closes
                                  // the popup on any map interaction). The credit itself
                                  // is still shown — Esri/OpenStreetMap require it.
                                  // v1.2.51: the "i" is the sidebar's
                                  // `.map-credit-btn` — a dark navy (#14213d)
                                  // serif italic "i" (15px weight 700) with a
                                  // soft white halo, 28px (was a white
                                  // info_outlined icon with a dark shadow).
                                  // The popup matches `.map-credit-pop`
                                  // (radius 12, 11.5px text, © in the text).
                                  showFlutterMapAttribution: false,
                                  permanentHeight: 28,
                                  popupBackgroundColor: AuroraColors.darkBg
                                      .withValues(alpha: 0.94),
                                  popupBorderRadius: BorderRadius.circular(12),
                                  attributions: const [
                                    TextSourceAttribution(
                                      'Esri, HERE, Garmin, © OpenStreetMap contributors',
                                      textStyle: TextStyle(
                                        color: Colors.white,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                  openButton: (context, open) =>
                                      _AttributionInfoButton(
                                        tooltip: 'Map attribution',
                                        onPressed: open,
                                      ),
                                  closeButton: (context, close) =>
                                      _AttributionInfoButton(
                                        tooltip: 'Close attribution',
                                        onPressed: close,
                                      ),
                                ),
                              ],
                            ),
                            // v1.2.42: animated + / − zoom
                            // buttons, top-left over the map
                            // (same spot as the sidebar's
                            // Leaflet zoom control).
                            // v1.2.51: the pill is the sidebar's
                            // `.leaflet-bar` — rgba(15, 18, 38, 0.6)
                            // (was darkCard 0.92) with a 14px backdrop
                            // blur, radius 999 (was 22). Pixel-measured
                            // against the screenshot: over the cream
                            // Esri tiles the 0.6 dark navy composites
                            // to (106, 107, 110) — the "light grey" the
                            // pill looks in the screenshot — while the
                            // glyphs are WHITE (no dark pixels anywhere
                            // in the pill). So the glyphs stay white;
                            // only the alpha was wrong. Buttons are
                            // 30px (was 44) — Leaflet's own size.
                            Positioned(
                              top: 12,
                              left: 12,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: BackdropFilter(
                                  filter: ui.ImageFilter.blur(
                                    sigmaX: 14,
                                    sigmaY: 14,
                                  ),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: const Color(
                                        0xFF0F1226,
                                      ).withValues(alpha: 0.6),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.25,
                                        ),
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _ZoomButton(
                                          iconKey: _plusIconKey,
                                          asset:
                                              'assets/animations/plus-circle.json',
                                          tooltip: 'Zoom in',
                                          onPressed: () {
                                            _plusIconKey.currentState
                                                ?.playOnce();
                                            _zoomBy(1);
                                          },
                                        ),
                                        Container(
                                          width: 30,
                                          height: 1,
                                          color: Colors.white.withValues(
                                            alpha: 0.28,
                                          ),
                                        ),
                                        _ZoomButton(
                                          iconKey: _minusIconKey,
                                          asset: 'assets/animations/minus.json',
                                          tooltip: 'Zoom out',
                                          onPressed: () {
                                            _minusIconKey.currentState
                                                ?.playOnce();
                                            _zoomBy(-1);
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            // v1.2.47: the "Tap anywhere on
                            // the map to see its weather"
                            // hint pill (the sidebar's
                            // `.map-hint`), 12px above the
                            // bottom of the map card.
                            Positioned(
                              bottom: 12,
                              left: 12,
                              right: 12,
                              child: IgnorePointer(
                                child: Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(
                                        0xFF0F1226,
                                      ).withValues(alpha: 0.88),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: AuroraColors.cyan.withValues(
                                          alpha: 0.4,
                                        ),
                                      ),
                                    ),
                                    child: const Text(
                                      'Tap anywhere on the map to see its weather',
                                      style: TextStyle(
                                        color: Color(0xFFEEF4FF),
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        height: 1.4,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // v1.2.51: the visible attribution footer BELOW
                // the map card — the sidebar's `.map-credit`
                // (11px ink-faint, centred, padding 9px 16px
                // 12px): "Esri, HERE, Garmin, OpenStreetMap
                // contributors · Weather shown here is demo data".
                // The "i" button and its popup stay as well; this
                // line is always visible, like the sidebar. The
                // demo-data suffix shows only in demo mode — in
                // live mode it would be a false claim.
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 9, 16, 12),
                  child: Center(
                    child: Text.rich(
                      TextSpan(
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.55),
                          fontSize: 11,
                        ),
                        children: [
                          const TextSpan(text: 'Esri, HERE, Garmin, '),
                          TextSpan(
                            text: 'OpenStreetMap contributors',
                            style: TextStyle(
                              color: AuroraColors.cyan.withValues(alpha: 0.85),
                            ),
                          ),
                          if (!Config.hasApiKey)
                            const TextSpan(
                              text: ' · Weather shown here is demo data',
                            ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet for a tapped map point: fetches that point's weather
/// (q="lat,lon") and shows it. In demo mode (no key) the sample weather
/// is shown labelled with the tapped coordinates.
class _PinnedWeatherSheet extends StatefulWidget {
  final WeatherApi api;
  final double lat;
  final double lon;
  final String unit;
  final VoidCallback onViewDetails;

  const _PinnedWeatherSheet({
    required this.api,
    required this.lat,
    required this.lon,
    required this.unit,
    required this.onViewDetails,
  });

  @override
  State<_PinnedWeatherSheet> createState() => _PinnedWeatherSheetState();
}

class _PinnedWeatherSheetState extends State<_PinnedWeatherSheet> {
  WeatherResult? _result;
  bool _loading = true;
  String? _placeName;
  bool _nameLoading = true;

  // v1.2.27: re-check day/night every 5 minutes so the sheet
  // background flips at sunset/sunrise while it stays open.
  Timer? _dayNightTimer;

  @override
  void initState() {
    super.initState();
    _fetch();
    _fetchName();
    _dayNightTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _dayNightTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetch() async {
    final result = await widget.api.fetchWeather(
      lat: widget.lat,
      lon: widget.lon,
    );
    if (mounted) {
      setState(() {
        _result = result;
        _loading = false;
      });
    }
  }

  /// Resolves the sheet title, in order:
  ///   1. local gazetteer — an exact place name within 25 km shows
  ///      instantly, no network wait;
  ///   2. Esri reverse-geocode (free, no key) for unlisted places;
  ///   3. "Near X" when the tap is 25–60 km from a listed place;
  ///   4. the coordinates label, shown ONCE as the title (the subtitle
  ///      coordinates line is hidden then — never coordinates twice).
  Future<void> _fetchName() async {
    final local = nearestPlaceName(widget.lat, widget.lon);
    final exact = local != null && !local.startsWith('Near ') ? local : null;
    if (exact != null) {
      if (mounted) {
        setState(() {
          _placeName = exact;
          _nameLoading = false;
        });
      }
      return;
    }
    final fetched = await fetchPlaceName(lat: widget.lat, lon: widget.lon);
    if (!mounted) return;
    final fallback = pinnedLabel(widget.lat, widget.lon);
    setState(() {
      _placeName = (fetched == fallback && local != null) ? local : fetched;
      _nameLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    // Same dynamic background photo as the home page for this point's
    // temperature/condition; Aurora gradient while the weather loads.
    // v1.2.27: judged at the current time, so the night photo shows
    // at night, like Home and the Map page.
    final bg = result == null
        ? null
        : backgroundFor(
            tempC: result.data.tempC,
            conditionText: result.data.conditionText,
            now: DateTime.now(),
            sunrise: result.data.sunrise,
            sunset: result.data.sunset,
          );
    final title = _nameLoading
        ? 'Locating…'
        : (_placeName ?? pinnedLabel(widget.lat, widget.lon));
    // When the title itself is the coordinates label, the subtitle
    // coordinates line is hidden — never coordinates twice.
    final titleIsCoords =
        title == pinnedLabel(widget.lat, widget.lon) ||
        title == coordsLabel(widget.lat, widget.lon);
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      // Glass: blur the map behind the sheet, translucent dark tint,
      // thin white border, cyan accent — like the home page's glass.
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.25),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 800),
                  child: bg == null
                      ? const AuroraBackground(
                          key: ValueKey('aurora'),
                          child: SizedBox.expand(),
                        )
                      : Opacity(
                          key: ValueKey(bg.imageUrl),
                          opacity: 0.9,
                          // v1.2.26: same slow Ken Burns zoom as Home.
                          child: KenBurns(
                            child: Image.network(
                              bg.imageUrl,
                              width: double.infinity,
                              height: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const AuroraBackground(
                                child: SizedBox.expand(),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
              // Dark scrim (v1.2.47): the sidebar's
              // `.sheet-bg-scrim` — rgba(10, 12, 38) 42% / 34% / 58%.
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.0, 0.4, 1.0],
                      colors: [
                        const Color(0xFF0A0C26).withValues(alpha: 0.42),
                        const Color(0xFF0A0C26).withValues(alpha: 0.34),
                        const Color(0xFF0A0C26).withValues(alpha: 0.58),
                      ],
                    ),
                  ),
                ),
              ),
              // v1.2.35: MoonPhase (the user's own moon photo, real
              // phase) — top-right of the sheet, in the empty end of
              // the temperature row, fixed position, night-only as
              // before — no illumination text here.
              // v1.2.47: 90px at top 48 (was 67 at top 84) — the
              // sidebar's `#sheetMoon`.
              if (result != null && bg != null && bg.isNight)
                Positioned(
                  top: 48,
                  right: 20,
                  child: MoonPhase(phase: result.data.moonPhase, size: 90),
                ),
              // v1.2.51: the sheet content scrolls instead of
              // overflowing — the modal sheet starts at half the
              // screen height (a DraggableScrollableSheet), but the
              // content is ~388px tall, so on any screen shorter
              // than ~780px it overflowed with the yellow/black
              // stripes (caught by the first sheet widget test, in
              // the 600px test viewport: 89px). On a tall phone the
              // sheet looks exactly as before.
              SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          // v1.2.9: animated map-pin (was location_on).
                          const AnimatedAppIcon(
                            asset: 'assets/animations/map-pin.json',
                            size: 22,
                            color: AuroraColors.cyan,
                            repeat: false,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (_nameLoading)
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AuroraColors.cyan,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      if (!titleIsCoords)
                        Padding(
                          padding: const EdgeInsets.only(left: 30),
                          child: Text(
                            coordsLabel(widget.lat, widget.lon),
                            style: TextStyle(
                              // v1.2.47: 12.5px weight 600 ink-dim (was
                              // 13 white54) — the sidebar's `.sheet-coords`.
                              color: Colors.white.withValues(alpha: 0.78),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      const SizedBox(height: 16),
                      if (_loading)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: CircularProgressIndicator(
                              color: AuroraColors.cyan,
                            ),
                          ),
                        )
                      else if (result != null) ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            // v1.2.47: 62px number, weight 300,
                            // letter-spacing -2, with a separate 28px
                            // degree sign (was one 52px string) — the
                            // sidebar's `.sheet-temp` (+ `sup`).
                            Text(
                              '${displayTemp(result.data.tempC, widget.unit).round()}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 62,
                                fontWeight: FontWeight.w300,
                                height: 1,
                                letterSpacing: -2,
                              ),
                            ),
                            const Text(
                              '°',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.w300,
                                height: 1,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Text(
                                  result.data.conditionText,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    // v1.2.47: 17px weight 700 (was 16) —
                                    // the sidebar's `.sheet-cond`.
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Feels like ${formatTemp(result.data.feelsLikeC, widget.unit)}'
                          '${result.data.daily.isEmpty ? '' : '  •  H ${formatTemp(result.data.daily.first.maxTempC, widget.unit)} / L ${formatTemp(result.data.daily.first.minTempC, widget.unit)}'}',
                          style: TextStyle(
                            // v1.2.47: 13.5px weight 600 ink-dim (was 14
                            // white70) — the sidebar's `.sheet-feels`.
                            color: Colors.white.withValues(alpha: 0.78),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: _GlassStat(
                                value: '${result.data.humidity}%',
                                label: 'Humidity',
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _GlassStat(
                                value:
                                    '${result.data.windKph.toStringAsFixed(1)} km/h',
                                label: 'Wind ${result.data.windDir}',
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _GlassStat(
                                value:
                                    '${result.data.uv.toStringAsFixed(0)} · ${_uvLabel(result.data.uv)}',
                                label: 'UV index',
                              ),
                            ),
                          ],
                        ),
                        if (result.isDemo) ...[
                          const SizedBox(height: 10),
                          const Text(
                            'Demo data for this point — live values for any tapped location start once your WeatherAPI.com key is added.',
                            style: TextStyle(
                              color: AuroraColors.cyan,
                              fontSize: 12,
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AuroraColors.cyan,
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(28),
                              ),
                            ),
                            onPressed: widget.onViewDetails,
                            child: const Text(
                              'View details',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _uvLabel(double uv) {
  if (uv < 3) return 'Low';
  if (uv < 6) return 'Moderate';
  if (uv < 8) return 'High';
  if (uv < 11) return 'Very High';
  return 'Extreme';
}

/// A map pin bubble — the sidebar's `.wx-pin .pin-bubble`: a dark
/// navy pill (cyan 0.55 border) with a 9px dot, the place name
/// (12.5px weight 800) and the temp (12.5px weight 600 #bfefff),
/// with a little tail pointing down at the exact spot. The dot is
/// cyan for a favourite and amber for the plain current place
/// (`.wx-pin.fav .pin-dot` vs the default `--sun` amber); the
/// tapped point's bubble is cyan with dark text (`.wx-pin.tap`).
/// v1.2.51: replaces the bare crosshair / amber pin / red pin
/// markers — the sidebar shows bubbles only, no pin glyphs.
class _PinBubble extends StatelessWidget {
  final String name;

  /// Temp in Celsius, or null when unknown (no temp shown — the
  /// "no temp rather than a wrong one" rule).
  final double? tempC;
  final String unit;

  /// Cyan dot when true (a favourite), amber otherwise.
  final bool isFavorite;

  /// Cyan bubble with dark text (the tapped point).
  final bool isTap;
  final VoidCallback? onTap;

  const _PinBubble({
    required this.name,
    this.tempC,
    this.unit = 'celsius',
    this.isFavorite = false,
    this.isTap = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = isTap
        ? AuroraColors.cyan
        : const Color(0xFF0F1226).withValues(alpha: 0.92);
    final textColor = isTap ? const Color(0xFF0F1226) : Colors.white;
    final tempColor = isTap ? const Color(0xFF0F1226) : const Color(0xFFBFEFFF);
    final dotColor = isFavorite ? AuroraColors.cyan : AuroraColors.amber;
    final bubble = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(8, 6, 11, 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isTap
                  ? AuroraColors.cyan
                  : AuroraColors.cyan.withValues(alpha: 0.55),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x66000000),
                offset: Offset(0, 8),
                blurRadius: 20,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (tempC != null) ...[
                const SizedBox(width: 6),
                Text(
                  formatTemp(tempC!, unit),
                  style: TextStyle(
                    color: tempColor,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        _PinTail(color: bg),
      ],
    );
    if (onTap == null) return bubble;
    return GestureDetector(onTap: onTap, child: bubble);
  }
}

/// The little triangle under a pin bubble, pointing down at the exact
/// spot (the sidebar's `.pin-bubble::after` — 12px wide, 6px tall).
class _PinTail extends StatelessWidget {
  final Color color;
  const _PinTail({required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(12, 6),
      painter: _TrianglePainter(color),
    );
  }
}

class _TrianglePainter extends CustomPainter {
  final Color color;
  _TrianglePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final path = ui.Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_TrianglePainter old) => old.color != color;
}

/// One zoom button for the Map screen (v1.2.42) — just the animated
/// glyph, plain white. The button sits on the dark pill container
/// (see the zoom controls in the build method), so no shadow is
/// needed — the shadow copy from the first transparent draft is gone.
/// Only the white icon plays, once, on tap.
/// One favourite chip (v1.2.49: the sidebar's `.map-chip`) — cyan dot
/// + place name + "18° · Overcast" (temp + condition when known).
/// Tapping it loads that place's weather, like tapping a favourite pin.
class _MapChip extends StatelessWidget {
  final SearchResult result;
  final double? tempC;
  final String? condition;
  final String unit;
  final VoidCallback onTap;

  const _MapChip({
    required this.result,
    required this.onTap,
    this.tempC,
    this.condition,
    this.unit = 'celsius',
  });

  @override
  Widget build(BuildContext context) {
    // v1.2.51: the sidebar's `.map-chip` has a 14px backdrop blur —
    // the chip frosts the photo behind it instead of showing it sharp.
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AuroraColors.cyan,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    result.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (tempC != null && condition != null) ...[
                    const SizedBox(width: 7),
                    Text(
                      '${formatTemp(tempC!, unit)} · $condition',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ZoomButton extends StatelessWidget {
  final GlobalKey<AnimatedAppIconState> iconKey;
  final String asset;
  final String tooltip;
  final VoidCallback onPressed;

  const _ZoomButton({
    required this.iconKey,
    required this.asset,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: SizedBox(
          width: 30,
          height: 30,
          child: Center(
            child: AnimatedAppIcon(
              key: iconKey,
              asset: asset,
              // v1.2.47: 20px icons (was 28) — the sidebar's
              // `.leaflet-bar a .ua-icon`.
              size: 20,
              color: Colors.white,
              repeat: false,
              autoStart: false,
            ),
          ),
        ),
      ),
    );
  }
}

/// The map attribution "i" (v1.2.51): the sidebar's `.map-credit-btn`
/// — a dark navy (#14213d) serif italic "i", 15px weight 700, with a
/// soft white halo so it stays readable over the light map tiles. No
/// background fill and no border at all. Both the open and the close
/// button are the same "i" — the sidebar's button toggles its popup,
/// so the glyph never changes to an X. (Flutter has no Georgia serif;
/// the "i" renders in the app font, italic + bold, which is the
/// closest available shape.)
class _AttributionInfoButton extends StatelessWidget {
  final String tooltip;
  final VoidCallback onPressed;

  const _AttributionInfoButton({
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 28, height: 28),
      icon: const Text(
        'i',
        style: TextStyle(
          color: Color(0xFF14213D),
          fontSize: 15,
          fontWeight: FontWeight.w700,
          fontStyle: FontStyle.italic,
          height: 1,
          shadows: [
            Shadow(color: Color(0xF2FFFFFF), blurRadius: 4),
            Shadow(color: Color(0xE6FFFFFF), blurRadius: 8),
            Shadow(
              color: Color(0xE6FFFFFF),
              blurRadius: 3,
              offset: Offset(0, 1),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small translucent glass stat chip, matching the home page's glass
/// cards (white 12% fill, white 25% border).
class _GlassStat extends StatelessWidget {
  final String value;
  final String label;

  const _GlassStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
