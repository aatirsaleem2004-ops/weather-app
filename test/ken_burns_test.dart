import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/widgets/ken_burns.dart';

double _scaleOf(WidgetTester tester) {
  final transform = tester.widget<Transform>(find.byType(Transform));
  return transform.transform.getMaxScaleOnAxis();
}

void main() {
  group('KenBurns (v1.2.26)', () {
    testWidgets('zooms 1.0 → 1.12 → 1.0 over a 20 s cycle',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: KenBurns(child: SizedBox(width: 100, height: 100)),
        ),
      );

      expect(_scaleOf(tester), closeTo(1.0, 0.001));

      // Halfway out (5 s): ease-in-out is at 0.5 → scale 1.06.
      await tester.pump(const Duration(seconds: 5));
      expect(_scaleOf(tester), closeTo(1.06, 0.01));

      // Fully zoomed in at 10 s.
      await tester.pump(const Duration(seconds: 5));
      expect(_scaleOf(tester), closeTo(1.12, 0.01));

      // Halfway back at 15 s.
      await tester.pump(const Duration(seconds: 5));
      expect(_scaleOf(tester), closeTo(1.06, 0.01));

      // Back to 1.0 at 20 s, ready to loop again.
      await tester.pump(const Duration(seconds: 5));
      expect(_scaleOf(tester), closeTo(1.0, 0.01));
    });

    testWidgets('renders its child', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: KenBurns(child: Text('photo')),
        ),
      );
      expect(find.text('photo'), findsOneWidget);
    });
  });

  group('KenBurns paused (v1.2.60)', () {
    testWidgets('pauses mid-zoom and resumes from the same scale',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: KenBurns(child: SizedBox(width: 100, height: 100)),
        ),
      );

      // 5 s in: scale 1.06.
      await tester.pump(const Duration(seconds: 5));
      expect(_scaleOf(tester), closeTo(1.06, 0.01));

      // Pause: the scale freezes, even as time passes.
      await tester.pumpWidget(
        const MaterialApp(
          home: KenBurns(
            paused: true,
            child: SizedBox(width: 100, height: 100),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 5));
      expect(_scaleOf(tester), closeTo(1.06, 0.01));

      // Resume: continues from 1.06 to the 1.12 peak — the
      // controller was never reset (repeat() resumes from the
      // current value). A reset would read 1.06 again here.
      await tester.pumpWidget(
        const MaterialApp(
          home: KenBurns(child: SizedBox(width: 100, height: 100)),
        ),
      );
      await tester.pump(const Duration(seconds: 5));
      expect(_scaleOf(tester), closeTo(1.12, 0.01));
    });

    testWidgets('starts paused when built paused', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: KenBurns(
            paused: true,
            child: SizedBox(width: 100, height: 100),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 5));
      expect(_scaleOf(tester), closeTo(1.0, 0.001));
    });
  });
}
