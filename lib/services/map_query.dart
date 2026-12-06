/// Helpers for the OpenStreetMap screen — pure, unit-tested.
///
/// The tapped-point query is the same `lat,lon` format the WeatherAPI
/// client uses (`WeatherApi.fetchWeather` builds its `q` the same way),
/// so a pinned point and a searched city go through the same code path.
library;

/// `lat,lon` query string for WeatherAPI, 4 decimals like the API client.
String latLonQuery(double lat, double lon) =>
    '${lat.toStringAsFixed(4)},${lon.toStringAsFixed(4)}';

/// Display label for a tapped point in demo mode (no key → the sample
/// weather has no real name for the point), e.g. "Pinned location 30.05,
/// 72.35".
String pinnedLabel(double lat, double lon) =>
    'Pinned location ${lat.toStringAsFixed(2)}, ${lon.toStringAsFixed(2)}';

/// Coordinates line shown under a place name, e.g.
/// "31.708° N · 74.004° E".
String coordsLabel(double lat, double lon) =>
    '${lat.abs().toStringAsFixed(3)}° ${lat >= 0 ? 'N' : 'S'} · '
    '${lon.abs().toStringAsFixed(3)}° ${lon >= 0 ? 'E' : 'W'}';
