// Moon phase — real astronomy, computed from the date (v1.2.28).
//
// The user asked for the moon on the night background to change shape
// through the month, like the real moon. Standard synodic-month
// calculation: the mean synodic month is 29.530588853 days, counted
// from the known new moon of 2000-01-06 18:14 UTC.
//
// Accuracy: this is the classic mean-phase formula — it ignores the
// moon's elliptical orbit, so the phase instant can be off by up to
// ~0.5 day (illumination off by up to ~0.08 near the quarters). That
// is fine for drawing the moon's shape, and the phase *names* land
// correctly. Verified against real December 2026 dates (all four
// sources agree — spaceandtelescope.com, theskylive.com,
// trackthemoon.com, all UTC):
//   Last Quarter  Dec  1, 2026 06:09 UTC  -> age 21.34 d, illum 0.59
//   New Moon      Dec  9, 2026 00:52 UTC  -> age 29.12 d, illum 0.00
//   First Quarter Dec 17, 2026 05:43 UTC  -> age  7.79 d, illum 0.54
//   Full Moon     Dec 24, 2026 01:28 UTC  -> age 14.62 d, illum 1.00
// See test/moon_phase_test.dart — the names are exact on all four
// dates, illumination within 0.09 of the true value (0.5 at quarters).

import 'dart:math' as math;

/// Mean length of one lunar cycle (new moon to new moon), in days.
const double synodicMonthDays = 29.530588853;

/// A known new moon: 2000-01-06 18:14 UTC.
final DateTime _referenceNewMoon = DateTime.utc(2000, 1, 6, 18, 14);

/// The moon's phase at a moment in time.
class MoonPhase {
  /// Days since the last new moon: 0 .. 29.53.
  final double ageDays;

  /// Fraction of the disc that is lit: 0 (new) .. 1 (full).
  final double illumination;

  /// Phase angle in radians: 0 = new, pi = full, 2*pi = new again.
  final double phaseAngle;

  /// True while the lit part is growing (new -> full).
  final bool isWaxing;

  /// E.g. 'New Moon', 'Waxing Crescent', 'First Quarter',
  /// 'Waxing Gibbous', 'Full Moon', 'Waning Gibbous',
  /// 'Last Quarter', 'Waning Crescent'.
  final String name;

  const MoonPhase({
    required this.ageDays,
    required this.illumination,
    required this.phaseAngle,
    required this.isWaxing,
    required this.name,
  });
}

/// Pure function: the moon's phase at [date]. Unit-tested.
MoonPhase moonPhase(DateTime date) {
  final days = date
          .toUtc()
          .difference(_referenceNewMoon)
          .inMilliseconds /
      86400000.0;
  var age = days % synodicMonthDays;
  if (age < 0) age += synodicMonthDays;
  final angle = 2 * math.pi * age / synodicMonthDays;
  final illumination = (1 - math.cos(angle)) / 2;
  final waxing = angle < math.pi;

  // Eight named phases; each spans ~3.69 days (29.53 / 8).
  // Boundaries are the mid-points between the four principal phases.
  final String name;
  if (age < 1.84566) {
    name = 'New Moon';
  } else if (age < 5.53699) {
    name = 'Waxing Crescent';
  } else if (age < 9.22831) {
    name = 'First Quarter';
  } else if (age < 12.91963) {
    name = 'Waxing Gibbous';
  } else if (age < 16.61096) {
    name = 'Full Moon';
  } else if (age < 20.30228) {
    name = 'Waning Gibbous';
  } else if (age < 23.99361) {
    name = 'Last Quarter';
  } else if (age < 27.68493) {
    name = 'Waning Crescent';
  } else {
    name = 'New Moon';
  }

  return MoonPhase(
    ageDays: age,
    illumination: illumination,
    phaseAngle: angle,
    isWaxing: waxing,
    name: name,
  );
}

/// Converts a WeatherAPI.com astro `moon_phase` text to the 0..1 phase
/// number the MoonPhase widget takes (v1.2.35): 0 = New Moon,
/// 0.125 = Waxing Crescent, 0.25 = First Quarter, 0.375 = Waxing
/// Gibbous, 0.5 = Full Moon, 0.625 = Waning Gibbous, 0.75 = Last
/// Quarter, 0.875 = Waning Crescent. Null when the text is missing or
/// unknown — the caller falls back to the date-based phase.
double? moonPhaseFromText(String? text) {
  switch (text?.trim()) {
    case 'New Moon':
      return 0;
    case 'Waxing Crescent':
      return 0.125;
    case 'First Quarter':
      return 0.25;
    case 'Waxing Gibbous':
      return 0.375;
    case 'Full Moon':
      return 0.5;
    case 'Waning Gibbous':
      return 0.625;
    case 'Last Quarter':
      return 0.75;
    case 'Waning Crescent':
      return 0.875;
    default:
      return null;
  }
}

/// The phase NAME for a 0..1 phase number (v1.2.36): the nearest of
/// the eight WeatherAPI names — 'New Moon', 'Waxing Crescent',
/// 'First Quarter', 'Waxing Gibbous', 'Full Moon', 'Waning Gibbous',
/// 'Last Quarter', 'Waning Crescent'. The hero shows it in the label
/// under the moon ("Last Quarter · 45% lit"). Pure function,
/// unit-tested.
String moonPhaseName(double phase) {
  const names = [
    'New Moon',
    'Waxing Crescent',
    'First Quarter',
    'Waxing Gibbous',
    'Full Moon',
    'Waning Gibbous',
    'Last Quarter',
    'Waning Crescent',
  ];
  // Eight canonical values, 0, 0.125, ... 0.875; phase 1 wraps to
  // New Moon. Nearest wins; ties round up (away from New Moon).
  final p = phase.clamp(0.0, 1.0);
  var index = ((p * 8) + 0.5).floor() % 8;
  if (index < 0) index = 0;
  return names[index];
}

