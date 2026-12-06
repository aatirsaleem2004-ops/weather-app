import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/services/map_query.dart';

void main() {
  group('tapped-point query formatting', () {
    test('lat,lon query uses 4 decimals', () {
      expect(latLonQuery(30.045, 72.353), '30.0450,72.3530');
      expect(latLonQuery(-12.34567, 98.76543), '-12.3457,98.7654');
    });

    test('pinned label uses 2 decimals', () {
      expect(pinnedLabel(30.045, 72.353), 'Pinned location 30.05, 72.35');
    });
  });
}
