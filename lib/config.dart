/// App-wide configuration.
///
/// The WeatherAPI.com key is NEVER hardcoded here. Pass it at build/run time:
///   flutter run --dart-define=WEATHER_API_KEY=YOUR_KEY
///   flutter build apk --dart-define=WEATHER_API_KEY=YOUR_KEY
/// Without a key the app runs on built-in demo (sample) data and shows a
/// "Demo data" chip, so the UI is fully usable before the key arrives.
class Config {
  static const apiKey = String.fromEnvironment(
    'WEATHER_API_KEY',
    defaultValue: '',
  );

  static bool get hasApiKey => apiKey.isNotEmpty;

  static const String weatherApiBase = 'https://api.weatherapi.com/v1';
  static const String appName = 'Weather';
  static const String appVersion = '1.2.61';
  static const int appBuildNumber = 62;

  /// Weather cache is considered fresh for this long.
  static const Duration cacheTtl = Duration(minutes: 30);
}