/// "6:48 PM" / "7:00 AM" clock strings (WeatherAPI astro format) to
/// minutes after midnight. Null when the string does not parse.
/// Same pattern as the sunrise/sunset parsers elsewhere in the app.
int? _clockToMinutes(String s) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})\s*([AaPp][Mm])$')
      .firstMatch(s.trim());
  if (m == null) return null;
  var hour = int.parse(m.group(1)!);
  final minute = int.parse(m.group(2)!);
  final isPm = m.group(3)!.toUpperCase() == 'PM';
  if (hour < 1 || hour > 12 || minute > 59) return null;
  if (isPm && hour != 12) hour += 12;
  if (!isPm && hour == 12) hour = 0;
  return hour * 60 + minute;
}

/// How far the moon has travelled across the night sky: 0 at
/// moonrise (left side of the screen), 1 at moonset (right side),
/// 0.5 at mid-night — like the sun arc in the Sun card, but for the
/// moon (v1.2.34).
///
/// Returns null when the moon is below the horizon — before moonrise
/// or after moonset — or when either time cannot be parsed; the
/// caller hides the moon then instead of parking it at an edge.
/// Moonset is usually after midnight, so when moonset is not after
/// moonrise it is treated as the next day.
double? moonProgress({
  required DateTime now,
  required String moonrise,
  required String moonset,
}) {
  final rise = _clockToMinutes(moonrise);
  final set = _clockToMinutes(moonset);
  if (rise == null || set == null) return null;
  var span = set - rise;
  if (span <= 0) span += 1440; // moonset is after midnight
  var nowMinutes = now.hour * 60 + now.minute;
  // After midnight but before moonset: count on the next day.
  if (set <= rise && nowMinutes <= set) nowMinutes += 1440;
  final progress = (nowMinutes - rise) / span;
  if (progress < 0 || progress > 1) return null;
  return progress;
}

/// Horizontal position of the moon's phase label (v1.2.48): centred
/// over the moon, clamped so the [labelWidth]-wide label never clips
/// past the screen edges ([margin] margins). The moon itself stays
/// exactly on the arc — only the label shifts inwards near moonrise /
/// moonset, where the moon sits 16px from the edge and the 220px
/// label would otherwise stick out by up to 52px. Pure function,
/// unit-tested.
double moonLabelLeft({
  required double moonLeft,
  required double width,
  double labelWidth = 220,
  double moonSize = 84,
  double margin = 8,
}) {
  final centred = moonLeft - (labelWidth - moonSize) / 2;
  return centred.clamp(margin, width - labelWidth - margin);
}

/// Vertical position (top) of the moon's phase label (v1.2.60):
/// the label sits [gap] above the moon ([labelHeight] tall), but it
/// must never overlap the header region line ("Punjab, Pakistan").
/// On phones with a large status-bar inset the low moon's label
/// lands on the region line (the user's Dec 5 screenshot: the moon
/// at 6:16 PM demo, progress ~0.09, label at y~107 over the region
/// line at y~103-118). The region line's top edge is [paddingTop]
/// (SafeArea inset) + 18 (scroll padding) + 2 (header padding) +
/// 40 (the 28px city name's measured line height) + 5 (region
/// margin) = [paddingTop] + 65; the region row is 18 tall
/// (measured in a widget probe: city rect 64..104, region rect
/// 109..127 at paddingTop 44). Edge-touch counts as a collision,
/// so the label is lifted whenever it would touch the line — the
/// lift puts its bottom [clearance] above the line. The moon itself
/// never moves. Pure function, unit-tested.
double moonLabelTop({
  required double moonTop,
  required double paddingTop,
  double labelHeight = 15,
  double gap = 10,
  double clearance = 2,
}) {
  final regionTop = paddingTop + 65;
  final regionBottom = regionTop + 18;
  final normalTop = moonTop - (labelHeight + gap);
  final normalBottom = normalTop + labelHeight;
  if (normalTop <= regionBottom && normalBottom >= regionTop) {
    return regionTop - labelHeight - clearance;
  }
  return normalTop;
}

/// Screen position of the moon for [progress] along its nightly arc
/// (v1.2.34, restored v1.2.37): [left] travels from [sideMargin] on the left at
/// moonrise to the same margin on the right at moonset; [top] starts
/// at [baseTop] at the ends and rises [arcHeight] at mid-night
/// (progress 0.5), so the moon climbs as the night goes on and sinks
/// again towards moonset — the same arc idea as the Sun card. Pure
/// function, unit-tested. [width] is the screen width; the moon
/// widget is [moonSize] square (Home: 84 px).
///
/// v1.2.38: the whole arc moved down 16 px (baseTop 118 -> 134, peak
/// top 62 -> 78) at the user's request — the moon sits a little
/// lower in the sky. It still paints below the content, so at
/// mid-travel it slides behind the hero instead of over the text.
///
/// v1.2.47: the arc moved down another 14 px to match the screenshot
/// app exactly (baseTop 134 -> 148, peak top 78 -> 92 — the sidebar's
/// `.arc-moon` values).
({double left, double top}) moonArcPosition({
  required double progress,
  required double width,
  double moonSize = 90,
  double sideMargin = 16,
  double baseTop = 148,
  double arcHeight = 56,
}) {
  final left = sideMargin + progress * (width - 2 * sideMargin - moonSize);
  final top = baseTop - arcHeight * math.sin(progress * math.pi);
  return (left: left, top: top);
}
