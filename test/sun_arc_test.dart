import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/widgets/weather_widgets.dart';

void main() {
  group('sunArcProgress', () {
    test('2:23 PM is about two-thirds along the 6:48 AM – 5:10 PM arc', () {
      final p = sunArcProgress(
        now: DateTime(2026, 12, 2, 14, 23),
        sunrise: '6:48 AM',
        sunset: '5:10 PM',
      );
      // (863 - 408) / (1030 - 408) = 455 / 622 ≈ 0.7315
      expect(p, closeTo(0.7315, 0.001));
    });

    test('sunrise is 0 and sunset is 1', () {
      expect(
        sunArcProgress(
          now: DateTime(2026, 12, 2, 6, 48),
          sunrise: '6:48 AM',
          sunset: '5:10 PM',
        ),
        0.0,
      );
      expect(
        sunArcProgress(
          now: DateTime(2026, 12, 2, 17, 10),
          sunrise: '6:48 AM',
          sunset: '5:10 PM',
        ),
        1.0,
      );
    });

    test('before sunrise is negative, after sunset is above 1', () {
      expect(
        sunArcProgress(
          now: DateTime(2026, 12, 2, 5, 0),
          sunrise: '6:48 AM',
          sunset: '5:10 PM',
        ),
        lessThan(0),
      );
      expect(
        sunArcProgress(
          now: DateTime(2026, 12, 2, 20, 0),
          sunrise: '6:48 AM',
          sunset: '5:10 PM',
        ),
        greaterThan(1),
      );
    });

    test('noon is near the top of the arc', () {
      final p = sunArcProgress(
        now: DateTime(2026, 12, 2, 11, 59),
        sunrise: '6:48 AM',
        sunset: '5:10 PM',
      );
      expect(p, closeTo(0.5, 0.01));
    });

    test('unparseable times fall back to mid-arc', () {
      expect(
        sunArcProgress(
          now: DateTime(2026, 12, 2, 14, 0),
          sunrise: '',
          sunset: '5:10 PM',
        ),
        0.5,
      );
      expect(
        sunArcProgress(
          now: DateTime(2026, 12, 2, 14, 0),
          sunrise: '6:48 AM',
          sunset: '6:00 AM',
        ),
        0.5,
      );
    });
  });

  group('sunArcCenter (v1.2.54: the sidebar ellipse, not the old circle)',
      () {
    // ViewBox units: the sidebar SVG is 200×84, arc centre (100, 74),
    // rx 86, ry 62, horizon y = 74.
    const viewBox = Size(200, 84);

    test('sunrise is the left end (14, 74) and sunset the right (186, 74)',
        () {
      // closeTo, not exact equality: sin(pi) is 1.2e-16, not 0, so
      // the sunrise y is 74.00000000000001.
      final rise = sunArcCenter(size: viewBox, progress: 0);
      expect(rise.dx, closeTo(14, 0.01));
      expect(rise.dy, closeTo(74, 0.01));
      final set = sunArcCenter(size: viewBox, progress: 1);
      expect(set.dx, closeTo(186, 0.01));
      expect(set.dy, closeTo(74, 0.01));
    });

    test('noon is the top of the arc (100, 12) — the old circle '
        'painter put it at y ≈ -116 in these units (its 168-tall '
        'circle did not fit the 84-tall box)', () {
      final c = sunArcCenter(size: viewBox, progress: 0.5);
      expect(c.dx, closeTo(100, 0.01));
      expect(c.dy, closeTo(12, 0.01));
    });

    test('10:25 AM on the screenshot day sits at (60.7, 18.9) — ~35% '
        'along, matching the measured screenshot centroid (59.7, 20.3)',
        () {
      final p = sunArcProgress(
        now: DateTime(2026, 12, 4, 10, 25),
        sunrise: '6:48 AM',
        sunset: '5:10 PM',
      );
      expect(p, closeTo(0.349, 0.001));
      final c = sunArcCenter(size: viewBox, progress: p);
      expect(c.dx, closeTo(60.7, 0.5));
      expect(c.dy, closeTo(18.9, 0.5));
    });

    test('2:23 PM is about two-thirds along (157.1, 27.7)', () {
      final p = sunArcProgress(
        now: DateTime(2026, 12, 2, 14, 23),
        sunrise: '6:48 AM',
        sunset: '5:10 PM',
      );
      final c = sunArcCenter(size: viewBox, progress: p);
      expect(c.dx, closeTo(157.1, 0.5));
      expect(c.dy, closeTo(27.7, 0.5));
    });

    test('before sunrise / after sunset clamps just past the ends, '
        'below the horizon', () {
      final before = sunArcCenter(size: viewBox, progress: -0.5);
      expect(before.dx, closeTo(16.0, 0.5));
      expect(before.dy, greaterThan(74));
      final after = sunArcCenter(size: viewBox, progress: 1.5);
      expect(after.dx, closeTo(183.9, 0.5));
      expect(after.dy, greaterThan(74));
    });

    test('scales with the paint box: a 136px-wide card puts noon at '
        '(68, 8.1)', () {
      final c = sunArcCenter(size: const Size(136, 136 * 84 / 200),
          progress: 0.5);
      expect(c.dx, closeTo(68, 0.1));
      expect(c.dy, closeTo(8.1, 0.1));
    });
  });
}
