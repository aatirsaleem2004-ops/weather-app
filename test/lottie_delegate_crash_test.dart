import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/widgets/animated_icon.dart';

/// Regression tests for the lottie 3.3.3 wildcard-delegate crash
/// (v1.2.20).
///
/// ROOT CAUSE: [AnimatedAppIcon] tints every stroke with
/// `ValueDelegate.strokeColor(const ['**'], ...)`. When a useAnimations
/// Lottie JSON contains a stroke ("ty":"st") or fill ("ty":"fl") item
/// with NO "nm" field, lottie 3.3.3 crashes with
/// `Null check operator used on a null value` at
/// `MiscUtils.resolveKeyPath` (it does `content.name!`) once the
/// composition actually loads — the `['**']` keypath matches every
/// content element, named or not. The shipped JSONs had NO names at
/// all (69 unnamed strokes + 1 unnamed fill across the 27 files), so
/// on a real phone/web every animated icon would render blank/grey
/// instead of animating. The 64 older tests never caught it because
/// Lottie compositions never finish loading inside the pumped test
/// frames — these tests pump real compositions until they load.
///
/// FIX: every "st" / "fl" item in assets/animations/*.json carries a
/// "nm" name, so the wildcard delegate resolves cleanly. The
/// [allBundledAnimationsHaveNamedStrokesAndFills] test below guards
/// that invariant for every bundled file, so a future icon added
/// without names fails the suite instead of crashing on a phone.
void main() {
  group('Lottie wildcard stroke delegate (v1.2.20 regression)', () {
    testWidgets('settings.json loads with the delegate without throwing',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AnimatedAppIcon(
              asset: 'assets/animations/settings.json',
            ),
          ),
        ),
      );
      // The composition loads asynchronously; advance frames until it
      // has loaded and the delegate has resolved against every
      // stroke. (No pumpAndSettle: the icon repeats forever, so the
      // tree never settles.)
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      // Any exception while resolving the ['**'] delegate (e.g. the
      // lottie 3.3.3 `content.name!` null check on an unnamed stroke)
      // is captured by the test framework — it must be null here.
      expect(tester.takeException(), isNull);
      expect(find.byType(AnimatedAppIcon), findsOneWidget);
    });

    testWidgets('every bundled animation loads without throwing',
        (tester) async {
      const assets = <String>[
        'assets/animations/activity.json',
        'assets/animations/alert-circle.json',
        'assets/animations/arrow-left.json',
        'assets/animations/calendar.json',
        'assets/animations/camera.json',
        'assets/animations/chevron-left.json',
        'assets/animations/chevron-right.json',
        'assets/animations/clock.json',
        'assets/animations/cloud-drizzle.json',
        'assets/animations/cloud-lightning.json',
        'assets/animations/cloud-rain.json',
        'assets/animations/cloud-snow.json',
        'assets/animations/cloud.json',
        'assets/animations/crosshair.json',
        'assets/animations/droplet.json',
        'assets/animations/file-text.json',
        'assets/animations/globe.json',
        'assets/animations/heart.json',
        'assets/animations/home.json',
        'assets/animations/lock.json',
        'assets/animations/map-pin.json',
        'assets/animations/minus.json',
        'assets/animations/moon.json',
        'assets/animations/navigation.json',
        'assets/animations/plus-circle.json',
        'assets/animations/refresh.json',
        'assets/animations/search-to-x.json',
        'assets/animations/settings.json',
        'assets/animations/shield.json',
        'assets/animations/smartphone.json',
        'assets/animations/sun.json',
        'assets/animations/sunrise.json',
        'assets/animations/sunset.json',
        'assets/animations/thermometer.json',
        'assets/animations/umbrella.json',
        'assets/animations/visibility.json',
        'assets/animations/volume.json',
        'assets/animations/wind.json',
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  for (final asset in assets)
                    AnimatedAppIcon(asset: asset, size: 24),
                ],
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(tester.takeException(), isNull);
      expect(find.byType(AnimatedAppIcon), findsNWidgets(assets.length));
    });

    test('all bundled animations have named strokes and fills', () async {
      // Static guard for the fix's invariant: the ['**'] delegate
      // crashes on any unnamed "st" / "fl" item, so every one of
      // them must carry a non-empty "nm".
      const assets = <String>[
        'activity',
        'alert-circle',
        'arrow-left',
        'calendar',
        'camera',
        'chevron-left',
        'chevron-right',
        'clock',
        'cloud-drizzle',
        'cloud-lightning',
        'cloud-rain',
        'cloud-snow',
        'cloud',
        'crosshair',
        'droplet',
        'file-text',
        'globe',
        'heart',
        'home',
        'lock',
        'map-pin',
        'minus',
        'moon',
        'navigation',
        'plus-circle',
        'refresh',
        'search-to-x',
        'settings',
        'shield',
        'smartphone',
        'sun',
        'sunrise',
        'sunset',
        'thermometer',
        'umbrella',
        'visibility',
        'volume',
        'wind',
      ];
      for (final name in assets) {
        final raw = await rootBundle.loadString(
          'assets/animations/$name.json',
        );
        final data = jsonDecode(raw);
        final unnamed = <String>[];
        void walk(Object? node, String path) {
          if (node is Map<String, dynamic>) {
            final ty = node['ty'];
            if ((ty == 'st' || ty == 'fl') &&
                (node['nm'] is! String ||
                    (node['nm'] as String).isEmpty)) {
              unnamed.add('$path (ty=$ty)');
            }
            node.forEach((key, value) => walk(value, '$path/$key'));
          } else if (node is List) {
            for (var i = 0; i < node.length; i++) {
              walk(node[i], '$path[$i]');
            }
          }
        }

        walk(data, '');
        expect(
          unnamed,
          isEmpty,
          reason: '$name.json has unnamed stroke/fill items: $unnamed',
        );
      }
    });
  });
}
