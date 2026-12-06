// Weather sound effects (v1.2.26) — looping ambient audio that matches
// the current weather, driven by the Settings "Weather Background Sound
// Effects" toggle (settings.sound_effects, default ON).
//
// Sounds are real free ambience bundled under assets/sounds/:
//   rain.mp3    — "Heavy Rain" by Daniel Simon, SoundBible (public domain)
//   thunder.mp3 — "2 Minute Thunderstorm" by Mike Koenig, SoundBible
//                 (CC BY 3.0), trimmed to a 60 s loop
//   wind.mp3    — "Wind" by SoundBible (royalty-free)
//   birds.mp3   — "Birds After Rain" by Mike Koenig, SoundBible (CC BY 3.0)
// Rain and thunder were trimmed to 60 s and re-encoded (mono, 96 kbps)
// with a 1 s fade in/out so the loop point is smooth; wind (8 s) and
// birds (18 s) are used as-is. All files were curl-verified HTTP 200
// from soundbible.com before bundling. Total ~2 MB.
//
// v1.2.59: paths are stored RELATIVE to the assets folder
// ('sounds/wind.mp3'), NEVER with the 'assets/' prefix — audioplayers
// prepends 'assets/' itself (setSourceAsset → AudioCache.loadPath →
// fetchToMemory), so 'assets/sounds/wind.mp3' resolved to
// 'assets/assets/sounds/wind.mp3' and failed everywhere (web:
// MEDIA_ELEMENT_ERROR Code 4; mobile the same). The files sit at
// assets/sounds/ in the project; the AssetSource path is relative.
//
// The player only starts after weather has loaded on Home — never
// before the user reaches the Home screen — and stops the moment the
// toggle is switched off. Switching condition switches the sound; the
// same sound keeps looping without restarting.
//
// v1.2.27: on Home the ambience plays for exactly 7 seconds per
// arrival (playForDuration), then fades out and stops; returning to
// Home replays it. v1.2.41: on the Map it plays for exactly 5
// seconds per opening, then fades out and stops — no more
// continuous loop.

import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/widgets.dart';

/// The four bundled ambience tracks.
enum WeatherSound {
  rain('sounds/rain.mp3'),
  thunder('sounds/thunder.mp3'),
  wind('sounds/wind.mp3'),
  birds('sounds/birds.mp3');

  final String assetPath;
  const WeatherSound(this.assetPath);
}

/// Picks the ambience for a WeatherAPI condition text. Pure function,
/// unit-tested (see test/weather_sound_test.dart).
///
/// Condition words win over anything else; anything unrecognised falls
/// back to soft wind — the calmest neutral ambience.
WeatherSound soundForCondition(String conditionText) {
  final c = conditionText.toLowerCase();
  if (c.contains('thunder') || c.contains('lightning')) {
    return WeatherSound.thunder;
  }
  if (c.contains('rain') ||
      c.contains('drizzle') ||
      c.contains('shower')) {
    return WeatherSound.rain;
  }
  if (c.contains('snow') || c.contains('sleet')) {
    return WeatherSound.wind;
  }
  if (c.contains('sun') ||
      c.contains('clear') ||
      c.contains('fair')) {
    return WeatherSound.birds;
  }
  // Cloudy / overcast / fog / mist / haze / unknown: soft wind.
  return WeatherSound.wind;
}

/// Thin wrapper around [AudioPlayer] that loops one ambience track.
///
/// All failures are swallowed — a missing codec or a web autoplay
/// block must never crash the app or block the weather UI.
class WeatherSoundPlayer {
  AudioPlayer? _player;
  WeatherSound? _current;
  Timer? _stopTimer;
  Timer? _fadeTimer;

  /// v1.2.27: how long the ambience plays each time the user arrives
  /// on Home — then it fades out over the last second and stops.
  static const Duration homePreview = Duration(seconds: 7);

  /// v1.2.41: how long the ambience plays each time the user opens
  /// the Map — exactly 5 seconds, then it fades out over the last
  /// second and stops (was a continuous loop before v1.2.41).
  static const Duration mapPreview = Duration(seconds: 5);

