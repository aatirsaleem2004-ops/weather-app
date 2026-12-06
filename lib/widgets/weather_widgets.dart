import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../services/moon_phase.dart' as moon_phase;
import '../services/weather_background.dart';
import '../theme/app_theme.dart';

/// Shared Aurora Glass card: white at 12% opacity, 1px white 25%
/// border, 28px radius, soft shadow.
///
/// v1.2.48: the card now ALSO blurs what is behind it (22px, the
/// sidebar's `.card` `backdrop-filter: blur(22px)`). Until now the
/// card was only a translucent fill, so the fixed moon in the
/// background layer showed through almost crisply — when the user
/// scrolled, the moon read as if it were floating ON the cards
/// (NEXT 3 DAYS, AIR QUALITY). With the blur the moon melts into a
/// soft glow behind the cards, exactly like the screenshot app,
/// while the moon's fixed arc position is unchanged.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.radius = 28,
  });

  @override
  Widget build(BuildContext context) {
    // ClipRRect keeps the blur inside the card's rounded corners
    // (BackdropFilter alone would blur a square region).
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Weather condition icon (v1.2.13): the live WeatherAPI condition
/// image, as it was before the v1.2.9 useAnimations integration.
/// WeatherAPI returns a protocol-relative URL (//cdn.weatherapi.com/…),
/// so "https:" is prefixed. When there is no icon URL (demo data) or
/// the image cannot load, a Material icon derived from the condition
/// text is shown instead.
/// v1.2.24 exception: the WeatherAPI overcast/cloudy image (day/122)
/// is a white cloud with a grey duplicate cloud peeking out behind it,
/// so it looks doubled/broken. For overcast/cloudy conditions a single
/// clean white cloud is rendered instead, in live mode and in demo mode.
/// 'Partly cloudy' is not affected — its image is a sun with a small
/// cloud, not the double cloud.
class WeatherIcon extends StatelessWidget {
  final String conditionText;
  final String iconUrl;
  final double size;

  const WeatherIcon({
    super.key,
    required this.conditionText,
    required this.iconUrl,
    this.size = 32,
  });

  IconData get _fallbackIcon {
    final t = conditionText.toLowerCase();
    if (t.contains('thunder')) return Icons.thunderstorm;
    if (t.contains('rain') || t.contains('drizzle') || t.contains('shower')) {
      return Icons.umbrella;
    }
    if (t.contains('snow') || t.contains('sleet') || t.contains('ice')) {
      return Icons.ac_unit;
    }
    if (t.contains('sun') || t.contains('fair') || t.contains('clear')) {
      return Icons.wb_sunny;
    }
    if (t.contains('partly') || t.contains('cloudy')) {
      return Icons.wb_cloudy;
    }
    if (t.contains('fog') || t.contains('mist') || t.contains('haze')) {
      return Icons.foggy;
    }
    return Icons.cloud;
  }

  @override
  Widget build(BuildContext context) {
    // v1.2.24: the WeatherAPI overcast/cloudy image (day/122-style) is a
    // white cloud with a grey duplicate cloud peeking out behind it, so
    // it looks doubled/broken. Render a single clean white cloud for
    // those conditions instead — in live mode AND in demo mode (demo
    // data is Overcast with no icon URL). 'Partly cloudy' is not
    // affected: its image is a sun with a small cloud, not the double
    // cloud, so it keeps the provider image / wb_cloudy fallback.
    final t = conditionText.toLowerCase();
    final isDoubleCloud = t.contains('overcast') ||
        (t.contains('cloudy') && !t.contains('partly'));
    if (isDoubleCloud) {
      return Icon(Icons.cloud, size: size, color: Colors.white);
    }
    final isSunny = _fallbackIcon == Icons.wb_sunny;
    final color = isSunny ? AuroraColors.amber : AuroraColors.cyan;
    final fallback = Icon(_fallbackIcon, size: size, color: color);
    // No icon URL in demo data → show the Material icon.
    if (iconUrl.isEmpty) return fallback;
    // WeatherAPI icon URLs are protocol-relative (//cdn.weatherapi.com/…).
    final url = iconUrl.startsWith('//') ? 'https:$iconUrl' : iconUrl;
    return Image.network(
      url,
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}

String formatHourLabel(DateTime time, {required bool isNow}) {
  if (isNow) return 'Now';
  var hour = time.hour;
  final suffix = hour >= 12 ? 'PM' : 'AM';
  hour = hour % 12;
  if (hour == 0) hour = 12;
  return '$hour $suffix';
}

/// "Updated" clock for the hero feels line (v1.2.47): the sidebar
/// shows "Updated 9:05 PM" — 12-hour clock, no leading zero on the
/// hour, two-digit minutes. [WeatherData.lastUpdated] feeds it (the
/// API's `last_updated` in live mode, load time in demo mode).
String formatUpdatedTime(DateTime time) {
  var hour = time.hour;
  final suffix = hour >= 12 ? 'PM' : 'AM';
  hour = hour % 12;
  if (hour == 0) hour = 12;
  final minutes = time.minute.toString().padLeft(2, '0');
  return '$hour:$minutes $suffix';
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String formatDayLabel(DateTime date, {required bool isToday}) {
  if (isToday) return 'Today';
  return '${_months[date.month - 1]} ${date.day}';
}

/// Sun position along the arc from the current time: 0 = sunrise, 1 =
/// sunset. May be < 0 (before sunrise) or > 1 (after sunset). Times are
/// WeatherAPI strings like '6:48 AM' / '5:10 PM'. Returns 0.5 if either
/// time cannot be parsed or sunset is not after sunrise.
double sunArcProgress({
  required DateTime now,
  required String sunrise,
  required String sunset,
}) {
  int? toMinutes(String s) {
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

  final rise = toMinutes(sunrise);
  final set = toMinutes(sunset);
  if (rise == null || set == null || set <= rise) return 0.5;
  final nowMinutes = now.hour * 60 + now.minute;
  return (nowMinutes - rise) / (set - rise);
}

/// Centre of the sun on the arc for a given progress, in the painter's
/// own coordinate space. Pure function, unit-tested (see
/// test/sun_arc_test.dart).
///
/// The sidebar's SVG is `viewBox="0 0 200 84"`: the arc is the ellipse
/// centred at (100, 74) with rx 86, ry 62, and the horizon line sits at
/// y = 74. In fractions of the paint width W (the paint box is the same
/// 200:84 aspect): centre (0.5W, 0.37W), rx 0.43W, ry 0.31W, horizon
/// 0.37W. The angle is the sidebar's `positionSun()` verbatim:
/// dayAng = π·(1 − progress); x = cx + rx·cos(dayAng),
/// y = cy − ry·sin(dayAng). At 10:25 AM on a 6:48 AM – 5:10 PM day
/// (progress ≈ 0.349) the sun sits at (60.7, 18.9) in viewBox units —
/// ~30% across, ~22% down — exactly where the user's screenshot shows
/// it (measured centroid (59.7, 20.3), within measurement noise).
/// Progress is clamped just past either end (−0.07 / 1.07) so that
/// before sunrise / after sunset the sun rests just below the horizon
/// (dimmed) instead of parking at the sunset end — the v1.2.15
/// behaviour, kept deliberately for the moon-down case; when the moon
/// is up at night the SUN card hides the sun disc and shows the moon
/// instead (v1.2.56, see sunCardMoonProgress).
Offset sunArcCenter({required Size size, required double progress}) {
  final w = size.width;
  final horizonY = size.height * 74 / 84;
  final p = progress.clamp(-0.07, 1.07);
  final a = math.pi * (1 - p);
  return Offset(
    w / 2 + (w * 86 / 200) * math.cos(a),
    horizonY - (w * 62 / 200) * math.sin(a),
  );
}

/// Diameter of the moon on the SUN card arc (v1.2.56): 20px. The
/// sidebar's moon is proportionally smaller (r 7.4 in the 200-wide
/// viewBox, ~10px on a phone), but the SUN card cannot measure its
/// own width — LayoutBuilder refuses intrinsic dimensions under the
/// row's IntrinsicHeight — so the moon is a fixed 20px, big enough
/// for the phase to read at a glance.
const double sunCardMoonSize = 20;

/// Positions the SUN card night moon centred on the arc (v1.2.56).
/// The child's centre sits at [sunArcCenter] for [progress] in the
/// arc box — the same ellipse as the sun, so the moon travels the
/// arc exactly like the sidebar's SUN-card moon.
///
/// A plain Align cannot do this: it aligns the same fractional point
/// of parent and child instead of centring the child, which would
/// push the moon up to (0.5 - fraction) x moonSize off the arc. And
/// LayoutBuilder cannot live under the row's IntrinsicHeight (it
/// refuses intrinsic dimensions). CustomSingleChildLayout sizes
/// itself to the arc box and supports intrinsics, so it works here —
/// but only inside Positioned.fill: as a plain Stack child it would
/// get unbounded height from the Column and try to be infinitely
/// tall (its default getSize is constraints.biggest).
class SunCardMoonLayout extends SingleChildLayoutDelegate {
  final double progress;
  final double moonSize;

  const SunCardMoonLayout({required this.progress, required this.moonSize});

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.tight(Size(moonSize, moonSize));

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final center = sunArcCenter(size: size, progress: progress);
    return Offset(
      center.dx - childSize.width / 2,
      center.dy - childSize.height / 2,
    );
  }

  @override
  bool shouldRelayout(SunCardMoonLayout oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.moonSize != moonSize;
}

/// Progress of the moon on the SUN card arc, or null when the SUN card
/// shows the sun instead (v1.2.56). The sidebar shows a small moon
/// travelling the SUN card arc at night; the Flutter card now does the
/// same: at night, while the moon is up (moonProgress 0..1), the moon
/// takes the arc and the sun disc is hidden; by day, or at night with
/// the moon down, the sun stays — resting dimmed just below the
/// horizon at night (the v1.2.15 behaviour). Pure function,
/// unit-tested.
double? sunCardMoonProgress({
  required DateTime now,
  required String sunrise,
  required String sunset,
  required String moonrise,
  required String moonset,
}) {
  if (!isNight(now: now, sunrise: sunrise, sunset: sunset)) return null;
  return moon_phase.moonProgress(
    now: now,
    moonrise: moonrise,
    moonset: moonset,
  );
}

/// Dashed sun-path arc with the sun positioned by the current time, as in
/// the reference Sun card (sunrise 6:48 am, sunset 5:10 pm).
///
/// v1.2.54: rebuilt to the sidebar's SVG values, line by line. The old
/// painter drew a CIRCLE (radius 0.42W, centre at 0.62 of the paint
/// height) — the sidebar's arc is the ELLIPSE rx 86 / ry 62 in a
/// 200×84 viewBox, i.e. a flatter, wider arc whose peak sits 62 units
/// above the horizon, not 84. The old sun was also too big (disc r 8,
/// rays to 16, two flat glow circles) and had no inner highlight; the
/// sidebar's sun is a radial-gradient glow (r 15, 0.5 → 0.16 at 55% →
/// 0), 8 rays from r 10.2 to 13 at width 1.8 / opacity 0.85, a disc of
/// r 7.4, and a lighter #ffc95e highlight (r 4.6 at −1.6, −1.6, opacity
/// 0.75) — all visible in the user's screenshot, which wins over the
/// v1.2.15 "no inner dot" rule. Arc dashes are the SVG's "5 6"
/// (dash 5 units, gap 6), stroke white 0.85 at width 2; the horizon
/// line runs from x 4 to 196, white 0.4 at width 1.5. All sizes are
/// fractions of the paint width, so the card scales exactly like the
/// SVG. Outside daylight the sun rests just below the horizon, dimmed
/// (v1.2.15, kept).
class SunArcPainter extends CustomPainter {
  final double progress; // 0 = sunrise, 1 = sunset

  /// False at night while the moon is on the arc (v1.2.56): the arc
  /// and horizon still draw, but the sun disc is hidden.
  final bool showSun;

  const SunArcPainter({required this.progress, this.showSun = true});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final horizonY = size.height * 74 / 84;
    final cx = w / 2;
    final rx = w * 86 / 200;
    final ry = w * 62 / 200;
    // Dashed arc: walk the ellipse in small steps, accumulating arc
    // length, and draw only while inside a dash (5 units on, 6 off).
    final dashPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..strokeWidth = w * 2 / 200
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt;
    final dashLen = w * 5 / 200;
    final gapLen = w * 6 / 200;
    final path = Path();
    var theta = math.pi;
    var prevX = cx + rx * math.cos(theta);
    var prevY = horizonY + ry * math.sin(theta);
    path.moveTo(prevX, prevY);
    var inDash = true;
    var run = 0.0;
    const step = 0.01;
    while (theta < math.pi * 2) {
      theta += step;
      if (theta > math.pi * 2) theta = math.pi * 2;
      final nx = cx + rx * math.cos(theta);
      final ny = horizonY + ry * math.sin(theta);
      run += math.sqrt(
        (nx - prevX) * (nx - prevX) + (ny - prevY) * (ny - prevY),
      );
      if (inDash) {
        path.lineTo(nx, ny);
      } else {
        path.moveTo(nx, ny);
      }
      if (run >= (inDash ? dashLen : gapLen)) {
        run = 0.0;
        inDash = !inDash;
        if (inDash) path.moveTo(nx, ny);
      }
      prevX = nx;
      prevY = ny;
    }
    canvas.drawPath(path, dashPaint);
    // Horizon line.
    canvas.drawLine(
      Offset(w * 4 / 200, horizonY),
      Offset(w * 196 / 200, horizonY),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.4)
        ..strokeWidth = w * 1.5 / 200,
    );
    // Sun on the arc — skipped when the moon takes it (v1.2.56).
    if (showSun) {
      final dayTime = progress >= 0 && progress <= 1;
      final center = sunArcCenter(size: size, progress: progress);
      // Night dims the whole sun (v1.2.15, kept).
      final dim = dayTime ? 1.0 : 0.45;
      final amber = AuroraColors.amber;
      // Soft glow: the sidebar's radial gradient (0.5 → 0.16 at 55% → 0).
      final glowR = w * 15 / 200;
      canvas.drawCircle(
        center,
        glowR,
        Paint()
          ..shader = ui.Gradient.radial(
            center,
            glowR,
            [
              amber.withValues(alpha: 0.5 * dim),
              amber.withValues(alpha: 0.16 * dim),
              amber.withValues(alpha: 0.0),
            ],
            const [0.0, 0.55, 1.0],
          ),
      );
      // Short rays.
      final rayPaint = Paint()
        ..color = amber.withValues(alpha: 0.85 * dim)
        ..strokeWidth = w * 1.8 / 200
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 8; i++) {
        final ra = i * math.pi / 4;
        final dir = Offset(math.cos(ra), math.sin(ra));
        canvas.drawLine(
          center + dir * (w * 10.2 / 200),
          center + dir * (w * 13 / 200),
          rayPaint,
        );
      }
      // Single filled disc.
      canvas.drawCircle(
        center,
        w * 7.4 / 200,
        Paint()..color = amber.withValues(alpha: dim),
      );
      // Lighter inner highlight, offset up-left (the sidebar's #ffc95e
      // dot — the v1.2.15 "no inner dot" rule is superseded by the
      // screenshot, which shows it).
      canvas.drawCircle(
        center + Offset(-w * 1.6 / 200, -w * 1.6 / 200),
        w * 4.6 / 200,
        Paint()
          ..color = const Color(0xFFFFC95E).withValues(alpha: 0.75 * dim),
      );
    }
  }

  @override
  bool shouldRepaint(covariant SunArcPainter old) =>
      old.progress != progress || old.showSun != showSun;
}

IconData lifeIndexIcon(String key) {
  switch (key) {
    case 'sunscreen':
      return Icons.light_mode;
    case 'exercise':
      return Icons.sports_basketball;
    case 'clothing':
      return Icons.checkroom;
    case 'health':
      return Icons.medication;
    case 'sightseeing':
      return Icons.luggage;
    case 'mosquito':
      return Icons.bug_report;
    default:
      return Icons.info_outline;
  }
}

/// Animated (useAnimations Lottie) asset for a Life Index item, or null
/// when the catalog has no matching icon. Checked against
/// https://useanimations.com/icons.json (300 icons): there is NO
/// shirt/clothing icon and NO bug/mosquito/insect icon, so 'clothing'
/// and 'mosquito' return null. 'clothing' is animated in code instead
/// ([AnimatedClothingIcon] sways the checkroom glyph); 'mosquito' keeps
/// its static Material icon.
String? lifeIndexAnimationAsset(String key) {
  switch (key) {
    case 'sunscreen':
      return 'assets/animations/shield.json';
    case 'exercise':
      return 'assets/animations/activity.json';
    case 'health':
      return 'assets/animations/thermometer.json';
    case 'sightseeing':
      return 'assets/animations/camera.json';
    default:
      return null;
  }
}
