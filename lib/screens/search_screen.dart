import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../config.dart';
import '../models/saved_location.dart';
import '../models/weather.dart';
import '../services/database_helper.dart';
import '../services/location_service.dart';
import '../services/sample_data.dart';
import '../services/weather_api.dart';
import '../theme/app_theme.dart';
import '../widgets/animated_icon.dart';

/// City search + favourites + recent searches. Tapping a result returns it
/// to the home screen (which loads its weather and records the recent).
class SearchScreen extends StatefulWidget {
  final DatabaseHelper db;
  final WeatherApi api;

  /// Location access for the "Use my current location" button
  /// (v1.2.49: the sidebar's `.loc-btn`). Defaults to a real service;
  /// tests pass a fake.
  final LocationService? location;

  /// The weather currently shown on Home (v1.2.49: the sidebar's
  /// CURRENT LOCATION row — its temp + condition come from the
  /// actually-loaded weather, live or demo).
  final WeatherData? currentWeather;

  /// Temperature unit for row temps ('celsius' | 'fahrenheit').
  final String unit;

  const SearchScreen({
    super.key,
    required this.db,
    required this.api,
    this.location,
    this.currentWeather,
    this.unit = 'celsius',
  });

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  List<SearchResult> _results = [];
  List<FavoriteLocation> _favorites = [];
  List<RecentLocation> _recents = [];
  bool _searching = false;
  String _error = '';

  // v1.2.49: "Use my current location" in progress.
  bool _locating = false;
  late final LocationService _locationService;

  // v1.2.43: back-icon key + pending guard (Map back pattern, v1.2.42).
  final _backIconKey = GlobalKey<AnimatedAppIconState>();
  bool _backPending = false;

  // v1.2.44: search-to-x morph — the icon is driven by the field's
  // focus: focused morphs the magnifier into an X, unfocused morphs
  // it back. The morph never loops on its own.
  final _focusNode = FocusNode();
  final _searchIconKey = GlobalKey<AnimatedAppIconState>();
  bool _searchActive = false;

