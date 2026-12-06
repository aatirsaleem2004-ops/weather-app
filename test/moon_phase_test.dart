// Moon phase tests (v1.2.28).
//
// Reference dates verified against real sources before writing these
// tests (spaceandtelescope.com, theskylive.com and trackthemoon.com
// all agree, times UTC):
//   Last Quarter  Dec  1, 2026 06:09 UTC
//   New Moon      Dec  9, 2026 00:52 UTC
//   First Quarter Dec 17, 2026 05:43 UTC
//   Full Moon     Dec 24, 2026 01:28 UTC
//
// Tolerances: the mean synodic formula is exact on the phase *names*
// for all four dates, but illumination near the quarters can be off
// by up to ~0.09 (the formula ignores the moon's elliptical orbit),
// so quarters assert 0.35–0.65 rather than exactly 0.5. New/full
// assert tight bounds (0.05 / 0.95) — the formula is near-exact there.
//
// v1.2.30: the moon is a real photo (assets/images/moon.jpg) with a
// phase shadow painted over it, so the widget tests pass a 1x1
// in-memory image instead of the bundled photo, and the shadow
// geometry is unit-tested directly via
// MoonPhaseShadowPainter.shadowPathFor.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/services/moon_phase.dart';
import 'package:weather_app/services/weather_background.dart';
import 'package:weather_app/widgets/moon_overlay.dart';
// The widget is also called MoonPhase (per the user's spec), like
// the phase-data class in moon_phase.dart — imported under an alias
// so the two do not collide in this file.
import 'package:weather_app/widgets/moon_phase_widget.dart'
    as moon_phase_widget;

