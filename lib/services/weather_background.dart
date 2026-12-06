// Dynamic background photo — the home-screen photo changes with the
// temperature and condition, like the Cultiveq reference (golden field
// behind a hot 32°C day). Pure function, unit-tested.
//
// Photos are direct Pexels URLs (images.pexels.com), picked by the user
// from pexels.com on 2026-12-02. Every URL used here was verified with
// curl to return HTTP 200 on 2026-12-02.

class WeatherBackground {
  /// Direct Pexels image URL (1080px wide).
  final String imageUrl;

  /// Short human label, e.g. "Hot & Sunny".
  final String label;

  /// True when this is a night photo — callers show the drawn moon
  /// overlay (v1.2.28) only then; day photos never get a moon.
  final bool isNight;

  const WeatherBackground({
    required this.imageUrl,
    required this.label,
    this.isNight = false,
  });
}

const _pexelsQuery = '?auto=compress&w=1080';

// Verified Pexels photo URLs (HTTP 200, checked 2026-12-02).
const _hotGoldenField =
    'https://images.pexels.com/photos/11987205/pexels-photo-11987205.jpeg$_pexelsQuery'; // golden wheat field at sunset
const _warmGreenHills =
    'https://images.pexels.com/photos/32905475/pexels-photo-32905475/free-photo-of-rolling-hills-landscape-under-blue-sky.jpeg$_pexelsQuery'; // sunny green rolling hills
const _mildClearLake =
    'https://images.pexels.com/photos/40506053/pexels-photo-40506053/free-photo-of-idyllic-mountain-lake-in-saty-kazakhstan.jpeg$_pexelsQuery'; // turquoise mountain lake
const _coolSunny =
    'https://images.pexels.com/photos/17070425/pexels-photo-17070425/free-photo-of-view-of-a-hill.jpeg$_pexelsQuery'; // sunlit green hillside
const _cloudySky =
    'https://images.pexels.com/photos/2121347/pexels-photo-2121347.jpeg$_pexelsQuery'; // dramatic cloudy sky
const _coldFrosty =
    'https://images.pexels.com/photos/29902980/pexels-photo-29902980/free-photo-of-frost-covered-trees-in-winter-landscape-in-minnesota.jpeg$_pexelsQuery'; // frost-covered trees
const _freezingSnow =
    'https://images.pexels.com/photos/18199328/pexels-photo-18199328/free-photo-of-snowstorm-over-the-asian-culture-center-in-gwangju.jpeg$_pexelsQuery'; // heavy snowfall
const _rainy =
    'https://images.pexels.com/photos/5135437/pexels-photo-5135437.jpeg$_pexelsQuery'; // raindrops on window
const _snowy =
    'https://images.pexels.com/photos/30499279/pexels-photo-30499279/free-photo-of-sunlight-filtering-through-snowy-forest.jpeg$_pexelsQuery'; // sunlight in snowy forest
const _mistyHills =
    'https://images.pexels.com/photos/4316213/pexels-photo-4316213.jpeg$_pexelsQuery'; // misty forested hills

// Night photos (v1.2.27) — shown when it is night at the location
// (before sunrise / after sunset), condition first like the day photos.
// All four curl-verified HTTP 200 on 2026-12-02.
const _clearNight =
    'https://images.pexels.com/photos/998641/pexels-photo-998641.jpeg$_pexelsQuery'; // starry sky (Francesco Ungaro)
const _cloudyNight =
    'https://images.pexels.com/photos/1019991/pexels-photo-1019991.jpeg$_pexelsQuery'; // dark storm clouds, NO moon (eberhard grossgasteiger) — v1.2.29: replaced 11583711, which had a full moon baked in and doubled the drawn moon
const _rainyNight =
    'https://images.pexels.com/photos/16053735/pexels-photo-16053735.jpeg$_pexelsQuery'; // rainy street at night (David Gari)
const _snowyNight =
    'https://images.pexels.com/photos/30818618/pexels-photo-30818618.jpeg$_pexelsQuery'; // snow-covered park at night (Ahmed)

/// True when [now] is night at the location: before its sunrise or at
/// / after its sunset. Times are WeatherAPI strings like '6:48 AM' /
/// '5:10 PM'. Returns false (day) when either time cannot be parsed
/// or sunset is not after sunrise. Pure function, unit-tested.
bool isNight({
  required DateTime now,
  required String sunrise,
  required String sunset,
}) {
  final rise = _timeToMinutes(sunrise);
  final set = _timeToMinutes(sunset);
  if (rise == null || set == null || set <= rise) return false;
  final nowMinutes = now.hour * 60 + now.minute;
  return nowMinutes < rise || nowMinutes >= set;
}