  @override
  void initState() {
    super.initState();
    _locationService = widget.location ?? LocationService();
    _focusNode.addListener(_onFocusChanged);
    _loadSaved();
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// Focus change → morph: focused plays the magnifier-to-X morph,
  /// unfocused plays it back. (v1.2.44.)
  void _onFocusChanged() {
    final focused = _focusNode.hasFocus;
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
    if (_focusNode.hasFocus) {
      _controller.clear();
      _onQueryChanged('');
      FocusScope.of(context).unfocus();
    } else {
      _focusNode.requestFocus();
    }
  }

  Future<void> _loadSaved() async {
    final favs = await widget.db.listFavorites();
    final recents = await widget.db.listRecents();
    if (!mounted) return;
    setState(() {
      _favorites = favs;
      _recents = recents;
    });
  }

  /// True when [result] is in the favourites list (lat/lon match).
  /// v1.2.43: drives the heart's colour (cyan favourited / white not).
  bool _isFavorite(SearchResult result) =>
      _favorites.any((f) => f.lat == result.lat && f.lon == result.lon);

  Future<void> _onQueryChanged(String query) async {
    if (query.trim().isEmpty) {
      setState(() {
        _results = [];
        _error = '';
      });
      return;
    }
    setState(() => _searching = true);
    final results = await widget.api.searchCities(query);
    if (!mounted) return;
    setState(() {
      _searching = false;
      _results = results;
      _error = results.isEmpty ? 'No cities found for "$query".' : '';
    });
  }

  Future<void> _select(SearchResult result) async {
    await widget.db.addRecent(result);
    if (!mounted) return;
    Navigator.of(context).pop<SearchResult>(result);
  }

  Future<void> _toggleFavorite(SearchResult result) async {
    final isFav = await widget.db.isFavorite(result.lat, result.lon);
    if (isFav) {
      final favs = await widget.db.listFavorites();
      final match = favs.where(
        (f) => f.lat == result.lat && f.lon == result.lon,
      );
      for (final f in match) {
        if (f.id != null) await widget.db.removeFavorite(f.id!);
      }
    } else {
      await widget.db.addFavorite(result);
    }
    await _loadSaved();
  }

  /// Demo temp + condition for a row, or null. Only in demo mode (no
  /// API key) — in live mode a static demo temp would be stale, so
  /// live rows show no temp except the current location, whose live
  /// temp is actually loaded (v1.2.49: "no temp rather than a wrong
  /// one").
  ({double tempC, String condition})? _demoInfo(SearchResult result) =>
      Config.hasApiKey ? null : SampleData.demoCity(result.name);

  /// The currently-loaded weather as a search result (v1.2.49:
  /// the CURRENT LOCATION row).
  SearchResult? get _currentResult {
    final w = widget.currentWeather;
    if (w == null) return null;
    return SearchResult(
      name: w.locationName,
      region: w.region,
      country: w.country,
      lat: w.lat,
      lon: w.lon,
    );
  }

  /// "Use my current location" (v1.2.49: the sidebar's `.loc-btn`).
  /// Requests permission and the position through the existing
  /// LocationService — the same flow as the Home permission screen.
  /// Denied / unavailable / services off → a message and the user
  /// stays here to search manually, exactly like the Home fallback.
  /// On success the screen pops with the position (Home loads its
  /// weather from the coordinates); no recent is recorded, like the
  /// sidebar's locate.
  Future<void> _onLocate() async {
    if (_locating) return;
    setState(() => _locating = true);
    final pos = await _locationService.getCurrentPosition();
    if (!mounted) return;
    setState(() => _locating = false);
    if (pos == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Location unavailable — search for a city instead.'),
        ),
      );
      return;
    }
    Navigator.of(context).pop<SearchResult>(
      SearchResult(
        name: 'Current location',
        region: '',
        country: '',
        lat: pos.latitude,
        lon: pos.longitude,
      ),
    );
  }

  /// True when [result] is the currently-loaded place — drives the
  /// inline pin (v1.2.51: the sidebar's `.cname` pin shows on EVERY
  /// row of the current city — CURRENT LOCATION, FAVOURITES and
  /// RECENT SEARCHES — not just the current-location row).
  bool _isCurrentCity(SearchResult result) {
    final w = widget.currentWeather;
    return w != null && result.lat == w.lat && result.lon == w.lon;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuroraColors.darkBg,
      body: AuroraBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                // v1.2.47: 16px sides (was 20 all round) — the sidebar's
                // city rows sit at 16px; the search field keeps its
                // 20px with a +4 wrapper below.
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // v1.2.51: custom header row (was an AppBar) —
                    // the sidebar's `.sub-head`: a 44px glass back
                    // circle + the 23px title, gap 14. The header
                    // sits at 36px from the edge (the view's 16px
                    // pad + the sub-head's 20px) and 38px from the
                    // top (pad 20 + sub-head 20 — the outer Padding
                    // above supplies 20, this row supplies 18).
                    // An AppBar's 56px toolbar could never match
                    // the sidebar's 68px header, and the AppBar
                    // leading had NO circle behind the chevron at
                    // all. The tap still plays the chevron once
                    // then pops after ~350 ms (v1.2.43 pattern).
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: BackdropFilter(
                              filter: ui.ImageFilter.blur(
                                sigmaX: 16,
                                sigmaY: 16,
                              ),
                              child: Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(22),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.25),
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x40FFFFFF),
                                      offset: Offset(0, 1),
                                      blurRadius: 0,
                                      blurStyle: BlurStyle.inner,
                                    ),
                                  ],
                                ),
                                child: Material(
                                  color: Colors.transparent,
                                  child: IconButton(
                                    tooltip: 'Back',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints.tightFor(
                                      width: 44,
                                      height: 44,
                                    ),
                                    icon: AnimatedAppIcon(
                                      key: _backIconKey,
                                      asset:
                                          'assets/animations/chevron-left.json',
                                      // v1.2.44: bigger (28 px) and still white.
                                      size: 28,
                                      color: Colors.white,
                                      repeat: false,
                                      autoStart: false,
                                    ),
                                    onPressed: () {
                                      if (_backPending) return;
                                      final state = _backIconKey.currentState;
                                      if (state != null && state.isLoaded) {
                                        _backPending = true;
                                        state.playOnce();
                                        // Capture the navigator before the
                                        // async gap
                                        // (use_build_context_synchronously).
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
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          const Text(
                            // v1.2.47: "Locations", 23px weight 800,
                            // letter-spacing -0.3 — the sidebar's
                            // `.sub-head h1`.
                            'Locations',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 23,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // v1.2.51: the sidebar's `.search-box` — 50px
                    // tall, radius 999, glass fill + 18px blur, at
                    // 36px from the edge (the view's 16px pad + the
                    // box's 20px margin). Hint is exactly "Search
                    // city" (was "Search city… e.g. Lahore"), 16px
                    // text, placeholder white 0.65.
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: BackdropFilter(
                          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                          child: SizedBox(
                            height: 50,
                            child: TextField(
                              controller: _controller,
                              focusNode: _focusNode,
                              onChanged: _onQueryChanged,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Search city',
                                hintStyle: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.65),
                                ),
                                // v1.2.44: search-to-x morph (was a static
                                // magnifier). Focused, the magnifier morphs into
                                // an X; unfocused, it morphs back — the morph
                                // plays ONLY on focus/blur, it never loops.
                                // Tapping the X clears the text and unfocuses
                                // the field; tapping the magnifier focuses it.
                                // The gentle bob stays, and the icon is a little
                                // bigger (28 px, was 24). Cyan, as required.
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
                                  // v1.2.44: visible accent border while the
                                  // field is active — cyan, 2 px (was 1.5), so
                                  // the focused state reads at a glance. Returns
                                  // to the normal white border when inactive.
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
                    // v1.2.49: "Use my current location" — the sidebar's
                    // `.loc-btn` (full width, 50px, radius 999, dark
                    // navy 0.45, cyan 0.45 border, crosshair 19px).
                    // Below the search field, above the sections.
                    // v1.2.51: at 32px from the edge (was 16 — the
                    // view's 16px pad + the button's 16px margin),
                    // with the sidebar's 16px backdrop blur and
                    // inset top highlight.
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: BackdropFilter(
                          filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: _locating ? null : _onLocate,
                              borderRadius: BorderRadius.circular(999),
                              child: Container(
                                height: 50,
                                decoration: BoxDecoration(
                                  color: const Color(
                                    0xFF0F1226,
                                  ).withValues(alpha: 0.45),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: AuroraColors.cyan.withValues(
                                      alpha: 0.45,
                                    ),
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x40FFFFFF),
                                      offset: Offset(0, 1),
                                      blurRadius: 0,
                                      blurStyle: BlurStyle.inner,
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (_locating)
                                      const SizedBox(
                                        width: 19,
                                        height: 19,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: AuroraColors.cyan,
                                        ),
                                      )
                                    else
                                      // Crosshair (v1.2.52: loops at 0.5x
                                      // now, like the Map marker — was a
                                      // static first frame).
                                      const AnimatedAppIcon(
                                        asset:
                                            'assets/animations/crosshair.json',
                                        size: 19,
                                        color: AuroraColors.cyan,
                                      ),
                                    const SizedBox(width: 9),
                                    const Text(
                                      'Use my current location',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // v1.2.51: the 8px gap is gone — the sidebar's
                    // gap below the button is the section label's
                    // own 24px top margin. The error text reads
                    // like the sidebar's `.no-results` (centred,
                    // 15px, ink-dim, 1.6 line height, 26px top).
                    if (_error.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 26, 22, 0),
                        child: Text(
                          _error,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.78),
                            fontSize: 15,
                            height: 1.6,
                          ),
                        ),
                      ),
                    if (_results.isNotEmpty) ...[
                      Padding(
                        // v1.2.51: 22px sides (was 6) — the label sits
                        // at 38px from the edge (the view's 16px pad
                        // + the label's 22px margin), like the
                        // sidebar's `.section-label`.
                        padding: const EdgeInsets.fromLTRB(22, 24, 22, 4),
                        child: Text(
                          // v1.2.47: section labels are the sidebar's
                          // `.section-label` — 12px, weight 700,
                          // letter-spacing 0.9, uppercase, cyan 0.9
                          // (was 17px white "Results").
                          'RESULTS',
                          style: TextStyle(
                            color: AuroraColors.cyan.withValues(alpha: 0.9),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                          ),
                        ),
                      ),
                      Expanded(
                        child: ListView.builder(
                          itemCount: _results.length,
                          itemBuilder: (context, i) {
                            final r = _results[i];
                            final demo = _demoInfo(r);
                            return _LocationTile(
                              result: r,
                              // v1.2.49: temp where known (sidebar
                              // `.ctemp`); live results have none.
                              tempC: demo?.tempC,
                              condition: demo?.condition,
                              unit: widget.unit,
                              isCurrent: _isCurrentCity(r),
                              isFavorite: _isFavorite(r),
                              onTap: () => _select(r),
                              onFavorite: () => _toggleFavorite(r),
                            );
                          },
                        ),
                      ),
                    ] else ...[
                      // v1.2.49: the saved sections scroll (the added
                      // Current Location row must not overflow a short
                      // screen) — the sidebar's Locations view scrolls.
                      Expanded(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (widget.currentWeather != null) ...[
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    22,
                                    24,
                                    22,
                                    4,
                                  ),
                                  child: Text(
                                    // v1.2.49: CURRENT LOCATION — the sidebar's
                                    // first section (`.section-label`).
                                    'CURRENT LOCATION',
                                    style: TextStyle(
                                      color: AuroraColors.cyan.withValues(
                                        alpha: 0.9,
                                      ),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.9,
                                    ),
                                  ),
                                ),
                                _LocationTile(
                                  result: _currentResult!,
                                  // v1.2.49: the actually-loaded temp (live or
                                  // demo) — never the static demo lookup here.
                                  tempC: widget.currentWeather!.tempC,
                                  condition:
                                      widget.currentWeather!.conditionText,
                                  unit: widget.unit,
                                  // v1.2.51: the pin marks the current city
                                  // (see _isCurrentCity) — the same check
                                  // drives the pin on the favourite and
                                  // recent rows below.
                                  isCurrent: _isCurrentCity(_currentResult!),
                                  isFavorite: _isFavorite(_currentResult!),
                                  onTap: () => _select(_currentResult!),
                                ),
                              ],
                              // v1.2.51: both saved sections are ALWAYS
                              // shown with their headings — the sidebar
                              // never hides an empty section; it shows
                              // the section's own empty message instead
                              // (14.5px ink-dim, 12px top / 22px sides).
                              // The "Clear" button is gone — the
                              // sidebar's RECENT SEARCHES header is a
                              // plain label with no clear control.
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  22,
                                  24,
                                  22,
                                  4,
                                ),
                                child: Text(
                                  // v1.2.47: `.section-label` (see above).
                                  'FAVOURITES',
                                  style: TextStyle(
                                    color: AuroraColors.cyan.withValues(
                                      alpha: 0.9,
                                    ),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.9,
                                  ),
                                ),
                              ),
                              if (_favorites.isEmpty)
                                const Padding(
                                  padding: EdgeInsets.fromLTRB(22, 12, 22, 0),
                                  child: Text(
                                    'No favourites yet — tap the heart on a city to save it here.',
                                    style: TextStyle(
                                      color: Color(0xC7FFFFFF),
                                      fontSize: 14.5,
                                    ),
                                  ),
                                )
                              else
                                ..._favorites.map((f) {
                                  final r = f.toSearchResult();
                                  final demo = _demoInfo(r);
                                  return _LocationTile(
                                    result: r,
                                    tempC: demo?.tempC,
                                    condition: demo?.condition,
                                    unit: widget.unit,
                                    isCurrent: _isCurrentCity(r),
                                    isFavorite: _isFavorite(r),
                                    onTap: () => _select(r),
                                    onFavorite: () async {
                                      if (f.id != null) {
                                        await widget.db.removeFavorite(f.id!);
                                        await _loadSaved();
                                      }
                                    },
                                  );
                                }),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  22,
                                  24,
                                  22,
                                  4,
                                ),
                                child: Text(
                                  // v1.2.47: `.section-label` (see above).
                                  'RECENT SEARCHES',
                                  style: TextStyle(
                                    color: AuroraColors.cyan.withValues(
                                      alpha: 0.9,
                                    ),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.9,
                                  ),
                                ),
                              ),
                              if (_recents.isEmpty)
                                const Padding(
                                  padding: EdgeInsets.fromLTRB(22, 12, 22, 0),
                                  child: Text(
                                    'No recent searches.',
                                    style: TextStyle(
                                      color: Color(0xC7FFFFFF),
                                      fontSize: 14.5,
                                    ),
                                  ),
                                )
                              else
                                ..._recents.map((r) {
                                  final result = r.toSearchResult();
                                  final demo = _demoInfo(result);
                                  return _LocationTile(
                                    result: result,
                                    tempC: demo?.tempC,
                                    condition: demo?.condition,
                                    unit: widget.unit,
                                    isCurrent: _isCurrentCity(result),
                                    isFavorite: _isFavorite(result),
                                    onTap: () => _select(result),
                                    onFavorite: () => _toggleFavorite(result),
                                  );
                                }),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One city row — the sidebar's `.city-row` (v1.2.49): name +
/// condition/region on the left, the temp (`.ctemp`, 26px weight 300)
/// on the right, the heart where it belongs. The pin is inline after
/// the name on EVERY row of the current city (v1.2.51: the sidebar's
/// `cityRow` adds it whenever `d.current`, in all three sections).
/// The temp shows only when [tempC] is known (a live result or an
/// unlisted city shows no temp rather than a wrong one). The heart is
/// on every row with a favourite button (v1.2.51: the sidebar's
/// recents have hearts too — the clock is gone); it is cyan at full
/// opacity when favourited and white at 0.6 opacity when not
/// (`.city-row .fav .ua-icon`).
class _LocationTile extends StatelessWidget {
  final SearchResult result;

  /// Temp in Celsius, or null when unknown (no temp shown).
  final double? tempC;

  /// Condition text for the subtitle ("Overcast · Punjab, Pakistan"),
  /// or null when unknown (subtitle is just "Punjab, Pakistan").
  final String? condition;

  final String unit;
  final VoidCallback onTap;

  /// Null → no trailing button (the current-location row, like the
  /// sidebar).
  final VoidCallback? onFavorite;

  /// Whether [result] is favourited — drives the heart's colour
  /// (v1.2.43: cyan favourited, white not, the app's heart language).
  final bool isFavorite;

  /// This row's city is the currently-loaded place: small pin inline
  /// after the name.
  final bool isCurrent;

  const _LocationTile({
    required this.result,
    required this.onTap,
    this.tempC,
    this.condition,
    this.unit = 'celsius',
    this.onFavorite,
    this.isFavorite = false,
    this.isCurrent = false,
  });

  @override
  Widget build(BuildContext context) {
    final regionPart = result.region.isEmpty
        ? result.country
        : (result.country.isEmpty
              ? result.region
              : '${result.region}, ${result.country}');
    final subtitle = condition == null || condition!.isEmpty
        ? regionPart
        : '$condition · $regionPart';
    // v1.2.51: 16px sides (was none) — the row sits at 32px from the
    // edge (the view's 16px pad + the row's 16px margin), like the
    // sidebar's `.city-row`. The margin is OUTSIDE the blur (a margin
    // inside would blur a stripe of background beyond the card).
    // The 20px backdrop blur + the sidebar's `--glass-shadow` frost
    // the photo behind the row instead of showing it sharp (same
    // treatment as Home's GlassCard).
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x4D0A082D),
                  offset: Offset(0, 10),
                  blurRadius: 30,
                ),
                BoxShadow(
                  color: Color(0x38FFFFFF),
                  offset: Offset(0, 1),
                  blurRadius: 0,
                  blurStyle: BlurStyle.inner,
                ),
                BoxShadow(
                  color: Color(0x0FFFFFFF),
                  offset: Offset(0, -1),
                  blurRadius: 0,
                  blurStyle: BlurStyle.inner,
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(28),
                child: Padding(
                  // The sidebar's `.city-row` padding: 15px 17px.
                  padding: const EdgeInsets.symmetric(
                    horizontal: 17,
                    vertical: 15,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    result.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      // v1.2.47: 17px weight 600 — the
                                      // sidebar's `.cname`.
                                      fontSize: 17,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (isCurrent) ...[
                                  const SizedBox(width: 7),
                                  // The sidebar's inline pin (14px, cyan) —
                                  // v1.2.52: animated map-pin, looping.
                                  const AnimatedAppIcon(
                                    asset: 'assets/animations/map-pin.json',
                                    size: 14,
                                    color: AuroraColors.cyan,
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                // v1.2.47: 13px ink-dim — the sidebar's
                                // `.cregion`.
                                color: Colors.white.withValues(alpha: 0.78),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (tempC != null) ...[
                        const SizedBox(width: 12),
                        Text(
                          // Keyed so tests can assert exactly which rows
                          // show a temp (v1.2.49).
                          formatTemp(tempC!, unit),
                          key: ValueKey('temp:${result.name}'),
                          style: const TextStyle(
                            color: Colors.white,
                            // The sidebar's `.ctemp`: 26px weight 300.
                            fontSize: 26,
                            fontWeight: FontWeight.w300,
                          ),
                        ),
                      ],
                      if (onFavorite != null) ...[
                        const SizedBox(width: 4),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 40,
                            height: 40,
                          ),
                          // The heart keeps its replay-on-toggle behaviour:
                          // it is keyed by [isFavorite], so toggling
                          // recreates it and the animation plays once —
                          // cyan when favourited, white at 0.6 opacity
                          // when not (v1.2.51: the sidebar's `.fav`
                          // is 40px with a 22px icon at 0.6 opacity
                          // when unfavourited).
                          icon: Opacity(
                            opacity: isFavorite ? 1.0 : 0.6,
                            child: AnimatedAppIcon(
                              key: ValueKey(isFavorite),
                              asset: 'assets/animations/heart.json',
                              size: 22,
                              color: isFavorite
                                  ? AuroraColors.cyan
                                  : Colors.white,
                              repeat: false,
                            ),
                          ),
                          onPressed: onFavorite,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