  WeatherSoundPlayer({AudioPlayer? player}) : _player = player;

  void _cancelTimers() {
    _stopTimer?.cancel();
    _stopTimer = null;
    _fadeTimer?.cancel();
    _fadeTimer = null;
  }

  /// True when running under `flutter test`. The audioplayers platform
  /// channels have no implementation there, and constructing a real
  /// AudioPlayer makes its EventChannel report the missing plugin via
  /// FlutterError, which fails widget tests — so no player is ever
  /// created in tests. Detected via the binding type (no flutter_test
  /// import, web-safe): real apps always run on WidgetsFlutterBinding,
  /// tests on TestWidgetsFlutterBinding / AutomatedTestWidgetsFlutterBinding.
  /// A binding that is not initialized at all (plain unit test) is also
  /// a test: a real app always initializes its binding before any
  /// sound call, and with no binding there is no platform channel to
  /// play through anyway.
  static bool get _isTestEnvironment {
    try {
      return WidgetsBinding.instance.runtimeType
          .toString()
          .contains('TestWidgetsFlutterBinding');
    } catch (_) {
      return true;
    }
  }

  /// Starts (or keeps) the continuous loop for [conditionText].
  /// Kept for future use — since v1.2.41 no screen loops continuously:
  /// Home plays a 7-second preview and the Map a 5-second preview
  /// (both via [playForDuration]). Cancels any pending stop/fade, and
  /// if the matching sound is already playing it just keeps going at
  /// full volume — no restart, no gap. The player is created lazily.
  Future<void> playFor(String conditionText) async {
    if (_isTestEnvironment) return;
    _cancelTimers();
    final sound = soundForCondition(conditionText);
    if (_current == sound && _player != null) {
      try {
        await _player!.setVolume(1.0);
      } catch (_) {}
      return;
    }
    try {
      _player ??= AudioPlayer();
      _current = sound;
      await _player!.setReleaseMode(ReleaseMode.loop);
      await _player!.setVolume(1.0);
      await _player!.play(AssetSource(sound.assetPath));
    } catch (_) {
      _current = null;
    }
  }

  /// Plays the matching ambience for [duration] (Home arrival: 7 s,
  /// Map arrival: 5 s), then fades out over the last second and
  /// stops. Calling it again restarts the countdown — so every
  /// return to Home replays it, and every opening of the Map replays
  /// its 5 seconds.
  Future<void> playForDuration(
    String conditionText,
    Duration duration,
  ) async {
    if (_isTestEnvironment) return;
    _cancelTimers();
    final sound = soundForCondition(conditionText);
    try {
      if (_current != sound || _player == null) {
        _player ??= AudioPlayer();
        _current = sound;
        await _player!.setReleaseMode(ReleaseMode.loop);
        await _player!.setVolume(1.0);
        await _player!.play(AssetSource(sound.assetPath));
      } else {
        await _player!.setVolume(1.0);
      }
    } catch (_) {
      _current = null;
      return;
    }
    final fadeStart = duration - const Duration(seconds: 1);
    _stopTimer = Timer(
      fadeStart.isNegative ? Duration.zero : fadeStart,
      () {
        var tick = 0;
        _fadeTimer = Timer.periodic(
          const Duration(milliseconds: 100),
          (timer) {
            tick++;
            _player
                ?.setVolume((1 - tick / 10).clamp(0.0, 1.0))
                .catchError((_) {});
            if (tick >= 10) {
              timer.cancel();
              stop();
            }
          },
        );
      },
    );
  }

  /// Stops playback immediately (and cancels any pending fade/stop).
  Future<void> stop() async {
    if (_isTestEnvironment) return;
    _cancelTimers();
    final player = _player;
    if (player == null) return;
    _current = null;
    try {
      await player.stop();
    } catch (_) {}
  }

  Future<void> dispose() async {
    _cancelTimers();
    _current = null;
    final player = _player;
    _player = null;
    if (player == null) return;
    try {
      await player.dispose();
    } catch (_) {}
  }
}
