import 'dart:async';

import 'package:flutter/material.dart';

import '../models/weather.dart';
import '../services/life_index.dart';
import '../services/moon_phase.dart' as moon_phase;
import '../services/sample_data.dart';
import '../services/weather_background.dart';
import '../theme/app_theme.dart';
import '../widgets/animated_icon.dart';
import '../widgets/ken_burns.dart';
import '../widgets/moon_phase_widget.dart';
import '../widgets/weather_widgets.dart';

int _beaufort(double kph) {
  if (kph < 1) return 0;
  if (kph < 6) return 1;
  if (kph < 12) return 2;
  if (kph < 20) return 3;
  if (kph < 29) return 4;
  if (kph < 39) return 5;
  if (kph < 50) return 6;
  if (kph < 62) return 7;
  if (kph < 75) return 8;
  if (kph < 89) return 9;
  if (kph < 103) return 10;
  if (kph < 118) return 11;
  return 12;
}

/// Home screen — Aurora Glass identity (v1.1.0): indigo → violet → teal
/// gradient with aurora blobs, glass cards, cyan accents. Layout, text,
/// values and order are unchanged from v1.0.0.
///
/// v1.2.0: the background is a photo that changes with the temperature
/// and condition (see lib/services/weather_background.dart) — a full-screen
/// photo with a dark scrim and aurora blobs on top, crossfading when the
/// city/temperature changes. Offline photo failure falls back to the
/// Aurora gradient.
class HomeScreen extends StatefulWidget {
  final WeatherData? weather;
  final bool isDemo;
  final bool fromCache;
  final bool isLoading;
  final String? error;
  final String unit;
  final bool isFavorite;
  final VoidCallback onRefresh;
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenSettings;
  final VoidCallback onToggleFavorite;
  final VoidCallback onOpenMap;

