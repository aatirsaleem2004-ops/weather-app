# Weather App

A beautiful Flutter weather app with live data from [WeatherAPI.com](https://www.weatherapi.com/), an aurora-glass UI, and a local SQLite database for favourites, recent searches, settings, and caching.

<p>
  <img src="assets/icon/app_icon.png" alt="Weather App icon" width="120">
</p>

## Screenshots

| Home | Map | Locations | Settings |
| --- | --- | --- | --- |
| <img src="screenshots/home.jpg" width="150" alt="Home"> | <img src="screenshots/map.jpg" width="150" alt="Map"> | <img src="screenshots/locations.jpg" width="150" alt="Locations"> | <img src="screenshots/settings.jpg" width="150" alt="Settings"> |

Home, scrolled down — the 7-day forecast:

<img src="screenshots/home-7days.jpg" width="150" alt="Home — Next 7 Days">

## Features

- **Live weather** — current temperature, feels-like, condition, humidity, wind, UV index, visibility, pressure, cloud cover, and precipitation from WeatherAPI.com
- **Hourly forecast** — next 24 hours with a highlighted "Now" pill
- **7-day forecast** — daily highs/lows with an expandable list
- **Sun & Moon** — sunrise/sunset arc with a travelling sun, and a moon-phase disc that travels the same arc at night (with a MOON card header after dark)
- **Interactive map** — free Esri street map; tap anywhere to see that place's weather
- **City search** — search any city, with recent searches and favourite locations
- **Dynamic backgrounds** — the background photo changes with the weather and temperature, day and night, with a slow Ken Burns drift
- **Weather sounds** — gentle condition-based sounds (rain, thunder, wind, birdsong) with a first-tap unlock on web
- **Life Index** — simple daily tips derived from temperature, UV, and humidity
- **Offline-friendly** — responses are cached in SQLite for 30 minutes; without an API key the app shows built-in demo data

## Tech stack

| Area | Choice |
| --- | --- |
| Framework | Flutter (Dart) |
| Weather data | WeatherAPI.com — `forecast.json` (7 days, AQI) + `search.json` |
| Database | SQLite (`sqflite`), 4 tables: favourites, recent searches, settings, weather cache |
| Map | `flutter_map` + free Esri World Street Map tiles |
| Location | `geolocator` (permission flow with a manual-search fallback) |
| Animations | Lottie (`useAnimations` icons, half speed) |
| Sound | `audioplayers` |
| Font | Plus Jakarta Sans (bundled) |

## Getting started

### 1. Get a WeatherAPI key

Sign up at [weatherapi.com](https://www.weatherapi.com/signup.aspx) and copy the API key from your dashboard. The key is **never** stored in the code.

### 2. Run

```bash
flutter pub get
flutter run --dart-define=WEATHER_API_KEY=<your key>
```

### 3. Build an APK

```bash
flutter build apk --release --dart-define=WEATHER_API_KEY=<your key>
```

The APK is created at `build/app/outputs/flutter-apk/app-release.apk`.

> Without a key the app still runs — it shows built-in demo data for Vehari with a "Demo data" chip.

## Project structure

```text
lib/
  main.dart                  App entry, auto-refresh, first-tap audio unlock
  config.dart                API base URL, cache TTL, app version
  theme/app_theme.dart       Aurora-glass theme (indigo → violet → teal)
  models/weather.dart        WeatherData, hourly/daily forecast parsing
  services/
    weather_api.dart         WeatherAPI client + cache/demo fallback
    database_helper*.dart    SQLite (real on mobile/desktop, in-memory on web)
    reverse_geocode.dart     Nearest-city names for GPS coordinates
    weather_background.dart  Temperature/condition → background photo
    weather_sound.dart       Condition → sound file
    moon_phase.dart          Moon phase math, arc position, label layout
  screens/
    permission_screen.dart   Location permission
    home_screen.dart         Home (current weather, hourly, daily, sun/moon)
    map_screen.dart          Interactive map
    search_screen.dart       Locations, favourites, recents
    settings_screen.dart     Units, data/sound toggles, about
  widgets/
    weather_widgets.dart     Glass cards, sun arc, detail grids
    moon_phase_widget.dart   Photo-based moon with exact phase shading
    ken_burns.dart           Slow background drift (pauses while scrolling)
test/                        256 widget + unit tests (`flutter test`)
```

## Tests

```bash
flutter analyze   # must be clean
flutter test      # 256 tests
```

## Screenshots on a real phone

The screenshots above are from the app running on a real phone (v1.2.61). They show demo data — with a valid API key the same screens show live weather for your location.
