import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/services/weather_sound.dart';

void main() {
  group('soundForCondition (v1.2.26)', () {
    test('rain / drizzle / shower picks rain', () {
      expect(soundForCondition('Light rain'), WeatherSound.rain);
      expect(soundForCondition('Patchy rain possible'), WeatherSound.rain);
      expect(soundForCondition('Heavy drizzle'), WeatherSound.rain);
      expect(soundForCondition('Torrential rain shower'), WeatherSound.rain);
    });

    test('thunder / lightning picks thunder, even with rain', () {
      expect(
        soundForCondition('Thundery outbreaks possible'),
        WeatherSound.thunder,
      );
      expect(
        soundForCondition('Moderate or heavy rain with thunder'),
        WeatherSound.thunder,
      );
      expect(soundForCondition('Lightning'), WeatherSound.thunder);
    });

    test('snow / sleet picks soft wind', () {
      expect(soundForCondition('Light snow'), WeatherSound.wind);
      expect(soundForCondition('Moderate sleet'), WeatherSound.wind);
      expect(soundForCondition('Blizzard'), WeatherSound.wind);
    });

    test('clear / sunny / fair picks birds', () {
      expect(soundForCondition('Sunny'), WeatherSound.birds);
      expect(soundForCondition('Clear'), WeatherSound.birds);
      expect(soundForCondition('Fair'), WeatherSound.birds);
      expect(soundForCondition('Partly cloudy'), WeatherSound.wind);
    });

    test('cloudy / overcast / fog / mist picks soft wind', () {
      expect(soundForCondition('Overcast'), WeatherSound.wind);
      expect(soundForCondition('Cloudy'), WeatherSound.wind);
      expect(soundForCondition('Fog'), WeatherSound.wind);
      expect(soundForCondition('Mist'), WeatherSound.wind);
    });

    test('unknown or empty condition falls back to wind', () {
      expect(soundForCondition(''), WeatherSound.wind);
      expect(soundForCondition('Something else'), WeatherSound.wind);
    });

    test('every sound maps to a bundled asset', () {
      // v1.2.59: the path is relative to the assets folder — audioplayers
      // prepends 'assets/' itself, so an 'assets/' prefix here would
      // resolve to 'assets/assets/sounds/...' and fail (web: Code 4).
      for (final sound in WeatherSound.values) {
        expect(sound.assetPath, startsWith('sounds/'));
        expect(sound.assetPath, isNot(startsWith('assets/')));
        expect(sound.assetPath, endsWith('.mp3'));
        expect(
          File('assets/${sound.assetPath}').existsSync(),
          isTrue,
          reason: 'missing bundled file for $sound',
        );
      }
    });
  });

  group('Home 7-second preview (v1.2.27)', () {
    test('the Home preview lasts exactly 7 seconds', () {
      expect(WeatherSoundPlayer.homePreview, const Duration(seconds: 7));
    });

    test('playForDuration / playFor / stop are safe no-ops in tests',
        () async {
      final player = WeatherSoundPlayer();
      await player.playForDuration(
        'Overcast',
        WeatherSoundPlayer.homePreview,
      );
      await player.playFor('Overcast');
      await player.stop();
      await player.dispose();
    });
  });

  group('Map 5-second preview (v1.2.41)', () {
    test('the Map preview lasts exactly 5 seconds', () {
      expect(WeatherSoundPlayer.mapPreview, const Duration(seconds: 5));
    });

    test('playForDuration with the Map preview is a safe no-op in tests',
        () async {
      final player = WeatherSoundPlayer();
      await player.playForDuration(
        'Overcast',
        WeatherSoundPlayer.mapPreview,
      );
      await player.stop();
      await player.dispose();
    });
  });
}
