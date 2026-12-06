import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/screens/settings_screen.dart';
import 'package:weather_app/services/weather_background.dart';
import 'package:weather_app/theme/app_theme.dart';
import 'package:weather_app/widgets/animated_icon.dart';
import 'package:weather_app/widgets/ken_burns.dart';
import 'package:weather_app/widgets/weather_background_view.dart';

/// Settings page (v1.2.45): the background is the SAME photo Home
/// shows (passed in as [WeatherBackground]), with the same Ken Burns
/// zoom and scrim — and every icon that can be animated is animated
/// (back arrow-left + the four trailing chevron-rights). v1.2.47:
/// the rows gained leading animated icons too (thermometer,
/// smartphone, volume, alert-circle, file-text, lock); the Version
/// row has none, so there is nothing else to animate.
void main() {
  const testPhoto =
      'https://images.pexels.com/photos/11987205/pexels-photo-11987205.jpeg?auto=compress&w=1080';
  const testBackground = WeatherBackground(
    imageUrl: testPhoto,
    label: 'Hot & Sunny',
  );

  Widget buildSettings({WeatherBackground? background = testBackground}) {
    return MaterialApp(
      home: SettingsScreen(
        temperatureUnit: 'celsius',
        updateWithMobileData: true,
        soundEffects: true,
        onTemperatureUnitChanged: (_) {},
        onMobileDataChanged: (_) {},
        onSoundEffectsChanged: (_) {},
        background: background,
      ),
    );
  }

  Finder animatedIconWithAsset(String asset) => find.byWidgetPredicate(
        (w) => w is AnimatedAppIcon && w.asset == asset,
      );

  group('Settings background (v1.2.45)', () {
    testWidgets('shows Home\'s photo with Ken Burns and the scrim',
        (tester) async {
      await tester.pumpWidget(buildSettings());
      await tester.pump();
      // The same Pexels photo Home computed, as a network image.
      final image = find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is NetworkImage &&
            (w.image as NetworkImage).url == testPhoto,
      );
      expect(image, findsOneWidget);
      expect(find.byType(KenBurns), findsOneWidget);
      expect(find.byType(WeatherBackgroundView), findsOneWidget);
      // v1.2.47: the Settings scrim is the sidebar's `.bg-scrim` —
    // rgba(10, 12, 38) at 46% top → 30% → 52% (was black 55% → 25%
    // → 65%). The Aurora gradient fallback (shown when the network
    // image fails to load, as in tests) is a different, coloured
    // gradient, so match the scrim by its first stop.
      final scrim = find.byWidgetPredicate(
        (w) {
          if (w is! Container) return false;
          final decoration = w.decoration;
          if (decoration is! BoxDecoration) return false;
          final gradient = decoration.gradient;
          return gradient is LinearGradient &&
              gradient.colors.isNotEmpty &&
              gradient.colors.first ==
                  const Color(0xFF0A0C26).withValues(alpha: 0.46);
        },
      );
      expect(scrim, findsOneWidget);
    });

    testWidgets('null background falls back to the Aurora gradient',
        (tester) async {
      await tester.pumpWidget(buildSettings(background: null));
      await tester.pump();
      expect(find.byType(Image), findsNothing);
      expect(find.byType(AuroraBackground), findsOneWidget);
    });
  });

  group('Settings icons (v1.2.45)', () {
    testWidgets('back button is the animated white arrow-left, 28 px',
        (tester) async {
      await tester.pumpWidget(buildSettings());
      await tester.pump();
      expect(find.byIcon(Icons.arrow_back), findsNothing);
      // v1.2.47: arrow-left (was chevron-left) — the sidebar's
      // Settings back icon.
      final chevron = animatedIconWithAsset(
        'assets/animations/arrow-left.json',
      );
      expect(chevron, findsOneWidget);
      final icon = tester.widget<AnimatedAppIcon>(chevron);
      expect(icon.size, 28);
      expect(icon.color, Colors.white);
      expect(icon.repeat, isFalse);
      expect(icon.autoStart, isFalse);
    });

    testWidgets('all four trailing chevrons are animated chevron-right',
        (tester) async {
      await tester.pumpWidget(buildSettings());
      await tester.pump();
      expect(find.byIcon(Icons.chevron_right), findsNothing);
      final chevrons = tester.widgetList<AnimatedAppIcon>(
        animatedIconWithAsset('assets/animations/chevron-right.json'),
      );
      // Temperature Unit, Report an Issue, User Agreement, Privacy
      // Policy — the switches and the Version row have no chevron.
      // v1.2.51: the chevrons are white at 0.45 alpha (the sidebar's
      // `.chev`), NOT cyan — the row icons stay cyan.
      expect(chevrons.length, 4);
      for (final icon in chevrons) {
        expect(icon.color, const Color(0x73FFFFFF));
        expect(icon.repeat, isFalse);
      }
    });

    testWidgets('tapping back pops the screen', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const SettingsScreen(
                        temperatureUnit: 'celsius',
                        updateWithMobileData: true,
                        soundEffects: true,
                        onTemperatureUnitChanged: _noopUnit,
                        onMobileDataChanged: _noopBool,
                        onSoundEffectsChanged: _noopBool,
                        background: testBackground,
                      ),
                    ),
                  ),
                  child: const Text('open settings'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open settings'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(SettingsScreen), findsOneWidget);
      // The header back button is the only IconButton on the page
      // (v1.2.51: it lives in the custom header's 44px circle now,
      // not in an AppBar).
      await tester.tap(find.byType(IconButton).first);
      // The tap is processed on the next pump; the pop is scheduled
      // on a 350 ms timer and the route transition takes 300 ms —
      // pump until the screen is gone (bounded at 2 s of fake time).
      for (var i = 0;
          i < 20 && find.byType(SettingsScreen).evaluate().isNotEmpty;
          i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(SettingsScreen), findsNothing);
    });
  });

  group('Settings exact-match (v1.2.51)', () {
    testWidgets('back circle is dark navy with a violet border',
        (tester) async {
      await tester.pumpWidget(buildSettings());
      await tester.pump();

      // The back arrow sits in a 44px circle — the sidebar's
      // `.set-head .back-btn` (#1b1f3a with a #5b2a86 border, 14px
      // blur), not the glass white 0.12 of the Locations back.
      final back = animatedIconWithAsset(
        'assets/animations/arrow-left.json',
      );
      expect(back, findsOneWidget);
      final circle = tester
          .element(back)
          .findAncestorWidgetOfExactType<Container>()!;
      // Container stores width/height as tight constraints.
      expect(circle.constraints?.maxWidth, 44);
      expect(circle.constraints?.maxHeight, 44);
      final box = circle.decoration as BoxDecoration;
      expect(box.color, AuroraColors.darkCard);
      expect(box.borderRadius, BorderRadius.circular(22));
      expect(box.border, Border.all(color: AuroraColors.violetBorder));
    });

    testWidgets('switches have white knobs on solid cyan tracks',
        (tester) async {
      await tester.pumpWidget(buildSettings());
      await tester.pump();

      final switches = tester.widgetList<Switch>(find.byType(Switch));
      expect(switches.length, 2);
      for (final sw in switches) {
        // The sidebar's `.switch`: a white knob on a solid cyan
        // track when on, a white 0.22 track when off (was a cyan
        // thumb on a translucent cyan track).
        expect(sw.activeThumbColor, Colors.white);
        expect(sw.activeTrackColor, AuroraColors.cyan);
        expect(sw.inactiveThumbColor, Colors.white);
        expect(
          sw.inactiveTrackColor,
          Colors.white.withValues(alpha: 0.22),
        );
        expect(
          sw.trackOutlineColor
              ?.resolve(<WidgetState>{WidgetState.selected}),
          AuroraColors.cyan.withValues(alpha: 0.55),
        );
        expect(
          sw.trackOutlineColor?.resolve(<WidgetState>{}),
          Colors.white.withValues(alpha: 0.18),
        );
      }
    });

    testWidgets('cards carry the sidebar shadow', (tester) async {
      await tester.pumpWidget(buildSettings());
      await tester.pump();

      // All three cards: 0 10px 30px black 0.3 (the sidebar's
      // `.set-card` shadow — the cards had none before).
      final cards = find.byWidgetPredicate(
        (w) {
          if (w is! Container) return false;
          final decoration = w.decoration;
          if (decoration is! BoxDecoration) return false;
          if (decoration.color != AuroraColors.darkCard) return false;
          if (decoration.borderRadius != BorderRadius.circular(28)) {
            return false;
          }
          final shadows = decoration.boxShadow;
          if (shadows == null) return false;
          return shadows.any(
            (s) =>
                s.color == Colors.black.withValues(alpha: 0.3) &&
                s.offset == const Offset(0, 10) &&
                s.blurRadius == 30,
          );
        },
      );
      expect(cards, findsNWidgets(3));
    });

    testWidgets('first card clears the header row', (tester) async {
      await tester.pumpWidget(buildSettings());
      await tester.pump();

      // The old AppBar body started under the toolbar, so the first
      // card overlapped the title row; the v1.2.51 custom header is a
      // fixed row above the scrolling content, so the first card
      // starts below the "Settings" title.
      final titleBottom = tester
          .getBottomRight(find.text('Settings'))
          .dy;
      final firstCard = find
          .byWidgetPredicate(
            (w) =>
                w is Container &&
                w.decoration is BoxDecoration &&
                (w.decoration as BoxDecoration).color ==
                    AuroraColors.darkCard &&
                (w.decoration as BoxDecoration).borderRadius ==
                    BorderRadius.circular(28),
          )
          .first;
      final cardTop = tester.getTopLeft(firstCard).dy;
      expect(cardTop, greaterThan(titleBottom));
    });
  });
}

void _noopUnit(String _) {}

void _noopBool(bool _) {}
