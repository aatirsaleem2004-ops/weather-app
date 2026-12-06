import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/services/weather_background.dart';

void main() {
  group('temperature bands (Overcast, so no sunny/cloudy override)', () {
    test('30 and above is hot golden field', () {
      expect(
        backgroundFor(tempC: 30, conditionText: 'Overcast').label,
        'Hot & Sunny',
      );
      expect(
        backgroundFor(tempC: 32, conditionText: 'Overcast').imageUrl,
        contains('11987205'),
      );
    });

    test('29.9 is warm, not hot', () {
      expect(
        backgroundFor(tempC: 29.9, conditionText: 'Overcast').label,
        'Warm & Sunny',
      );
      expect(
        backgroundFor(tempC: 29.9, conditionText: 'Overcast').imageUrl,
        contains('32905475'),
      );
    });

    test('25 is warm, 24.9 is mild', () {
      expect(
        backgroundFor(tempC: 25, conditionText: 'Overcast').label,
        'Warm & Sunny',
      );
      expect(
        backgroundFor(tempC: 24.9, conditionText: 'Overcast').label,
        'Mild & Cloudy',
      );
    });

    test('20 is mild, 19.9 is cool', () {
      expect(
        backgroundFor(tempC: 20, conditionText: 'Overcast').label,
        'Mild & Cloudy',
      );
      expect(
        backgroundFor(tempC: 19.9, conditionText: 'Overcast').label,
        'Cool & Cloudy',
      );
    });

    test('10 is cool, 9.9 is cold', () {
      expect(
        backgroundFor(tempC: 10, conditionText: 'Overcast').label,
        'Cool & Cloudy',
      );
      expect(
        backgroundFor(tempC: 9.9, conditionText: 'Overcast').label,
        'Cold & Frosty',
      );
      expect(
        backgroundFor(tempC: 9.9, conditionText: 'Overcast').imageUrl,
        contains('29902980'),
      );
    });

    test('0 is cold, -0.1 is freezing', () {
      expect(
        backgroundFor(tempC: 0, conditionText: 'Overcast').label,
        'Cold & Frosty',
      );
      expect(
        backgroundFor(tempC: -0.1, conditionText: 'Overcast').label,
        'Freezing Snow',
      );
      expect(
        backgroundFor(tempC: -0.1, conditionText: 'Overcast').imageUrl,
        contains('18199328'),
      );
    });
  });

  group('sunny / cloudy picks the photo for the band', () {
    test('sunny at 22 uses the mild sunny photo', () {
      final bg = backgroundFor(tempC: 22, conditionText: 'Sunny');
      expect(bg.label, 'Mild & Clear');
      expect(bg.imageUrl, contains('40506053'));
    });

    test('clear at 15 uses the cool sunny photo', () {
      final bg = backgroundFor(tempC: 15, conditionText: 'Clear');
      expect(bg.label, 'Cool & Sunny');
      expect(bg.imageUrl, contains('17070425'));
    });
  });

  group('condition overrides beat temperature', () {
    test('rain at 32 is still rainy', () {
      final bg = backgroundFor(tempC: 32, conditionText: 'Light rain');
      expect(bg.label, 'Rainy');
      expect(bg.imageUrl, contains('5135437'));
    });

    test('thunderstorm at 30 is still rainy', () {
      expect(
        backgroundFor(tempC: 30, conditionText: 'Thunderstorm').label,
        'Rainy',
      );
    });

    test('snow at 25 is still snowy', () {
      final bg = backgroundFor(tempC: 25, conditionText: 'Light snow');
      expect(bg.label, 'Snowy');
      expect(bg.imageUrl, contains('30499279'));
    });

    test('mist at 28 is still misty', () {
      final bg = backgroundFor(tempC: 28, conditionText: 'Mist');
      expect(bg.label, 'Misty');
      expect(bg.imageUrl, contains('4316213'));
    });

    test('fog at 5 is misty, not frosty', () {
      expect(
        backgroundFor(tempC: 5, conditionText: 'Fog').label,
        'Misty',
      );
    });
  });

  test('every background returns a valid Pexels URL', () {
    for (final temp in [-5.0, 0.0, 5.0, 12.0, 18.0, 22.0, 27.0, 35.0]) {
      final bg = backgroundFor(tempC: temp, conditionText: 'Overcast');
      expect(
        bg.imageUrl,
        startsWith('https://images.pexels.com/photos/'),
      );
      expect(bg.label, isNotEmpty);
    }
  });

  group('night photos (v1.2.27)', () {
    const sunrise = '6:48 AM';
    const sunset = '5:10 PM';

    test('2:23 PM overcast is still the day photo', () {
      final bg = backgroundFor(
        tempC: 18,
        conditionText: 'Overcast',
        now: DateTime(2026, 12, 2, 14, 23),
        sunrise: sunrise,
        sunset: sunset,
      );
      expect(bg.label, 'Cool & Cloudy');
      expect(bg.imageUrl, contains('2121347'));
    });

    test('9 PM overcast switches to the cloudy night photo', () {
      final bg = backgroundFor(
        tempC: 18,
        conditionText: 'Overcast',
        now: DateTime(2026, 12, 2, 21, 0),
        sunrise: sunrise,
        sunset: sunset,
      );
      expect(bg.label, 'Cloudy Night');
      expect(bg.imageUrl, contains('1019991'));
    });

    test('rainy night picks the rainy night photo', () {
      final bg = backgroundFor(
        tempC: 18,
        conditionText: 'Light rain',
        now: DateTime(2026, 12, 2, 22, 30),
        sunrise: sunrise,
        sunset: sunset,
      );
      expect(bg.label, 'Rainy Night');
      expect(bg.imageUrl, contains('16053735'));
    });

    test('clear night picks the starry sky photo', () {
      final bg = backgroundFor(
        tempC: 18,
        conditionText: 'Clear',
        now: DateTime(2026, 12, 2, 23, 0),
        sunrise: sunrise,
        sunset: sunset,
      );
      expect(bg.label, 'Clear Night');
      expect(bg.imageUrl, contains('998641'));
    });

    test('snowy night picks the snowy night photo', () {
      final bg = backgroundFor(
        tempC: -2,
        conditionText: 'Light snow',
        now: DateTime(2026, 12, 2, 20, 0),
        sunrise: sunrise,
        sunset: sunset,
      );
      expect(bg.label, 'Snowy Night');
      expect(bg.imageUrl, contains('30818618'));
    });

    test('before sunrise (5 AM) is night, at sunrise it is day', () {
      expect(
        isNight(
          now: DateTime(2026, 12, 2, 5, 0),
          sunrise: sunrise,
          sunset: sunset,
        ),
        isTrue,
      );
      expect(
        isNight(
          now: DateTime(2026, 12, 2, 6, 48),
          sunrise: sunrise,
          sunset: sunset,
        ),
        isFalse,
      );
    });

    test('at sunset it is night, just before sunset it is day', () {
      expect(
        isNight(
          now: DateTime(2026, 12, 2, 17, 10),
          sunrise: sunrise,
          sunset: sunset,
        ),
        isTrue,
      );
      expect(
        isNight(
          now: DateTime(2026, 12, 2, 17, 9),
          sunrise: sunrise,
          sunset: sunset,
        ),
        isFalse,
      );
    });

    test('unparseable sunrise/sunset falls back to the day photo', () {
      final bg = backgroundFor(
        tempC: 18,
        conditionText: 'Overcast',
        now: DateTime(2026, 12, 2, 22, 0),
        sunrise: '',
        sunset: '',
      );
      expect(bg.label, 'Cool & Cloudy');
    });

    test('no times given means the day photo, even at night', () {
      // Existing callers pass no times — they must keep day behaviour.
      final bg = backgroundFor(tempC: 18, conditionText: 'Overcast');
      expect(bg.label, 'Cool & Cloudy');
    });
  });
}
