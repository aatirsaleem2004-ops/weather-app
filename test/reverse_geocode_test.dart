import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/services/reverse_geocode.dart';

void main() {
  group('parseReverseGeocodeName', () {
    test('city + region + country', () {
      expect(
        parseReverseGeocodeName({
          'address': {
            'City': 'Faisalabad',
            'Region': 'Punjab',
            'CntryName': 'Pakistan',
            'PlaceName': 'Faisalabad',
          },
        }),
        'Faisalabad, Punjab, Pakistan',
      );
    });

    test('city without region, country present', () {
      expect(
        parseReverseGeocodeName({
          'address': {'City': 'Lahore', 'Region': '', 'CntryName': 'Pakistan'},
        }),
        'Lahore, Pakistan',
      );
    });

    test('city alone, no region or country', () {
      expect(
        parseReverseGeocodeName({
          'address': {'City': 'Lahore', 'Region': '', 'CntryName': ''},
        }),
        'Lahore',
      );
    });

    test('place name only (no city), country present', () {
      expect(
        parseReverseGeocodeName({
          'address': {
            'City': '',
            'Region': '',
            'CntryName': 'Pakistan',
            'PlaceName': 'Jinnah Park',
          },
        }),
        'Jinnah Park, Pakistan',
      );
    });

    test('empty address falls back to the coordinates label passed in', () {
      expect(
        parseReverseGeocodeName(
          {'address': {}},
          fallback: 'Pinned location 31.71, 74.00',
        ),
        'Pinned location 31.71, 74.00',
      );
    });

    test('empty address with no fallback derives it from location x/y', () {
      expect(
        parseReverseGeocodeName({
          'address': {},
          'location': {'x': 74.004, 'y': 31.708},
        }),
        'Pinned location 31.71, 74.00',
      );
    });

    test('missing address object uses the fallback', () {
      expect(
        parseReverseGeocodeName(
          {},
          fallback: 'Pinned location 30.05, 72.35',
        ),
        'Pinned location 30.05, 72.35',
      );
    });
  });

  group('nearestPlaceName', () {
    test('(32.161, 74.186) is Gujranwala, Punjab, Pakistan', () {
      expect(
        nearestPlaceName(32.161, 74.186),
        'Gujranwala, Punjab, Pakistan',
      );
    });

    test('(31.708, 74.004) is Sheikhupura, Punjab, Pakistan', () {
      expect(
        nearestPlaceName(31.708, 74.004),
        'Sheikhupura, Punjab, Pakistan',
      );
    });

    test('~42 km east of Karachi is Near Karachi, Sindh, Pakistan', () {
      expect(nearestPlaceName(24.86, 67.42), 'Near Karachi, Sindh, Pakistan');
    });

    test('a remote point (29, 65) is null', () {
      expect(nearestPlaceName(29, 65), isNull);
    });
  });
}
