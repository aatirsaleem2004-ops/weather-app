import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/widgets/weather_widgets.dart';

/// v1.2.24 regression: the WeatherAPI overcast/cloudy image (day/122) is
/// a white cloud with a grey duplicate cloud peeking out behind it, so
/// it looks doubled/broken. WeatherIcon must render a single clean
/// white cloud for those conditions instead of the provider image.
void main() {
  group('WeatherIcon overcast / cloudy (v1.2.24)', () {
    testWidgets('Overcast with a provider URL renders a single white cloud',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WeatherIcon(
            conditionText: 'Overcast',
            iconUrl: '//cdn.weatherapi.com/weather/64x64/day/122.png',
            size: 32,
          ),
        ),
      );
      expect(find.byIcon(Icons.cloud), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      final icon = tester.widget<Icon>(find.byIcon(Icons.cloud));
      expect(icon.color, Colors.white);
    });

    testWidgets('Cloudy with a provider URL renders a single white cloud',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WeatherIcon(
            conditionText: 'Cloudy',
            iconUrl: '//cdn.weatherapi.com/weather/64x64/day/119.png',
            size: 32,
          ),
        ),
      );
      expect(find.byIcon(Icons.cloud), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('Overcast in demo mode (no URL) renders a white cloud too',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WeatherIcon(
            conditionText: 'Overcast',
            iconUrl: '',
            size: 32,
          ),
        ),
      );
      expect(find.byIcon(Icons.cloud), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets(
        'Partly cloudy still uses the provider image (not the double cloud)',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WeatherIcon(
            conditionText: 'Partly cloudy',
            iconUrl: '//cdn.weatherapi.com/weather/64x64/day/116.png',
            size: 32,
          ),
        ),
      );
      expect(find.byType(Image), findsOneWidget);
      expect(find.byIcon(Icons.cloud), findsNothing);
    });
  });
}