  const HomeScreen({
    super.key,
    required this.weather,
    required this.isDemo,
    required this.fromCache,
    required this.isLoading,
    required this.error,
    required this.unit,
    required this.isFavorite,
    required this.onRefresh,
    required this.onOpenSearch,
    required this.onOpenSettings,
    required this.onToggleFavorite,
    required this.onOpenMap,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _showAllDays = false;

  // v1.2.60: Ken Burns pauses while the user scrolls Home (the
  // per-frame zoom + glass-card blur recompute is what lags the
  // scroll) and resumes when the scroll stops. Driven by the
  // NotificationListener around the SingleChildScrollView below.
  bool _kenBurnsPaused = false;

  // v1.2.16: the settings gear plays its animation only when pressed —
  // the key lets the header button trigger AnimatedAppIconState.playOnce().
  final _settingsIconKey = GlobalKey<AnimatedAppIconState>();

  // v1.2.21: guards the short-delay Settings open (below) so a second
  // tap while the 350 ms delay is still pending does not open Settings
  // twice.
  bool _settingsOpenPending = false;

  @override
  Widget build(BuildContext context) {
    final w = widget.weather;
    return Scaffold(
      body: _DynamicBackground(
        weather: w,
        kenBurnsPaused: _kenBurnsPaused,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: RefreshIndicator(
                onRefresh: () async => widget.onRefresh(),
                color: Colors.white,
                backgroundColor: AuroraColors.indigoTop,
                child: w == null
                    ? ListView(
                        children: const [
                          SizedBox(height: 200),
                          Center(
                            child: CircularProgressIndicator(
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(height: 16),
                          Center(
                            child: Text(
                              'Loading weather…',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ],
                      )
                    : NotificationListener<ScrollNotification>(
                        // v1.2.60: pause the Ken Burns zoom while the
                        // user scrolls (see _kenBurnsPaused) and
                        // resume when the scroll stops. Returning
                        // false lets the notification keep bubbling
                        // to the RefreshIndicator above, so
                        // pull-to-refresh still works.
                        onNotification: (notification) {
                          if (notification is ScrollStartNotification) {
                            if (!_kenBurnsPaused) {
                              setState(() => _kenBurnsPaused = true);
                            }
                          } else if (notification
                              is ScrollEndNotification) {
                            if (_kenBurnsPaused) {
                              setState(() => _kenBurnsPaused = false);
                            }
                          }
                          return false;
                        },
                        child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        // v1.2.47: matches the screenshot app — the
                        // sidebar's `.pad` is 18px top / 16px sides /
                        // 40px bottom; the header and hero sit 4px
                        // further in (20px sides, 20px top), so they
                        // get their own +4/+2 wrappers below.
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 40),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(4, 2, 4, 0),
                              child: _header(w),
                            ),
                            if (widget.isDemo) _demoChip(),
                            if (widget.fromCache) _cacheChip(),
                            // v1.2.47: the sidebar hero has 26px top
                            // padding — the gap header -> hero was 8.
                            const SizedBox(height: 26),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: _hero(w),
                            ),
                            // v1.2.47: hero bottom padding (10) + first
                            // card margin (14) = 24, was 28.
                            const SizedBox(height: 24),
                            _humidityCard(w),
                            // v1.2.47: card gaps are 14, was 16.
                            const SizedBox(height: 14),
                            _hourlyCard(w),
                            const SizedBox(height: 14),
                            _dailyCard(w),
                            const SizedBox(height: 14),
                            _detailsGrid(w),
                            const SizedBox(height: 14),
                            _humiditySunRow(w),
                            const SizedBox(height: 14),
                            _lifeIndexCard(w),
                            const SizedBox(height: 14),
                            _moreRow(w),
                            if (widget.error != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                'Could not reach live weather: ${widget.error}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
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
        ),
      ),
    );
  }

  Widget _header(WeatherData w) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // v1.2.47: the screenshot header is the city name ONLY —
              // "Vehari", 28px, weight 800, letter-spacing -0.3. The
              // temperature after the name and the favourite heart are
              // gone (favouriting stays in Search result-tile hearts
              // and the favourites section).
              Text(
                w.locationName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              // v1.2.47: the region line under the city — pin 15px +
              // "Punjab, Pakistan", 12.5px, weight 600, ink-dim,
              // margin-top 5, gap 4. (Was a lone 20px pin with no
              // text at all.)
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Row(
                  children: [
                    // v1.2.9: animated map-pin (was a static location
                    // icon). v1.2.10: loops and stays cyan, so the
                    // animation is visible.
                    const AnimatedAppIcon(
                      asset: 'assets/animations/map-pin.json',
                      size: 15,
                      color: AuroraColors.cyan,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        '${w.region}, ${w.country}',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                // v1.2.47: 40px buttons, 26px icons — the sidebar's
                // `.head-actions` buttons are 40px with 26px icons.
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(
                  minWidth: 40,
                  minHeight: 40,
                ),
                onPressed: widget.onOpenMap,
                // v1.2.16: globe (Earth) instead of the map-pin — the
                // map-pin Lottie is still used on the map screen itself.
                // v1.2.17: the 10 s start delay is gone — the Earth
                // loops at 0.5x speed immediately from page load.
                // v1.2.39: WHITE at the user's request (was cyan).
                icon: const AnimatedAppIcon(
                  asset: 'assets/animations/globe.json',
                  size: 26,
                  color: Colors.white,
                ),
                tooltip: 'Map',
              ),
              IconButton(
                // v1.2.47: 40px button, 26px icon (see above).
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(
                  minWidth: 40,
                  minHeight: 40,
                ),
                onPressed: widget.onOpenSearch,
                // v1.2.11: STATIC search icon — the user asked the search
                // icon not to animate. Plain Material search.
                // v1.2.14: gentle up-and-down bob (no search-to-x morph).
                // v1.2.17: the 10 s start delay is gone — the bob starts
                // immediately; amplitude reduced to ±1.5 px (was ±2.5).
                // v1.2.39: WHITE at the user's request (was cyan).
                icon: const BobbingIcon(
                  child: Icon(
                    Icons.search,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
                tooltip: 'Search & favourites',
              ),
              IconButton(
                // v1.2.47: 40px button, 26px icon (see above).
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(
                  minWidth: 40,
                  minHeight: 40,
                ),
                onPressed: () {
                  // v1.2.16: the gear plays its animation ONLY on press
                  // (autoStart: false). v1.2.19 waited for the FULL spin
                  // before opening Settings (2–3 s — too slow, per the
                  // user). v1.2.21: the gear spins a little and Settings
                  // opens after a short 350 ms delay — long enough to
                  // see the gear visibly turn, short enough to feel
                  // immediate. The full animation is NOT waited on. If
                  // the icon has not loaded yet (or its file failed to
                  // load), open Settings straight away with no delay.
                  // A second tap while the delay is pending is ignored
                  // so Settings cannot open twice.
                  if (_settingsOpenPending) return;
                  final state = _settingsIconKey.currentState;
                  if (state != null && state.isLoaded) {
                    _settingsOpenPending = true;
                    state.playOnce();
                    Future.delayed(const Duration(milliseconds: 350), () {
                      if (!mounted) return;
                      _settingsOpenPending = false;
                      widget.onOpenSettings();
                    });
                  } else {
                    widget.onOpenSettings();
                  }
                },
                // v1.2.39: the gear is WHITE at the user's request
                // (was cyan); press-only animation unchanged.
                icon: AnimatedAppIcon(
                  key: _settingsIconKey,
                  asset: 'assets/animations/settings.json',
                  size: 26,
                  color: Colors.white,
                  repeat: false,
                  autoStart: false,
                ),
                tooltip: 'Settings',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _demoChip() {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: AuroraColors.cyan.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: AuroraColors.cyan.withValues(alpha: 0.5),
          ),
        ),
        child: const Text(
          'Demo data — add your WeatherAPI key for live weather',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white, fontSize: 12),
        ),
      ),
    );
  }

  Widget _cacheChip() {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Text(
          'Showing cached weather (offline)',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white, fontSize: 12),
        ),
      ),
    );
  }

  Widget _hero(WeatherData w) {
    final today = w.daily.isNotEmpty ? w.daily.first : null;
    final low = today != null ? formatTemp(today.minTempC, widget.unit) : '';
    final high = today != null ? formatTemp(today.maxTempC, widget.unit) : '';
    // v1.2.47: the screenshot hero icon is 74px at night but 92px in
    // the day (the sidebar's `.hero .ic`); the app always used 74.
    final night = isNight(
      now: DateTime.now(),
      sunrise: w.sunrise,
      sunset: w.sunset,
    );
    return Column(
      children: [
        // v1.2.37: the moon is back on its nightly arc (see
        // _DynamicBackground) — the hero is the condition icon only,
        // centred above the temperature. The phase label travels
        // with the moon now (10px below it), not here.
        WeatherIcon(
          conditionText: w.conditionText,
          iconUrl: w.conditionIcon,
          size: night ? 74 : 92,
        ),
        const SizedBox(height: 8),
        // v1.2.52: the "°" is STATIC now — the v1.2.25 pulse looked
        // bad, so the pulsing widget is gone. Same size/position
        // (58px at the top of the digits), no animation at all.
        // v1.2.47: the temperature is 124px, weight 300, height 1.0,
        // letter-spacing -4, and the "°" is 58px at the TOP of the
        // digits (the sidebar's `.temp sup`: 58px, vertical-align
        // 54px) — the Row is start-aligned so the small degree sign
        // sits up high instead of centred on the digits.
        ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, AuroraColors.cyan],
          ).createShader(bounds),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${displayTemp(w.tempC, widget.unit).round()}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 124,
                  fontWeight: FontWeight.w300,
                  height: 1.0,
                  letterSpacing: -4,
                ),
              ),
              const Text(
                '°',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 58,
                  fontWeight: FontWeight.w200,
                  height: 1.05,
                ),
              ),
            ],
          ),
        ),
        // v1.2.47: the condition is a glass pill now, not plain text
        // — 17px weight 700 + the high/low at 17px weight 500
        // ink-dim, 10px gap, padding 8px 18px, radius 999, margin-top
        // 12 (the sidebar's `.cond` pill).
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                w.conditionText,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '$low / $high',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.78),
                  fontSize: 17,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        // v1.2.47: the feels line carries the updated clock now —
        // "Feels like 18° · Updated 9:05 PM" — 13.5px weight 600
        // ink-dim, with an 18px thermometer icon, gap 7, margin-top
        // 10 (the sidebar's `.feels`). The text is Flexible with an
        // ellipsis: on a phone it always fits on one line, but the
        // test font renders every glyph ~1em wide, so without the
        // ellipsis the row would overflow in widget tests.
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const AnimatedAppIcon(
              asset: 'assets/animations/thermometer.json',
              size: 18,
              color: AuroraColors.cyan,
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                'Feels like ${formatTemp(w.feelsLikeC, widget.unit)} · Updated ${formatUpdatedTime(w.lastUpdated)}',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.78),
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _humidityCard(WeatherData w) {
    final advice = humidityAdvice(w.humidity);
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // v1.2.9: animated droplet (was a static water-drop icon).
              const AnimatedAppIcon(
                asset: 'assets/animations/droplet.json',
                size: 22,
                color: AuroraColors.cyan,
              ),
              const SizedBox(width: 9),
              Text(
                advice.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  // v1.2.47: the sidebar's `.summary-card.lead` is
                  // weight 800, letter-spacing -0.2 (was 600).
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
          // v1.2.47: the body sits 9px under the title (was 10) and
          // reads 15.5px, line-height 1.5 (was 15 / 1.4).
          const SizedBox(height: 9),
          Text(
            advice.text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15.5,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _hourlyCard(WeatherData w) {
    final hours = w.next24Hours;
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 6, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // v1.2.10: animated clock (was a static access-time icon),
              // cyan as before.
              AnimatedAppIcon(
                asset: 'assets/animations/clock.json',
                size: 20,
                color: AuroraColors.cyan,
              ),
              SizedBox(width: 8),
              Text(
                // v1.2.47: card headings are uppercase in the
                // screenshot app — 14px, weight 700, letter-spacing
                // 0.6, white 0.82 (the sidebar's `.card h2`).
                'NEXT 24 HOURS',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.82),
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
          // v1.2.47: the strip starts 10px under the heading (was 16).
          const SizedBox(height: 10),
          SizedBox(
            height: 102,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: hours.length,
              itemBuilder: (context, i) {
                final h = hours[i];
                // v1.2.50: the "Now" hour (first item) gets the
                // sidebar's `.hour.now` pill highlight — cyan-tinted
                // gradient fill, 1px cyan border, inner top
                // highlight, radius 16. All other hours stay plain.
                // Every item carries the sidebar `.hour` padding
                // (6px top, 2px bottom) so the labels stay aligned.
                final isNow = i == 0;
                return Container(
                  key: ValueKey('hourly-item-$i'),
                  // v1.2.47: 62px items, 4px gaps (was 64 / 8).
                  width: 62,
                  margin: const EdgeInsets.only(right: 4),
                  padding: const EdgeInsets.fromLTRB(0, 6, 0, 2),
                  decoration: isNow
                      ? BoxDecoration(
                          gradient: LinearGradient(
                            // CSS 160deg: from top-left toward
                            // bottom-right.
                            begin: const Alignment(-0.34, -0.94),
                            end: const Alignment(0.34, 0.94),
                            colors: [
                              AuroraColors.cyan.withValues(alpha: 0.34),
                              Colors.white.withValues(alpha: 0.12),
                            ],
                          ),
                          border: Border.all(
                            color:
                                AuroraColors.cyan.withValues(alpha: 0.6),
                          ),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.white.withValues(alpha: 0.4),
                              offset: const Offset(0, 1),
                              blurRadius: 0,
                              blurStyle: BlurStyle.inner,
                            ),
                          ],
                        )
                      : null,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        formatHourLabel(h.time, isNow: i == 0),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.95),
                          fontSize: 14.5,
                        ),
                      ),
                      WeatherIcon(
                        conditionText: h.conditionText,
                        iconUrl: h.conditionIcon,
                        size: 27,
                      ),
                      Text(
                        formatTemp(h.tempC, widget.unit),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _dailyCard(WeatherData w) {
    final days = _showAllDays ? w.daily : w.daily.take(5).toList();
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // v1.2.10: animated calendar (was a static calendar icon),
              // cyan as before.
              AnimatedAppIcon(
                asset: 'assets/animations/calendar.json',
                size: 20,
                color: AuroraColors.cyan,
              ),
              SizedBox(width: 8),
              Text(
                // v1.2.47: uppercase heading (see the hourly card).
                // v1.2.50: back to 7 days (was 3 under the v1.2.46
                // Free-plan change; the account's 7-day trial
                // makes days=7 work again).
                'NEXT 7 DAYS',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.82),
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...days.asMap().entries.map((e) {
            final i = e.key;
            final d = e.value;
            return Container(
              // v1.2.47: a hairline divider above every row (the
              // sidebar's `.day-row` border-top, white 0.14) — the
              // rows had no dividers at all.
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                ),
              ),
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                children: [
                  SizedBox(
                    // v1.2.47: 74px day column, 16.5px label.
                    width: 74,
                    child: Text(
                      formatDayLabel(d.date, isToday: i == 0),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16.5,
                      ),
                    ),
                  ),
                  WeatherIcon(
                    conditionText: d.conditionText,
                    iconUrl: d.conditionIcon,
                    size: 24,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      d.conditionText,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.92),
                        fontSize: 15.5,
                      ),
                    ),
                  ),
                  Text(
                    '${formatTemp(d.minTempC, widget.unit)} / ${formatTemp(d.maxTempC, widget.unit)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16.5,
                    ),
                  ),
                ],
              ),
            );
          }),
          // v1.2.47: the More button is a centred 62%-wide pill —
          // 15px weight 700, radius 999, padding 11px 0, margin 12px
          // above — not a full-width button (the sidebar's
          // `.more-btn`).
          const SizedBox(height: 12),
          Center(
            child: FractionallySizedBox(
              widthFactor: 0.62,
              child: TextButton(
                style: TextButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                ),
                onPressed: () =>
                    setState(() => _showAllDays = !_showAllDays),
                child: Text(
                  _showAllDays ? 'Less' : 'More',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailsGrid(WeatherData w) {
    // v1.2.47: two IntrinsicHeight rows, NOT a fixed-aspect GridView.
    // The sidebar's `.grid2` rows are auto height: each row grows to
    // its tallest card (min 168px) — the AQI card's big value + suffix
    // wraps to two lines and its note to three, so its row is ~196px
    // on a 390px phone. A fixed aspect ratio (1.0, then 0.85) either
    // clipped that card or left the other rows too tall; IntrinsicHeight
    // rows size to content exactly like the CSS grid, and they also
    // absorb the wider test font instead of overflowing in tests.
    final cards = <Widget>[
      _detailCard(
        // v1.2.9: animated umbrella (was cloudy_snowing).
        icon: const AnimatedAppIcon(
          asset: 'assets/animations/umbrella.json',
          size: 20,
          color: AuroraColors.cyan,
        ),
        title: 'PRECIPITATION',
        big: w.precipMm.toStringAsFixed(1),
        bigSuffix: ' mm',
        note: w.precipMm == 0
            ? 'Dry weather, no precipitation'
            : 'Rain expected today',
      ),
      _detailCard(
        // v1.2.9: animated wind (was the air icon).
        icon: const AnimatedAppIcon(
          asset: 'assets/animations/wind.json',
          size: 20,
          color: AuroraColors.cyan,
        ),
        title: 'WIND',
        big: '${_beaufort(w.windKph)}',
        bigSuffix: ' ${w.windDir}  |  ${w.windKph.toStringAsFixed(1)} km/h',
        note: windAdvice(w.windKph),
      ),
      _detailCard(
        // v1.2.22: the leaf now sways gently in code (AnimatedLeafIcon)
        // — same slow swing style as the clothing icon; the leaf glyph,
        // cyan colour and size 20 are unchanged.
        icon: const AnimatedLeafIcon(
          size: 20,
          color: AuroraColors.cyan,
        ),
        title: 'AIR QUALITY',
        big: widget.isDemo
            ? '${SampleData.demoAqiNumber}'
            : (w.aqiUsEpaIndex?.toString() ?? '—'),
        // v1.2.18: the AQI number is dimensionless, so its unit label
        // is "AQI" (e.g. "231 AQI"), like Wind's "2.8 km/h".
        // v1.2.48: the FULL quality text — the demo value was
        // hard-coded as the truncated literal 'Heavy poll…' (the
        // user's screenshot showed "231 AQI | Heavy poll...").
        // aqiLabel(null) already returns 'Heavy pollution' for the
        // demo data, so the suffix is now just the label. The
        // separator + label are joined with non-breaking spaces
        // (\u00A0) so they wrap to the next line TOGETHER, like the
        // sidebar's `.big-stat .tail` inline-flex — the "|" never
        // strands at the end of the value's line.
        bigSuffix:
            ' AQI  |\u00A0${(widget.isDemo ? 'Heavy pollution' : aqiLabel(w.aqiUsEpaIndex)).replaceAll(' ', '\u00A0')}',
        note: 'Avoid outdoor activities, wear a mask when going outside',
      ),
      _detailCard(
        // v1.2.11: animated sun for UV, cyan.
        icon: const AnimatedAppIcon(
          asset: 'assets/animations/sun.json',
          size: 20,
          color: AuroraColors.cyan,
        ),
        title: 'UV',
        big: w.uv.round().toString(),
        bigSuffix: '  |  ${uvLabel(w.uv)}',
        note: w.uv <= 2
            ? 'No protection needed'
            : 'Sun protection recommended',
      ),
    ];
    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: cards[0]),
              const SizedBox(width: 14),
              Expanded(child: cards[1]),
            ],
          ),
        ),
        const SizedBox(height: 14),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: cards[2]),
              const SizedBox(width: 14),
              Expanded(child: cards[3]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _detailCard({
    required Widget icon,
    required String title,
    required String big,
    required String bigSuffix,
    required String note,
  }) {
    return GlassCard(
      // v1.2.47: card padding 18 (was 16, the sidebar's `.card`).
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              icon,
              // v1.2.47: 8px icon-title gap (the `.card h2` gap).
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    // v1.2.47: detail titles are the uppercase `.card
                    // h2` — 14px, weight 700, letter-spacing 0.6,
                    // white 0.82 (was 16px plain).
                    color: Colors.white.withValues(alpha: 0.82),
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
          // v1.2.47: the big value sits 10px under the title (was 12).
          const SizedBox(height: 10),
          RichText(
            text: TextSpan(
              children: [
                TextSpan(
                  text: big,
                  style: const TextStyle(
                    color: Colors.white,
                    // v1.2.47: the big value is 42px, weight 400,
                    // height 1.05 (was 34 / 300) — the sidebar's
                    // `.big-stat`.
                    fontSize: 42,
                    fontWeight: FontWeight.w400,
                    height: 1.05,
                  ),
                ),
                TextSpan(
                  text: bigSuffix,
                  style: const TextStyle(
                    color: Colors.white,
                    // v1.2.47: the unit/quality is 17px (was 14).
                    fontSize: 17,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          Text(
            note,
            style: TextStyle(
              // v1.2.47: the footnote is 14px, line-height 1.45,
              // white 0.88 (was 13 / 1.35 / white) — the sidebar's
              // `.foot`.
              color: Colors.white.withValues(alpha: 0.88),
              fontSize: 14,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _humiditySunRow(WeatherData w) {
    // v1.2.56: at night, while the moon is up, the SUN card shows a
    // small moon on its arc instead of the sun (see the arc Stack
    // below). Computed once here for the whole row.
    final moonProg = sunCardMoonProgress(
      now: DateTime.now(),
      sunrise: w.sunrise,
      sunset: w.sunset,
      moonrise: w.moonrise,
      moonset: w.moonset,
    );
    // v1.2.58: the header is the MOON card at night (icon + title),
    // the SUN card by day. Night alone decides — unlike the arc moon
    // above, which also needs the moon to be up.
    final night = isNight(
      now: DateTime.now(),
      sunrise: w.sunrise,
      sunset: w.sunset,
    );
    // v1.2.54: IntrinsicHeight + stretch, like _detailsGrid — the
    // sidebar's `.grid2` rows stretch both cards to the tallest one
    // (min 168px). The SUN card is now content-height (its arc is a
    // 200:84 aspect box plus the sun-times icons), so the row height
    // comes from it and the Humidity card stretches, its Spacer pushing
    // the footnote down — exactly like the sidebar's
    // `.foot { margin-top: auto }`.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        Expanded(
          child: GlassCard(
            // v1.2.47: card padding 18 (was 16).
            padding: const EdgeInsets.all(18),
            // v1.2.54: no fixed height any more — the row stretches
            // this card to the SUN card's height (see _humiditySunRow).
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      // v1.2.9: animated droplet (was water_drop_outlined).
                      // v1.2.14: cyan, like every other dark-screen icon.
                      const AnimatedAppIcon(
                        asset: 'assets/animations/droplet.json',
                        size: 20,
                        color: AuroraColors.cyan,
                      ),
                      SizedBox(width: 8),
                      Text(
                        // v1.2.47: uppercase `.card h2` (see _detailCard).
                        'HUMIDITY',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.82),
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${w.humidity}%',
                    style: const TextStyle(
                      color: Colors.white,
                      // v1.2.47: 42px, weight 400 (was 38 / 300) — the
                      // sidebar's `.big-stat`.
                      fontSize: 42,
                      fontWeight: FontWeight.w400,
                      height: 1.05,
                    ),
                  ),
                  const Spacer(),
                  const Text(
                    'Dry air, remember to stay hydrated',
                    style: TextStyle(
                      // v1.2.47: 14px / 1.45 / white 0.88 (see _detailCard).
                      color: Color(0xE0FFFFFF),
                      fontSize: 14,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: GlassCard(
            padding: const EdgeInsets.all(18),
            // v1.2.54: no fixed height any more — the card sizes to
            // its content (see _humiditySunRow); the arc is a 200:84
            // aspect box, exactly like the sidebar's SVG.
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // v1.2.54: cyan 21px, the sidebar's
                    // `.card h2 .ua-icon` (was amber 20px — the
                    // screenshot's header icon is cyan, like every
                    // other card header icon).
                    // v1.2.58: at night the header is the moon icon +
                    // 'MOON'; by day the sunrise icon + 'SUN' exactly
                    // as before. The sun-times row below keeps its own
                    // sunrise/sunset icons in both cases.
                    AnimatedAppIcon(
                      asset: night
                          ? 'assets/animations/moon.json'
                          : 'assets/animations/sunrise.json',
                      size: 21,
                      color: AuroraColors.cyan,
                    ),
                    SizedBox(width: 8),
                    Text(
                      // v1.2.47: uppercase `.card h2` (see _detailCard).
                      night ? 'MOON' : 'SUN',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.82),
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
                // v1.2.54: 10px = h2 margin-bottom 6 + .sun-arc
                // margin-top 4.
                const SizedBox(height: 10),
                // v1.2.56: at night, while the moon is up, a small
                // MoonPhase travels the same arc (the sidebar's
                // SUN-card moon) and the sun disc is hidden; by day,
                // or with the moon down, the sun stays (resting dimmed
                // below the horizon at night — v1.2.15). The moon is
                // centred on the arc by SunCardMoonLayout (see
                // weather_widgets.dart): Align would offset it, and
                // LayoutBuilder cannot live under this row's
                // IntrinsicHeight.
                Stack(
                  key: const ValueKey('sun-arc-stack'),
                  clipBehavior: Clip.none,
                  children: [
                    AspectRatio(
                      aspectRatio: 200 / 84,
                      child: CustomPaint(
                        // v1.2.15: sun position follows the current time
                        // between sunrise and sunset (was a fixed 0.85,
                        // parked near the sunset end all day).
                        painter: SunArcPainter(
                          progress: sunArcProgress(
                            now: DateTime.now(),
                            sunrise: w.sunrise,
                            sunset: w.sunset,
                          ),
                          showSun: moonProg == null,
                        ),
                        child: Container(),
                      ),
                    ),
                    if (moonProg != null)
                      Positioned.fill(
                        child: CustomSingleChildLayout(
                          delegate: SunCardMoonLayout(
                            progress: moonProg,
                            moonSize: sunCardMoonSize,
                          ),
                          child: MoonPhase(
                            phase: w.moonPhase,
                            size: sunCardMoonSize,
                          ),
                        ),
                      ),
                  ],
                ),
                // v1.2.54: .sun-times margin-top 2.
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // v1.2.54: the sunrise icon above the time —
                          // the sidebar's `.sun-times .ua-sun` (22px
                          // cyan, margin-bottom 5). The Flutter card
                          // had no icons here at all.
                          const AnimatedAppIcon(
                            asset: 'assets/animations/sunrise.json',
                            size: 22,
                            color: AuroraColors.cyan,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            w.sunrise
                                .replaceAll(' AM', '')
                                .replaceAll(' am', ''),
                            style: const TextStyle(
                              color: Colors.white,
                              // v1.2.47: 19px, weight 500 (was 18) —
                              // the sidebar's `.sun-times .st b`.
                              fontSize: 19,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            // v1.2.47: 13.5px ink-dim (was 13 white70)
                            // and the sidebar's "· sunrise" suffix.
                            // maxLines 2: on a phone this is one
                            // line; the test font renders every glyph
                            // ~1em wide, so the label wraps instead
                            // of overflowing the narrow card.
                            'am · sunrise',
                            maxLines: 2,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.78),
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          // v1.2.54: the sunset icon above the time
                          // (see the sunrise icon on the left).
                          const AnimatedAppIcon(
                            asset: 'assets/animations/sunset.json',
                            size: 22,
                            color: AuroraColors.cyan,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            w.sunset
                                .replaceAll(' PM', '')
                                .replaceAll(' pm', ''),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            'pm · sunset',
                            maxLines: 2,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.78),
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        ],
      ),
    );
  }

  Widget _lifeIndexCard(WeatherData w) {
    final items = buildLifeIndex(
      tempC: w.tempC,
      uv: w.uv,
      humidity: w.humidity,
      windKph: w.windKph,
      precipMm: w.precipMm,
      conditionText: w.conditionText,
    );
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // v1.2.23: the header umbrella now sways gently in code
              // (AnimatedUmbrellaIcon); glyph, colour and size as before.
              AnimatedUmbrellaIcon(
                size: 20,
                color: AuroraColors.cyan,
              ),
              SizedBox(width: 8),
              Text(
                // v1.2.47: uppercase heading (see the hourly card).
                'LIFE INDEX',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.82),
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
          // v1.2.47: the grid starts 16px under the heading (was 20).
          const SizedBox(height: 16),
          // v1.2.47: three IntrinsicHeight rows, NOT a fixed-aspect
          // GridView — the sidebar's `.life-grid` rows are auto
          // height (icon + text, ~82px on a phone). A fixed aspect
          // (1.35, then 1.5) clipped the longest texts ("Wear light,
          // breathable clothing, strict sun protection", 57 chars)
          // under the wider test font; IntrinsicHeight rows size to
          // content exactly like the CSS grid.
          ...[
            for (var r = 0; r < 3; r++)
              Padding(
                padding: EdgeInsets.only(top: r == 0 ? 0 : 26),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _lifeIndexItem(items[r * 2])),
                      const SizedBox(width: 18),
                      Expanded(child: _lifeIndexItem(items[r * 2 + 1])),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  /// One Life Index cell: the icon (animated, cyan, 31px) above its
  /// centred text (14.5px, line-height 1.45, white 0.94), 9px apart
  /// (v1.2.47 — the sidebar's `.life-item`).
  Widget _lifeIndexItem(LifeIndexItem item) {
    // v1.2.11: Life Index icons animated (cyan, as before).
    // 'clothing' has no useAnimations icon, so the checkroom glyph
    // is animated in code (AnimatedClothingIcon sways it gently);
    // 'mosquito' has no match either and keeps its static Material
    // icon.
    final icon = item.iconKey == 'clothing'
        ? const AnimatedClothingIcon(
            size: 31,
            color: AuroraColors.cyan,
          )
        : () {
            final animationAsset = lifeIndexAnimationAsset(item.iconKey);
            return animationAsset != null
                ? AnimatedAppIcon(
                    asset: animationAsset,
                    size: 31,
                    color: AuroraColors.cyan,
                  )
                : Icon(
                    lifeIndexIcon(item.iconKey),
                    color: AuroraColors.cyan,
                    size: 31,
                  );
          }();
    return Column(
      children: [
        icon,
        const SizedBox(height: 9),
        Text(
          item.text,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.94),
            fontSize: 14.5,
            height: 1.45,
          ),
        ),
      ],
    );
  }

  Widget _moreRow(WeatherData w) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text(
          'More',
          style: TextStyle(color: Colors.white, fontSize: 17),
        ),
        trailing: const Icon(Icons.chevron_right, color: Colors.white),
        onTap: () => _showMoreDetails(w),
      ),
    );
  }

  void _showMoreDetails(WeatherData w) {
    // v1.2.52: rebuilt in the app's own glass-card language (the old
    // default AlertDialog was a flat dark box whose Colors.black54
    // icons were barely visible on the dark background — the user's
    // screenshot). Same 6 rows + Close, only the look + icons change:
    // GlassCard (radius 28, blur 22, white 0.12 fill, white 0.25
    // border) with cyan animated icons at 0.5x. Pressure uses
    // activity.json — the catalog has NO gauge/pressure icon, so the
    // pulsing measurement line is the closest match.
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: GlassCard(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'More details',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              _moreDetailRow(
                'assets/animations/thermometer.json',
                'Feels like: ${formatTemp(w.feelsLikeC, widget.unit)}',
              ),
              _moreDetailRow(
                'assets/animations/visibility.json',
                'Visibility: ${w.visKm.toStringAsFixed(1)} km',
              ),
              _moreDetailRow(
                'assets/animations/activity.json',
                'Pressure: ${w.pressureMb.toStringAsFixed(0)} mb',
              ),
              _moreDetailRow(
                'assets/animations/cloud.json',
                'Cloud cover: ${w.cloud}%',
              ),
              _moreDetailRow(
                'assets/animations/wind.json',
                'Wind: ${w.windKph.toStringAsFixed(1)} km/h ${w.windDir}',
              ),
              _moreDetailRow(
                'assets/animations/map-pin.json',
                'Location: ${w.locationName}, ${w.region}, ${w.country}',
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _moreDetailRow(String asset, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          AnimatedAppIcon(asset: asset, size: 20, color: AuroraColors.cyan),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }
}

/// Home background (v1.2.0): full-screen photo chosen by temperature and
/// condition, crossfading on change, with a dark scrim for readability
/// (v1.2.47: NO aurora blobs over the photo — the sidebar hides its
/// blobs whenever a photo is present). When there is no weather yet,
/// or the photo fails to load (offline), the Aurora gradient shows.
///
/// v1.2.27: at night (before sunrise / after sunset) a night photo is
/// shown instead. A 5-minute timer re-checks day/night so the photo
/// switches at sunset/sunrise by itself, without restarting the app.
/// The timer is cancelled in dispose (a pending timer fails widget tests).
class _DynamicBackground extends StatefulWidget {
  final WeatherData? weather;
  final Widget child;

  /// v1.2.60: true while the user is scrolling Home — the Ken Burns
  /// zoom freezes so the scroll stays smooth (see HomeScreen).
  final bool kenBurnsPaused;

  const _DynamicBackground({
    required this.weather,
    required this.child,
    this.kenBurnsPaused = false,
  });

  @override
  State<_DynamicBackground> createState() => _DynamicBackgroundState();
}

class _DynamicBackgroundState extends State<_DynamicBackground> {
  Timer? _dayNightTimer;

  @override
  void initState() {
    super.initState();
    _dayNightTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) {
        if (mounted) setState(() {});
      },
    );
  }

  @override
  void dispose() {
    _dayNightTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.weather;
    if (w == null) return AuroraBackground(child: widget.child);
    final now = DateTime.now();
    final bg = backgroundFor(
      tempC: w.tempC,
      conditionText: w.conditionText,
      now: now,
      sunrise: w.sunrise,
      sunset: w.sunset,
    );
    // v1.2.37: the moon is back on its nightly arc (v1.2.34) — it
    // leaves the hero and floats again. Reuses the retained
    // moonProgress / moonArcPosition helpers (moonSize 84, per the
    // latest spec). Shown only at night while the moon is up
    // (progress != null); hidden before moonrise / after moonset.
    // The 5-minute timer above re-runs this build, so the moon
    // drifts across the sky on its own.
    final progress = moon_phase.moonProgress(
      now: now,
      moonrise: w.moonrise,
      moonset: w.moonset,
    );
    return Stack(
      children: [
        Positioned.fill(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 800),
            // v1.2.26: slow Ken Burns zoom (1.0 → 1.12 → 1.0, 20 s loop)
            // on the photo; the 800 ms crossfade above still owns the
            // change between photos.
            child: KenBurns(
              key: ValueKey(bg.imageUrl),
              paused: widget.kenBurnsPaused,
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
        // Dark scrim (v1.2.47): the sidebar's `.bg-scrim` —
        // rgba(10, 12, 38) at 46% top → 30% at 38% → 52% bottom
        // (was black 55% / 25% / 65% at 0% / 50% / 100%).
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
        // v1.2.47: NO aurora blobs over a photo — the sidebar hides
        // its blobs whenever a photo is present (`.sky.has-photo`).
        // When the photo fails to load, the errorBuilder above shows
        // AuroraBackground, which carries its own blobs, so the
        // no-photo state still has them.
        // The moon paints BELOW the content (before widget.child in
        // this Stack), so it never covers text — at mid-night it
        // slides behind the hero instead of over it (v1.2.34).
        // v1.2.38 layering guarantee (the user asked: when the moon
        // crosses the cloud icon it must go BEHIND it and never move
        // it): this overlay is a Positioned child of THIS background
        // Stack, listed before widget.child — Stack paints children
        // in order, so the moon always paints underneath the hero
        // content, and a Positioned child can never shift the hero's
        // layout. Verified by the layering test in
        // test/widget_test.dart (moon subtree before the SafeArea
        // subtree; hero icon rect identical moon or no moon).
        if (progress != null && bg.isNight) _moonOverlay(w, progress),
        widget.child,
      ],
    );
  }

  /// The floating moon + its phase label, travelling the nightly arc
  /// (v1.2.37): the MoonPhase widget (84px, all v1.2.36 fixes kept —
  /// HD 600px photo, circle clip, FilterQuality.high, navy dim ~10%)
  /// at the arc position, with the phase label ("Last Quarter ·
  /// 45% lit") travelling with it — v1.2.39: the label is now 10px
  /// ABOVE the moon (was below it), centred over it, at the user's
  /// request. The moon itself stays exactly on the arc: the overlay
  /// is still positioned at pos.top, and the label is placed above
  /// the 84px moon box (negative top, Stack clip is none), so the
  /// moon's rect is unchanged. v1.2.47: the arc sits lower again
  /// (baseTop 148, peak top 92 — the sidebar's values) and the label
  /// is 11px, weight 600, ink-dim (was 12 / 500 / white 0.85). The
  /// label is wider than the moon, so it sits in a 220px-wide box
  /// centred over it (v1.2.48: clamped to the screen edges, so it
  /// can never touch or clip past them), so it never wraps; its
  /// height is fixed at 15px (11px text at height 1.2 = 13.2px)
  /// so the 10px gap above the moon is exact.
  Widget _moonOverlay(WeatherData w, double progress) {
    final screenWidth = MediaQuery.of(context).size.width;
    final pos = moon_phase.moonArcPosition(
      progress: progress,
      width: screenWidth,
      moonSize: 84,
    );
    const labelWidth = 220.0;
    const labelHeight = 15.0;
    // v1.2.48: the label is clamped horizontally so it never clips
    // at the screen edge (see moonLabelLeft in moon_phase.dart).
    // The moon itself stays exactly on the arc — only the label
    // shifts inwards. The sidebar does not clamp its label; this is
    // a strict improvement on top of the same arc.
    final labelLeft = moon_phase.moonLabelLeft(
      moonLeft: pos.left,
      width: screenWidth,
    );
    return Positioned(
      left: pos.left,
      top: pos.top,
      child: SizedBox(
        width: 84,
        height: 84,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            MoonPhase(
              key: const ValueKey('hero-moon'),
              phase: w.moonPhase,
              size: 84,
            ),
            Positioned(
              // v1.2.60: lift the label clear of the header region
              // line when the low moon would put it on top of the
              // region text (see moonLabelTop). The top is relative
              // to the 84px moon box, so subtract the moon's top.
              // The label stays above the moon and the moon stays
              // exactly on the arc — only the gap grows.
              top: moon_phase.moonLabelTop(
                    moonTop: pos.top,
                    paddingTop: MediaQuery.paddingOf(context).top,
                  ) -
                  pos.top,
              // Label left is relative to the 84px moon box.
              left: labelLeft - pos.left,
              width: labelWidth,
              height: labelHeight,
              child: Text(
                '${moon_phase.moonPhaseName(w.moonPhase)} · ${w.moonIllumination}% lit',
                textAlign: TextAlign.center,
                style: TextStyle(
                  // v1.2.47: 11px, weight 600, ink-dim (was 12 / 500
                  // / white 0.85) — the sidebar's `.moon-phase-label`.
                  color: Colors.white.withValues(alpha: 0.78),
                  fontSize: 11,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
