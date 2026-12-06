import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/theme/app_theme.dart';
import 'package:weather_app/widgets/animated_icon.dart';

void main() {
  group('conditionAnimationAsset', () {
    test('sunny / clear picks the sun', () {
      expect(conditionAnimationAsset('Sunny'), 'assets/animations/sun.json');
      expect(conditionAnimationAsset('Clear'), 'assets/animations/sun.json');
    });

    test('clear at night picks the moon', () {
      expect(
        conditionAnimationAsset('Clear', isNight: true),
        'assets/animations/moon.json',
      );
    });

    test('overcast / cloudy picks the cloud', () {
      expect(
        conditionAnimationAsset('Overcast'),
        'assets/animations/cloud.json',
      );
      expect(
        conditionAnimationAsset('Partly cloudy'),
        'assets/animations/cloud.json',
      );
    });

    test('rain / drizzle / shower picks cloud-rain', () {
      expect(
        conditionAnimationAsset('Light rain'),
        'assets/animations/cloud-rain.json',
      );
      expect(
        conditionAnimationAsset('Patchy rain possible'),
        'assets/animations/cloud-rain.json',
      );
      expect(
        conditionAnimationAsset('Drizzle'),
        'assets/animations/cloud-rain.json',
      );
      expect(
        conditionAnimationAsset('Torrential rain shower'),
        'assets/animations/cloud-rain.json',
      );
    });

    test('snow picks cloud-snow', () {
      expect(
        conditionAnimationAsset('Light snow'),
        'assets/animations/cloud-snow.json',
      );
      expect(
        conditionAnimationAsset('Blizzard'),
        'assets/animations/cloud-snow.json',
      );
    });

    test('thunder picks cloud-lightning', () {
      expect(
        conditionAnimationAsset('Thundery outbreaks possible'),
        'assets/animations/cloud-lightning.json',
      );
    });

    test('fog / mist picks the cloud', () {
      expect(conditionAnimationAsset('Fog'), 'assets/animations/cloud.json');
      expect(conditionAnimationAsset('Mist'), 'assets/animations/cloud.json');
    });

    test('windy picks wind', () {
      expect(conditionAnimationAsset('Windy'), 'assets/animations/wind.json');
    });

    test('unknown condition defaults to cloud', () {
      expect(
        conditionAnimationAsset('Something else'),
        'assets/animations/cloud.json',
      );
    });

    test('rain at night still picks cloud-rain, not moon', () {
      expect(
        conditionAnimationAsset('Moderate rain', isNight: true),
        'assets/animations/cloud-rain.json',
      );
    });
  });

  group('isNightIcon', () {
    test('night icon URL is night', () {
      expect(
        isNightIcon('//cdn.weatherapi.com/weather/64x64/night/113.png'),
        isTrue,
      );
    });

    test('day icon URL is not night', () {
      expect(
        isNightIcon('//cdn.weatherapi.com/weather/64x64/day/113.png'),
        isFalse,
      );
    });

    test('empty icon URL is not night', () {
      expect(isNightIcon(''), isFalse);
    });
  });

  group('AnimatedClothingIcon', () {
    testWidgets('shows the checkroom glyph in cyan', (tester) async {
      // No pumpAndSettle: the sway controller repeats forever.
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AnimatedClothingIcon(size: 32, color: AuroraColors.cyan),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      final icon = tester.widget<Icon>(find.byType(Icon));
      expect(icon.icon, Icons.checkroom);
      expect(icon.color, AuroraColors.cyan);
      expect(icon.size, 32);
    });
  });

  group('AnimatedLeafIcon', () {
    testWidgets('shows the eco leaf glyph in cyan', (tester) async {
      // No pumpAndSettle: the sway controller repeats forever.
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AnimatedLeafIcon(size: 20, color: AuroraColors.cyan),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      final icon = tester.widget<Icon>(find.byType(Icon));
      expect(icon.icon, Icons.eco_outlined);
      expect(icon.color, AuroraColors.cyan);
      expect(icon.size, 20);
    });
  });

  group('AnimatedUmbrellaIcon', () {
    testWidgets('shows the umbrella glyph in cyan', (tester) async {
      // No pumpAndSettle: the sway controller repeats forever.
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AnimatedUmbrellaIcon(size: 20, color: AuroraColors.cyan),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      final icon = tester.widget<Icon>(find.byType(Icon));
      expect(icon.icon, Icons.umbrella_outlined);
      expect(icon.color, AuroraColors.cyan);
      expect(icon.size, 20);
    });
  });


  group('BobbingIcon', () {
    testWidgets('bobs its child up and down, keeping it visible',
        (tester) async {
      // No pumpAndSettle: the bob controller repeats forever.
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: BobbingIcon(
              child: Icon(Icons.search, color: AuroraColors.cyan, size: 24),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byIcon(Icons.search), findsOneWidget);
      // The vertical translate lives in the Transform matrix (paint-time,
      // so getCenter would not see it): storage[13] is the y offset.
      double bobY() {
        final transform = tester.widget<Transform>(
          find.descendant(
            of: find.byType(BobbingIcon),
            matching: find.byType(Transform),
          ),
        );
        return transform.transform.storage[13];
      }

      final y1 = bobY();
      await tester.pump(const Duration(milliseconds: 900));
      final y2 = bobY();
      expect(y1, isNot(y2));
      expect(y1.abs(), lessThanOrEqualTo(2.5));
      expect(y2.abs(), lessThanOrEqualTo(2.5));
    });

    testWidgets('stays still for its start delay, then starts bobbing',
        (tester) async {
      // No pumpAndSettle: the bob controller repeats forever once started.
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: BobbingIcon(
              startDelay: Duration(seconds: 10),
              child: Icon(Icons.search, color: AuroraColors.cyan, size: 24),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 5));
      // Still inside the delay: no Transform at all, child rendered
      // directly and perfectly still.
      expect(
        find.descendant(
          of: find.byType(BobbingIcon),
          matching: find.byType(Transform),
        ),
        findsNothing,
      );
      expect(find.byIcon(Icons.search), findsOneWidget);
      // After the 10 s delay the bob starts: the Transform appears.
      await tester.pump(const Duration(seconds: 5));
      expect(
        find.descendant(
          of: find.byType(BobbingIcon),
          matching: find.byType(Transform),
        ),
        findsOneWidget,
      );
    });
  });
}