int? _timeToMinutes(String s) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})\s*([AaPp][Mm])$')
      .firstMatch(s.trim());
  if (m == null) return null;
  var hour = int.parse(m.group(1)!);
  final minute = int.parse(m.group(2)!);
  final isPm = m.group(3)!.toUpperCase() == 'PM';
  if (hour < 1 || hour > 12 || minute > 59) return null;
  if (isPm && hour != 12) hour += 12;
  if (!isPm && hour == 12) hour = 0;
  return hour * 60 + minute;
}

/// Picks the background photo for [tempC] and [conditionText].
///
/// Condition wins over temperature: rain at 32°C is still rainy, snow
/// at 25°C is still snowy. Otherwise the temperature bands decide, and
/// a clear/sunny (or overcast/cloudy) condition picks the sunny (or
/// cloudy) photo for that band when the band is above 10°C.
///
/// v1.2.27: night. When [now], [sunrise] and [sunset] are all given and
/// it is night at the location, a night photo is picked instead —
/// condition first (rain / snow / cloudy / clear). Without the three
/// time values the day photo is picked, so existing callers and tests
/// that pass no times are unaffected.
WeatherBackground backgroundFor({
  required double tempC,
  required String conditionText,
  DateTime? now,
  String? sunrise,
  String? sunset,
}) {
  final c = conditionText.toLowerCase();

  // 0 — Night (condition first, like the day overrides).
  if (now != null &&
      sunrise != null &&
      sunrise.isNotEmpty &&
      sunset != null &&
      sunset.isNotEmpty &&
      isNight(now: now, sunrise: sunrise, sunset: sunset)) {
    if (c.contains('rain') ||
        c.contains('drizzle') ||
        c.contains('shower') ||
        c.contains('thunder')) {
      return const WeatherBackground(
        imageUrl: _rainyNight,
        label: 'Rainy Night',
        isNight: true,
      );
    }
    if (c.contains('snow') ||
        c.contains('sleet') ||
        c.contains('ice') ||
        c.contains('blizzard')) {
      return const WeatherBackground(
        imageUrl: _snowyNight,
        label: 'Snowy Night',
        isNight: true,
      );
    }
    if (c.contains('fog') ||
        c.contains('mist') ||
        c.contains('haze') ||
        c.contains('cloud') ||
        c.contains('overcast')) {
      return const WeatherBackground(
        imageUrl: _cloudyNight,
        label: 'Cloudy Night',
        isNight: true,
      );
    }
    return const WeatherBackground(
      imageUrl: _clearNight,
      label: 'Clear Night',
      isNight: true,
    );
  }
  // 1 — Condition overrides (any temperature).
  if (c.contains('rain') ||
      c.contains('drizzle') ||
      c.contains('shower') ||
      c.contains('thunder')) {
    return const WeatherBackground(
      imageUrl: _rainy,
      label: 'Rainy',
    );
  }
  if (c.contains('snow') ||
      c.contains('sleet') ||
      c.contains('ice') ||
      c.contains('blizzard')) {
    return const WeatherBackground(
      imageUrl: _snowy,
      label: 'Snowy',
    );
  }
  if (c.contains('fog') || c.contains('mist') || c.contains('haze')) {
    return const WeatherBackground(
      imageUrl: _mistyHills,
      label: 'Misty',
    );
  }

  final sunny =
      c.contains('sun') || c.contains('clear') || c.contains('fair');
  final cloudy = c.contains('cloud') || c.contains('overcast');

  // 2 — Temperature bands.
  if (tempC >= 30) {
    return const WeatherBackground(
      imageUrl: _hotGoldenField,
      label: 'Hot & Sunny',
    );
  }
  if (tempC >= 25) {
    return const WeatherBackground(
      imageUrl: _warmGreenHills,
      label: 'Warm & Sunny',
    );
  }
  if (tempC >= 20) {
    if (cloudy) {
      return const WeatherBackground(
        imageUrl: _cloudySky,
        label: 'Mild & Cloudy',
      );
    }
    return const WeatherBackground(
      imageUrl: _mildClearLake,
      label: 'Mild & Clear',
    );
  }
  if (tempC >= 10) {
    if (cloudy) {
      return const WeatherBackground(
        imageUrl: _cloudySky,
        label: 'Cool & Cloudy',
      );
    }
    return WeatherBackground(
      imageUrl: sunny ? _coolSunny : _cloudySky,
      label: sunny ? 'Cool & Sunny' : 'Cool & Cloudy',
    );
  }
  if (tempC >= 0) {
    return const WeatherBackground(
      imageUrl: _coldFrosty,
      label: 'Cold & Frosty',
    );
  }
  return const WeatherBackground(
    imageUrl: _freezingSnow,
    label: 'Freezing Snow',
  );
}