/// A 1x1 transparent PNG, used as the moon photo in widget tests so
/// the bundled real photo (assets/images/moon.jpg) is not loaded.
final MemoryImage _onePixelImage = MemoryImage(base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=='));

void main() {
  group('moonPhase (v1.2.28)', () {
    test('New Moon Dec 9, 2026 00:52 UTC is (almost) dark', () {
      final p = moonPhase(DateTime.utc(2026, 12, 9, 0, 52));
      expect(p.name, 'New Moon');
      expect(p.illumination, lessThan(0.05));
      expect(p.ageDays, greaterThan(27.0));
    });

    test('Full Moon Dec 24, 2026 01:28 UTC is (almost) fully lit', () {
      final p = moonPhase(DateTime.utc(2026, 12, 24, 1, 28));
      expect(p.name, 'Full Moon');
      expect(p.illumination, greaterThan(0.95));
      expect(p.isWaxing, isTrue);
    });

    test('First Quarter Dec 17, 2026 05:43 UTC is half lit, waxing', () {
      final p = moonPhase(DateTime.utc(2026, 12, 17, 5, 43));
      expect(p.name, 'First Quarter');
      expect(p.isWaxing, isTrue);
      expect(p.illumination, greaterThan(0.35));
      expect(p.illumination, lessThan(0.65));
    });

    test('Last Quarter Dec 1, 2026 06:09 UTC is half lit, waning', () {
      final p = moonPhase(DateTime.utc(2026, 12, 1, 6, 9));
      expect(p.name, 'Last Quarter');
      expect(p.isWaxing, isFalse);
      expect(p.illumination, greaterThan(0.35));
      expect(p.illumination, lessThan(0.65));
    });

    test('the reference new moon itself (2000-01-06 18:14 UTC) is age ~0', () {
      final p = moonPhase(DateTime.utc(2000, 1, 6, 18, 14));
      expect(p.ageDays, lessThan(0.01));
      expect(p.illumination, lessThan(0.001));
      expect(p.name, 'New Moon');
    });

    test('Dec 12, 2026 is a waxing crescent, mostly dark', () {
      final p = moonPhase(DateTime.utc(2026, 12, 12, 0, 52));
      expect(p.name, 'Waxing Crescent');
      expect(p.isWaxing, isTrue);
      expect(p.illumination, greaterThan(0.02));
      expect(p.illumination, lessThan(0.3));
    });

    test('Dec 2, 2026 (today) is waning, past last quarter', () {
      final p = moonPhase(DateTime.utc(2026, 12, 2, 12, 44));
      expect(p.isWaxing, isFalse);
      expect(p.name, 'Last Quarter');
    });

    test('illumination always stays in 0..1 and age in 0..29.53', () {
      for (var day = 1; day <= 31; day++) {
        final p = moonPhase(DateTime.utc(2026, 12, day, 12));
        expect(p.illumination, greaterThanOrEqualTo(0));
        expect(p.illumination, lessThanOrEqualTo(1));
        expect(p.ageDays, greaterThanOrEqualTo(0));
        expect(p.ageDays, lessThan(synodicMonthDays));
      }
    });
  });

  group('moon overlay wiring (v1.2.30)', () {
    test('night photos carry isNight, day photos do not', () {
      final night = backgroundFor(
        tempC: 18,
        conditionText: 'Overcast',
        now: DateTime(2026, 12, 2, 21),
        sunrise: '6:48 AM',
        sunset: '5:10 PM',
      );
      expect(night.isNight, isTrue);
      final day = backgroundFor(
        tempC: 18,
        conditionText: 'Overcast',
        now: DateTime(2026, 12, 2, 14, 23),
        sunrise: '6:48 AM',
        sunset: '5:10 PM',
      );
      expect(day.isNight, isFalse);
    });

    testWidgets('MoonOverlay shows the real moon photo + shadow',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MoonOverlay(
              // Full moon, Dec 24 2026 01:28 UTC — the reference date above.
              date: DateTime.utc(2026, 12, 24, 1, 28),
              size: 90,
              image: _onePixelImage,
            ),
          ),
        ),
      );
      // The photo itself and the phase-shadow painter, both present.
      expect(find.byType(Image), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);
    });

    testWidgets('MoonOverlay default size is 90 (v1.2.29, bigger moon)',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MoonOverlay(
              date: DateTime(2026, 12, 2),
              image: _onePixelImage,
            ),
          ),
        ),
      );
      final box = tester.getSize(find.byType(MoonOverlay));
      expect(box.width, 90);
      expect(box.height, 90);
    });

    test('phase shadow stays inside the disc for every phase', () {
      const r = 45.0;
      const center = Offset(45, 45);
      final discRect = Rect.fromCircle(center: center, radius: r);
      for (var day = 1; day <= 29; day++) {
        final phase = moonPhase(DateTime.utc(2026, 12, day, 12));
        final bounds = MoonPhaseShadowPainter.shadowPathFor(phase, center, r)
            .getBounds();
        if (bounds.isEmpty) continue; // full moon: no shadow at all
        expect(bounds.left, greaterThanOrEqualTo(discRect.left - 0.5));
        expect(bounds.top, greaterThanOrEqualTo(discRect.top - 0.5));
        expect(bounds.right, lessThanOrEqualTo(discRect.right + 0.5));
        expect(bounds.bottom, lessThanOrEqualTo(discRect.bottom + 0.5));
      }
    });

    test('phase shadow is the whole disc at new moon, empty at full moon',
        () {
      const r = 45.0;
      const center = Offset(45, 45);
      // Synthetic exact phases (not real dates — the real-date
      // formula is never exactly 0/1, so geometry is pinned exactly).
      const newMoon = MoonPhase(
        ageDays: 0,
        illumination: 0,
        phaseAngle: 0,
        isWaxing: true,
        name: 'New Moon',
      );
      final newBounds = MoonPhaseShadowPainter.shadowPathFor(newMoon, center, r)
          .getBounds();
      expect(newBounds.left, closeTo(0, 0.5));
      expect(newBounds.top, closeTo(0, 0.5));
      expect(newBounds.right, closeTo(90, 0.5));
      expect(newBounds.bottom, closeTo(90, 0.5));
      const fullMoon = MoonPhase(
        ageDays: 14.77,
        illumination: 1,
        phaseAngle: math.pi,
        isWaxing: true,
        name: 'Full Moon',
      );
      final fullBounds =
          MoonPhaseShadowPainter.shadowPathFor(fullMoon, center, r).getBounds();
      expect(fullBounds.isEmpty, isTrue);
    });

    test('phase shadow covers about half the disc at the quarters', () {
      const r = 45.0;
      const center = Offset(45, 45);
      // First quarter (waxing): shadow is the left half.
      const first = MoonPhase(
        ageDays: 7.38,
        illumination: 0.5,
        phaseAngle: math.pi / 2,
        isWaxing: true,
        name: 'First Quarter',
      );
      final firstBounds =
          MoonPhaseShadowPainter.shadowPathFor(first, center, r).getBounds();
      expect(firstBounds.left, closeTo(0, 0.5));
      expect(firstBounds.top, closeTo(0, 0.5));
      expect(firstBounds.right, closeTo(45, 0.5));
      expect(firstBounds.bottom, closeTo(90, 0.5));
      // Last quarter (waning): shadow is the right half.
      const last = MoonPhase(
        ageDays: 22.15,
        illumination: 0.5,
        phaseAngle: 3 * math.pi / 2,
        isWaxing: false,
        name: 'Last Quarter',
      );
      final lastBounds =
          MoonPhaseShadowPainter.shadowPathFor(last, center, r).getBounds();
      expect(lastBounds.left, closeTo(45, 0.5));
      expect(lastBounds.top, closeTo(0, 0.5));
      expect(lastBounds.right, closeTo(90, 0.5));
      expect(lastBounds.bottom, closeTo(90, 0.5));
    });
  });

  group('moon glow follows the lit side (v1.2.33)', () {
    const canvasSize = Size(90, 90);
    const center = Offset(45, 45);
    const discR = 28.8; // 90 * 0.32, the photo disc radius

    test('first quarter (waxing): glow stays on the lit right side', () {
      const first = MoonPhase(
        ageDays: 7.38,
        illumination: 0.5,
        phaseAngle: math.pi / 2,
        isWaxing: true,
        name: 'First Quarter',
      );
      final bounds =
          MoonGlowPainter.glowClipFor(first, center, discR, canvasSize)
              .getBounds();
      // No glow on the dark (left) half at all.
      expect(bounds.left, closeTo(45, 0.5));
      expect(bounds.right, closeTo(90, 0.5));
    });

    test('last quarter (waning): glow stays on the lit left side', () {
      const last = MoonPhase(
        ageDays: 22.15,
        illumination: 0.5,
        phaseAngle: 3 * math.pi / 2,
        isWaxing: false,
        name: 'Last Quarter',
      );
      final bounds =
          MoonGlowPainter.glowClipFor(last, center, discR, canvasSize)
              .getBounds();
      // No glow on the dark (right) half at all.
      expect(bounds.left, closeTo(0, 0.5));
      expect(bounds.right, closeTo(45, 0.5));
    });

    test('full moon: glow is unclipped, whole canvas', () {
      const fullMoon = MoonPhase(
        ageDays: 14.77,
        illumination: 1,
        phaseAngle: math.pi,
        isWaxing: true,
        name: 'Full Moon',
      );
      final bounds =
          MoonGlowPainter.glowClipFor(fullMoon, center, discR, canvasSize)
              .getBounds();
      expect(bounds.left, closeTo(0, 0.5));
      expect(bounds.top, closeTo(0, 0.5));
      expect(bounds.right, closeTo(90, 0.5));
      expect(bounds.bottom, closeTo(90, 0.5));
    });

    test('glow strength scales with illumination', () {
      const newMoon = MoonPhase(
        ageDays: 0,
        illumination: 0,
        phaseAngle: 0,
        isWaxing: true,
        name: 'New Moon',
      );
      expect(MoonGlowPainter.alphaFactorFor(newMoon), 0);
      const quarter = MoonPhase(
        ageDays: 7.38,
        illumination: 0.5,
        phaseAngle: math.pi / 2,
        isWaxing: true,
        name: 'First Quarter',
      );
      expect(MoonGlowPainter.alphaFactorFor(quarter), 1.0);
      const crescent = MoonPhase(
        ageDays: 3,
        illumination: 0.15,
        phaseAngle: 0.6,
        isWaxing: true,
        name: 'Waxing Crescent',
      );
      expect(MoonGlowPainter.alphaFactorFor(crescent), closeTo(0.3, 0.001));
    });

    testWidgets('MoonOverlay at first quarter paints glow + shadow',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MoonOverlay(
              // First Quarter Dec 17, 2026 05:43 UTC — half lit, waxing.
              date: DateTime.utc(2026, 12, 17, 5, 43),
              size: 90,
              image: _onePixelImage,
            ),
          ),
        ),
      );
      expect(find.byType(Image), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);
    });
  });

  group('moon movement across the night sky (v1.2.34)', () {
    // Demo night: moonrise 5:00 PM, moonset 7:00 AM next day
    // (14-hour span, 840 minutes).
    const rise = '5:00 PM';
    const set = '7:00 AM';

    test('moonrise -> progress 0 (left, low)', () {
      expect(
        moonProgress(
          now: DateTime(2026, 12, 2, 17, 0),
          moonrise: rise,
          moonset: set,
        ),
        0.0,
      );
    });

    test('mid-night -> progress ~0.5 (centre, high)', () {
      // 1:00 AM is 480 of 840 minutes in: 480 / 840 = 0.571.
      expect(
        moonProgress(
          now: DateTime(2026, 12, 3, 1, 0),
          moonrise: rise,
          moonset: set,
        ),
        closeTo(0.571, 0.001),
      );
    });

    test('moonset -> progress 1 (right, low)', () {
      expect(
        moonProgress(
          now: DateTime(2026, 12, 3, 7, 0),
          moonrise: rise,
          moonset: set,
        ),
        1.0,
      );
    });

    test('before moonrise and after moonset -> hidden (null)', () {
      // 3:00 PM: moon has not risen yet.
      expect(
        moonProgress(
          now: DateTime(2026, 12, 2, 15, 0),
          moonrise: rise,
          moonset: set,
        ),
        isNull,
      );
      // 8:00 AM: moon has already set.
      expect(
        moonProgress(
          now: DateTime(2026, 12, 3, 8, 0),
          moonrise: rise,
          moonset: set,
        ),
        isNull,
      );
      // Noon: daytime, far from both ends.
      expect(
        moonProgress(
          now: DateTime(2026, 12, 2, 12, 0),
          moonrise: rise,
          moonset: set,
        ),
        isNull,
      );
    });

    test('unparseable times -> hidden (null)', () {
      expect(
        moonProgress(
          now: DateTime(2026, 12, 2, 22, 0),
          moonrise: '',
          moonset: set,
        ),
        isNull,
      );
      expect(
        moonProgress(
          now: DateTime(2026, 12, 2, 22, 0),
          moonrise: rise,
          moonset: 'late',
        ),
        isNull,
      );
    });

    test('same-day moonrise/moonset span also works', () {
      expect(
        moonProgress(
          now: DateTime(2026, 12, 2, 13, 0),
          moonrise: '10:00 AM',
          moonset: '8:00 PM',
        ),
        closeTo(0.3, 0.001),
      );
    });

    test('arc: moonrise left/low, mid-night centre/high, moonset right/low',
        () {
      // 390 px wide screen, 84 px moon, 16 px side margins
      // (v1.2.37: the moon is 84px, per the latest spec).
      // v1.2.38: the whole arc is 16px lower (baseTop 134, peak 78).
      // v1.2.47: another 14px lower to match the screenshot app
      // (baseTop 148, peak 92).
      final atRise = moonArcPosition(progress: 0, width: 390, moonSize: 84);
      expect(atRise.left, 16);
      expect(atRise.top, 148);

      final atMid = moonArcPosition(progress: 0.5, width: 390, moonSize: 84);
      expect(atMid.left, 16 + 0.5 * (390 - 32 - 84));
      expect(atMid.top, 148 - 56); // highest point of the arc

      final atSet = moonArcPosition(progress: 1, width: 390, moonSize: 84);
      expect(atSet.left, 16 + (390 - 32 - 84));
      expect(atSet.top, 148);

      // The moon stays fully on screen at both ends.
      expect(atRise.left + 84, lessThanOrEqualTo(390));
      expect(atSet.left + 84, lessThanOrEqualTo(390));
    });

    test('arc is symmetric and stays inside the screen', () {
      final quarter = moonArcPosition(progress: 0.25, width: 390, moonSize: 84);
      final threeQuarter =
          moonArcPosition(progress: 0.75, width: 390, moonSize: 84);
      // Same height on both sides of mid-night, mirrored left/right
      // (closeTo, not ==: sin(0.25*pi) and sin(0.75*pi) differ in
      // the last floating-point bit).
      expect(quarter.top, closeTo(threeQuarter.top, 0.000001));
      expect(quarter.left + threeQuarter.left, closeTo(390 - 84, 0.001));
      expect(quarter.top, greaterThan(148 - 56));
      expect(quarter.top, lessThan(148));
    });
  });

  group('moonLabelLeft — the phase label never clips (v1.2.48)', () {
    // 390px phone, 220px label, 84px moon: centred over the moon is
    // moonLeft - 68; clamped to [8, 390 - 220 - 8 = 162].
    test('centred over the moon mid-arc', () {
      expect(moonLabelLeft(moonLeft: 153, width: 390), 85);
      expect(moonLabelLeft(moonLeft: 200, width: 390), 132);
    });

    test('moonrise (moon at the left edge): label clamps to 8px', () {
      // Moonrise: moonLeft 16 -> centred would be -52 (52px off
      // screen). The moon itself stays on the arc; only the label
      // shifts inwards.
      expect(moonLabelLeft(moonLeft: 16, width: 390), 8);
    });

    test('moonset (moon at the right edge): label clamps to 162px', () {
      // Moonset: moonLeft 290 -> centred would be 222, so the label
      // would run 52px past the right edge.
      expect(moonLabelLeft(moonLeft: 290, width: 390), 162);
    });

    test('label stays fully on screen across the whole arc', () {
      for (var p = 0.0; p <= 1.0; p += 0.05) {
        final pos = moonArcPosition(progress: p, width: 390, moonSize: 84);
        final left = moonLabelLeft(moonLeft: pos.left, width: 390);
        expect(left, greaterThanOrEqualTo(8));
        expect(left + 220, lessThanOrEqualTo(390 - 8));
      }
    });
  });

  group('moonLabelTop — the phase label never overlaps the region line (v1.2.60)', () {
    // Region line band (measured): status-bar inset + 65 to +83
    // (scroll padding 18 + header padding 2 + 40px city line +
    // region margin 5, row 18 tall). Label is 15 tall, 10px above
    // the moon by default; edge-touch counts as a collision.
    test('mid-arc moon: label stays exactly 10px above the moon', () {
      // Moon at mid-arc: top 92 — the label (67..82) is well above
      // any region line, so it is not lifted.
      expect(moonLabelTop(moonTop: 92, paddingTop: 44), 92 - 25);
      expect(moonLabelTop(moonTop: 92, paddingTop: 24), 92 - 25);
    });

    test('low moon on a notched phone: label lifts clear of the region line', () {
      // The user's Dec 5 screenshot: moonTop ~132, padding 44.
      // Region line 109..127; the normal label 107..122 would
      // cross it, so it lifts to 92 (bottom 107, 2px clear).
      expect(moonLabelTop(moonTop: 132, paddingTop: 44), 92);
    });

    test('low moon on a no-notch phone: edge-touch still lifts', () {
      // Padding 24: region line 89..107; the normal label
      // 107..122 would exactly touch its bottom edge, so it lifts
      // to 72 (bottom 87, 2px clear) instead of sitting on it.
      expect(moonLabelTop(moonTop: 132, paddingTop: 24), 72);
    });

    test('lifted label clears the region line band across the whole arc', () {
      for (var p = 0.0; p <= 1.0; p += 0.05) {
        final pos = moonArcPosition(progress: p, width: 390, moonSize: 84);
        final top = moonLabelTop(moonTop: pos.top, paddingTop: 44);
        // Region line (measured): 44+65=109 to 127. The 15-tall
        // label must not intersect it (edge-touch is a lift, so
        // the lifted label clears by 2px).
        expect(top + 15 <= 109 || top >= 127, isTrue,
            reason: 'progress $p: label $top..${top + 15}');
      }
    });

    test('label never goes below its normal position, across the arc', () {
      for (var p = 0.0; p <= 1.0; p += 0.05) {
        final pos = moonArcPosition(progress: p, width: 390, moonSize: 84);
        final top = moonLabelTop(moonTop: pos.top, paddingTop: 44);
        // Lifted is higher up (smaller top) — never closer than the
        // 10px gap, and never off the top of the screen.
        expect(top, lessThanOrEqualTo(pos.top - 25));
        expect(top, greaterThanOrEqualTo(0));
      }
    });
  });

  group('moonPhaseFromText (v1.2.35)', () {
    test('maps all eight WeatherAPI moon_phase texts', () {
      expect(moonPhaseFromText('New Moon'), 0);
      expect(moonPhaseFromText('Waxing Crescent'), 0.125);
      expect(moonPhaseFromText('First Quarter'), 0.25);
      expect(moonPhaseFromText('Waxing Gibbous'), 0.375);
      expect(moonPhaseFromText('Full Moon'), 0.5);
      expect(moonPhaseFromText('Waning Gibbous'), 0.625);
      expect(moonPhaseFromText('Last Quarter'), 0.75);
      expect(moonPhaseFromText('Waning Crescent'), 0.875);
    });

    test('unknown or missing text -> null (caller falls back)', () {
      expect(moonPhaseFromText(null), isNull);
      expect(moonPhaseFromText(''), isNull);
      expect(moonPhaseFromText('Gibbous'), isNull);
    });
  });

  group('moonLitRegionPath (v1.2.35)', () {
    const center = Offset(42, 42);
    const r = 42.0;

    test('new moon is (almost) empty', () {
      final bounds = moon_phase_widget.moonLitRegionPath(0, center, r).getBounds();
      expect(bounds.width, closeTo(0, 0.5));
      expect(bounds.height, closeTo(0, 0.5));
      // Phase 1 is new moon again.
      final again = moon_phase_widget.moonLitRegionPath(1, center, r).getBounds();
      expect(again.width, closeTo(0, 0.5));
    });

    test('first quarter is the right half', () {
      final bounds = moon_phase_widget.moonLitRegionPath(0.25, center, r).getBounds();
      expect(bounds.left, closeTo(42, 0.5));
      expect(bounds.top, closeTo(0, 0.5));
      expect(bounds.right, closeTo(84, 0.5));
      expect(bounds.bottom, closeTo(84, 0.5));
    });

    test('full moon is the whole disc', () {
      final bounds = moon_phase_widget.moonLitRegionPath(0.5, center, r).getBounds();
      expect(bounds.left, closeTo(0, 0.5));
      expect(bounds.top, closeTo(0, 0.5));
      expect(bounds.right, closeTo(84, 0.5));
      expect(bounds.bottom, closeTo(84, 0.5));
    });

    test('last quarter is the left half', () {
      final bounds = moon_phase_widget.moonLitRegionPath(0.75, center, r).getBounds();
      expect(bounds.left, closeTo(0, 0.5));
      expect(bounds.top, closeTo(0, 0.5));
      expect(bounds.right, closeTo(42, 0.5));
      expect(bounds.bottom, closeTo(84, 0.5));
    });

    test('waxing crescent is a thin sliver on the right', () {
      final path = moon_phase_widget.moonLitRegionPath(0.125, center, r);
      // Terminator rx = R * cos(45°) ≈ 29.7, so at the centre height
      // the sliver is only x ≈ 71.7..84 (thin), while the horns reach
      // the centre line at the poles — so the path BOUNDS still span
      // the right half, and containment is the real check.
      expect(path.contains(const Offset(80, 42)), isTrue); // lit sliver
      expect(path.contains(const Offset(50, 42)), isFalse); // dark bite
      expect(path.contains(const Offset(53, 2)), isTrue); // horn, top
      expect(path.contains(const Offset(42, 42)), isFalse); // centre dark
      expect(path.contains(const Offset(10, 42)), isFalse); // left dark
    });

    test('waning gibbous is fat on the left, bulging right', () {
      final bounds = moon_phase_widget.moonLitRegionPath(0.625, center, r).getBounds();
      expect(bounds.left, closeTo(0, 0.5));
      expect(bounds.right, greaterThan(60));
      expect(bounds.right, lessThan(84));
    });

    test('the doc example (phase 0.62) is lit on the left', () {
      final bounds = moon_phase_widget.moonLitRegionPath(0.62, center, r).getBounds();
      expect(bounds.left, closeTo(0, 0.5));
      expect(bounds.right, lessThan(84));
    });

    test('out-of-range phases are clamped', () {
      final high = moon_phase_widget.moonLitRegionPath(1.5, center, r).getBounds();
      expect(high.width, closeTo(0, 0.5)); // clamped to new moon
      final low = moon_phase_widget.moonLitRegionPath(-0.2, center, r).getBounds();
      expect(low.width, closeTo(0, 0.5)); // clamped to new moon
    });
  });

  group('MoonPhase widget, all 8 phases (v1.2.36)', () {
    // v1.2.36: the illumination label moved OUT of the widget (it
    // travels with the moon on the arc since v1.2.37, 10px below it),
    // so the widget takes no illumination at all and shows no text.
    // Its layout size is exactly [size] — the moon is clipped to a
    // circle (ClipOval) and the photo is shown with high filter
    // quality.
    const phases = [0.0, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875];

    for (final phase in phases) {
      testWidgets('phase $phase renders at exactly 84px, no text',
          (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: moon_phase_widget.MoonPhase(
                phase: phase,
                image: _onePixelImage,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final box = tester.getSize(find.byType(moon_phase_widget.MoonPhase));
        expect(box.width, 84);
        expect(box.height, 84);
        // The moon is clipped to a circle (v1.2.36 bug 1: the photo's
        // disc overflows its frame, so an unclipped dim layer showed
        // a dark square).
        expect(find.byType(ClipOval), findsOneWidget);
        // The dim moon photo and the lit-part painter, both present.
        // (CustomPaint findsWidgets, not findsOneWidget: MaterialApp's
        // debug banner is a second CustomPaint in the tree.)
        expect(find.byType(Image), findsOneWidget);
        expect(find.byType(CustomPaint), findsWidgets);
        // No text inside the widget any more — the label travels
        // with the moon on the arc, outside MoonPhase.
        expect(
          find.descendant(
            of: find.byType(moon_phase_widget.MoonPhase),
            matching: find.byType(Text),
          ),
          findsNothing,
        );
        // The dim photo is shown with high filter quality (v1.2.36
        // bug 2: the 600px asset downscaled to 84px must stay sharp).
        final image = tester.widget<Image>(find.byType(Image));
        expect(image.filterQuality, FilterQuality.high);
      });
    }

    testWidgets('the doc example (phase 0.62) renders', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: moon_phase_widget.MoonPhase(
              phase: 0.62,
              size: 84,
              image: _onePixelImage,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(moon_phase_widget.MoonPhase)),
        const Size(84, 84),
      );
      expect(find.byType(ClipOval), findsOneWidget);
    });

    testWidgets('a different size is respected (Map moon 81px)',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: moon_phase_widget.MoonPhase(
              phase: 0.75,
              size: 81,
              image: _onePixelImage,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(moon_phase_widget.MoonPhase)),
        const Size(81, 81),
      );
    });
  });

  group('moonDimColorMatrix — the dark side is dim navy, never black (v1.2.36)', () {
    // Apply the matrix to a pixel (r, g, b): out = 0.10 * in + offset.
    (double, double, double) apply(double r, double g, double b) {
      final m = moon_phase_widget.moonDimColorMatrix;
      return (
        m[0] * r + m[4],
        m[6] * g + m[9],
        m[12] * b + m[14],
      );
    }

    test('a black pixel becomes clearly navy, not black', () {
      final (r, g, b) = apply(0, 0, 0);
      expect((r, g, b), (28, 42, 84));
      // Clearly navy: blue dominates, and every channel is well
      // above zero — no pure black anywhere.
      expect(b, greaterThan(r + 30));
      expect(b, greaterThanOrEqualTo(60));
      expect(r, greaterThanOrEqualTo(20));
    });

    test('brightness is ~10% (a white pixel stays dim)', () {
      final (r, g, b) = apply(255, 255, 255);
      expect(r, closeTo(53.5, 0.5));
      expect(g, closeTo(67.5, 0.5));
      expect(b, closeTo(109.5, 0.5));
      // Still navy-tinted, still dim.
      expect(b, greaterThan(r + 30));
    });

    test('the matrix is 4x5 and keeps alpha at 1', () {
      final m = moon_phase_widget.moonDimColorMatrix;
      expect(m.length, 20);
      expect(m.sublist(15), [0, 0, 0, 1, 0]);
    });
  });

  group('moonPhaseName — phase number to WeatherAPI name (v1.2.36)', () {
    test('all 8 canonical values', () {
      expect(moonPhaseName(0.0), 'New Moon');
      expect(moonPhaseName(0.125), 'Waxing Crescent');
      expect(moonPhaseName(0.25), 'First Quarter');
      expect(moonPhaseName(0.375), 'Waxing Gibbous');
      expect(moonPhaseName(0.5), 'Full Moon');
      expect(moonPhaseName(0.625), 'Waning Gibbous');
      expect(moonPhaseName(0.75), 'Last Quarter');
      expect(moonPhaseName(0.875), 'Waning Crescent');
    });

    test('midpoints round to the nearest name', () {
      expect(moonPhaseName(0.06), 'New Moon');
      expect(moonPhaseName(0.19), 'First Quarter');
      expect(moonPhaseName(0.44), 'Full Moon');
      expect(moonPhaseName(0.69), 'Last Quarter');
    });

    test('1.0 wraps to New Moon; out-of-range values clamp', () {
      expect(moonPhaseName(1.0), 'New Moon');
      expect(moonPhaseName(0.9375), 'New Moon');
      expect(moonPhaseName(-0.2), 'New Moon');
      expect(moonPhaseName(1.5), 'New Moon');
    });
  });

  group('the HD moon asset (v1.2.36)', () {
    test('assets/images/moon.png is the 600px transparent PNG', () async {
      // Parsed from the PNG header (IHDR) — no image decoding, so
      // this runs in plain unit tests with no binding at all.
      final file = File('assets/images/moon.png');
      expect(file.existsSync(), isTrue);
      final bytes = await file.readAsBytes();
      expect(bytes.length, greaterThan(100000)); // 600px HD, not a thumbnail
      // PNG signature.
      expect(
        bytes.sublist(0, 8),
        [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
      );
      // IHDR chunk: width and height are big-endian uint32 at bytes
      // 16..20 and 20..24; bit depth at 24, colour type at 25.
      int u32(int offset) =>
          (bytes[offset] << 24) |
          (bytes[offset + 1] << 16) |
          (bytes[offset + 2] << 8) |
          bytes[offset + 3];
      expect(u32(16), 600);
      expect(u32(20), 600);
      expect(bytes[24], 8); // 8 bits per channel
      expect(bytes[25], 6); // colour type 6 = RGBA (transparent)
    });
  });

  group('MoonPhase painter masking (v1.2.40)', () {
    // Regression test for the broken phase mask: the old painter drew
    // the photo first and then the lit path with BlendMode.dstIn —
    // but a dstIn draw only touches the pixels its shape covers, so
    // it could never erase the photo OUTSIDE the lit region, and the
    // moon rendered as a full bright moon at EVERY phase (measured
    // by pixel capture: New Moon centre 183.7 instead of the dim
    // ~69; Last Quarter dark side 176.5 instead of ~69; full-moon
    // pixels matched the raw asset exactly, so the photo itself was
    // never blurry). The fix draws the mask FIRST and the photo with
    // BlendMode.srcIn. This test records the painter's canvas calls
    // and pins that order + blend mode. No pixel assertions here: a
    // toImage capture hangs the test runner's shutdown in this
    // environment, so pixel behaviour was verified outside the suite.
    testWidgets('lit mask is drawn before the photo, with srcIn',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: moon_phase_widget.MoonPhase(
              phase: 0.75, // Last Quarter: mask must be the left half
              image: _onePixelImage,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // The MoonPhase's own CustomPaint (the debug banner is the
      // other CustomPaint in the tree — find the one inside MoonPhase).
      final customPaint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(moon_phase_widget.MoonPhase),
          matching: find.byType(CustomPaint),
        ),
      );
      final canvas = TestRecordingCanvas();
      customPaint.painter!.paint(canvas, const Size(84, 84));
      final calls =
          canvas.invocations.map((r) => r.invocation).toList();
      final names = calls.map((c) => c.memberName).toList();
      final pathIndex = names.indexOf(#drawPath);
      final imageIndex = names.indexOf(#drawImageRect);
      expect(pathIndex, isNot(-1), reason: 'mask path must be drawn');
      expect(imageIndex, isNot(-1), reason: 'photo must be drawn');
      // Mask FIRST, photo second — the order that makes srcIn work.
      expect(pathIndex, lessThan(imageIndex));
      // The photo is kept only where the mask is opaque (srcIn),
      // never dstIn (the old, broken blend mode).
      final imagePaint =
          calls[imageIndex].positionalArguments[3] as Paint;
      expect(imagePaint.blendMode, BlendMode.srcIn);
      for (final call in calls) {
        for (final arg in call.positionalArguments) {
          if (arg is Paint) {
            expect(arg.blendMode, isNot(BlendMode.dstIn));
          }
        }
      }
      // The mask edge is blurred ~2px so the terminator feathers.
      final maskPaint = calls[pathIndex].positionalArguments[1] as Paint;
      expect(maskPaint.maskFilter, isNotNull);
    });
  });
}
