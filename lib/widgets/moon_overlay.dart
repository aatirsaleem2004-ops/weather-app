// Moon overlay — a REAL moon photograph with a phase shadow (v1.2.30).
//
// The user said the drawn moon looked cartoonish ("bohat hi fazool"),
// so the moon is now a real photograph: "Full Moon Luc Viatour.jpg"
// by Luc Viatour (Wikimedia Commons, CC BY-SA 3.0 — replaced the
// v1.2.30 Revera photo in v1.2.31 to match his reference), cropped
// square around the disc and bundled as assets/images/moon.jpg
// (640x640, 93 KB). The photo itself provides the craters, maria and
// texture — the cartoon CustomPainter craters/shading are gone.
//
// The phase still comes from lib/services/moon_phase.dart, but it is
// now applied as a DARK SHADOW over the photo — same terminator math
// as the old drawn moon (lit side right when waxing, left when
// waning; new moon = photo fully darkened, full moon = photo fully
// visible). The shadow is the disc minus the lit region (Path.combine
// difference), so its outer edge is the disc circle itself — no
// square corners or hard straight edges stick out of the disc — and
// the whole thing is clipped in a circle as well.
//
// The moon sits ABOVE the Ken Burns zoom layer (it is placed in the
// background Stack after the photo/scrim, never inside KenBurns), so
// the slow zoom never moves or distorts it — it stays stable in the
// upper sky. It is only shown when the night photo is active; callers
// gate it on WeatherBackground.isNight, so day photos never get a
// moon.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/moon_phase.dart';

/// A real photograph of the moon for the night background.
///
/// [date] is the moment whose phase is shown (usually DateTime.now(),
/// refreshed by the caller's 5-minute day/night timer). [size] is the
/// full widget size including the glow; the photo disc itself is about
/// 64% of it, so the glow never clips.
///
/// [image] is a test-only override for the moon photo; production
/// always uses the bundled real moon photo (assets/images/moon.jpg).
class MoonOverlay extends StatelessWidget {
  final DateTime date;
  final double size;
  final ImageProvider? image;

  const MoonOverlay(
      {super.key, required this.date, this.size = 90, this.image});

  @override
  Widget build(BuildContext context) {
    final phase = moonPhase(date);
    final discDiameter = size * 0.64;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Soft glow behind the disc — but ONLY around the lit part
          // (v1.2.33), so the dark half melts into the black sky with
          // no halo or rim. See MoonGlowPainter.
          CustomPaint(
            size: Size(size, size),
            painter: MoonGlowPainter(phase),
          ),
          // Real moon photo, circular, with the phase shadow on top.
          SizedBox(
            width: discDiameter,
            height: discDiameter,
            child: ClipOval(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image(
                    image: image ??
                        const AssetImage('assets/images/moon.jpg'),
                    fit: BoxFit.cover,
                  ),
                  CustomPaint(
                    painter: MoonPhaseShadowPainter(phase),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Paints the soft glow behind the moon — but ONLY around the lit
/// part (v1.2.33).
///
/// The old glow was a full circle behind the disc, so the dark /
/// unlit half got a glowing halo and a bright rim too. The user
/// showed his reference half moon, where the dark half simply melts
/// into the black sky with no border at all — only the lit part
/// glows. The glow is now clipped to the lit region (same terminator
/// math as the shadow, via [MoonPhaseShadowPainter.litRegionFor])
/// plus the lit half-plane outside the disc, so the halo follows the
/// lit shape exactly and the dark side has no halo or rim. Near-full
/// moon (illumination >= 0.97) the whole disc is lit, so the glow is
/// unclipped. The glow strength also scales with illumination
/// ([alphaFactorFor]) so a new moon — nearly all dark — carries no
/// ghost halo at all.
class MoonGlowPainter extends CustomPainter {
  final MoonPhase phase;

  MoonGlowPainter(this.phase);

  /// Glow strength for [phase]: 0 at new moon, 1 from half moon on.
  /// A nearly-dark moon should not carry a halo on its lit side.
  static double alphaFactorFor(MoonPhase phase) =>
      (phase.illumination * 2).clamp(0.0, 1.0);

  /// The region the glow may paint in: the lit part of the disc plus
  /// the lit half-plane outside it (so the halo hugs the lit limb).
  /// Exposed (and unit-tested) so the geometry can be checked without
  /// painting: at the quarters the clip must stay entirely on the lit
  /// side of the disc centre; at full moon it is the whole canvas.
  static Path glowClipFor(
      MoonPhase phase, Offset center, double discR, Size canvasSize) {
    if (phase.illumination >= 0.97) {
      // Essentially full: the whole disc is lit, glow all around.
      return Path()..addRect(Offset.zero & canvasSize);
    }
    final disc = Path()
      ..addOval(Rect.fromCircle(center: center, radius: discR));
    final litInDisc = Path.combine(
      PathOperation.intersect,
      MoonPhaseShadowPainter.litRegionFor(phase, center, discR),
      disc,
    );
    // Outside the disc the halo may only appear on the lit side of
    // the centre line (right while waxing, left while waning) — the
    // terminator always meets the disc at its top and bottom, so the
    // centre line is the exact divider for the outer halo.
    final halfPlane = phase.isWaxing
        ? Rect.fromLTRB(center.dx, 0, canvasSize.width, canvasSize.height)
        : Rect.fromLTRB(0, 0, center.dx, canvasSize.height);
    return Path.combine(
      PathOperation.union,
      litInDisc,
      Path()..addRect(halfPlane),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final factor = alphaFactorFor(phase);
    if (factor <= 0) return;
    final center = Offset(size.width / 2, size.height / 2);
    final discR = size.width * 0.32;
    canvas.save();
    canvas.clipPath(glowClipFor(phase, center, discR, size));
    // Same radial gradient as the old full-circle glow, resolved
    // against the same box — only the clip is new.
    final gradient = RadialGradient(
      radius: 0.52,
      colors: [
        const Color(0xFFF5F0C8).withValues(alpha: 0.60 * factor),
        const Color(0xFFF5F0C8).withValues(alpha: 0.18 * factor),
        Colors.transparent,
      ],
      stops: const [0.0, 0.55, 1.0],
    );
    canvas.drawCircle(
      center,
      size.width / 2,
      Paint()
        ..shader =
            gradient.createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(MoonGlowPainter oldDelegate) =>
      oldDelegate.phase.ageDays != phase.ageDays ||
      oldDelegate.phase.illumination != phase.illumination;
}

/// Paints the dark phase shadow over the real moon photo.
///
/// The shadow is the disc minus the lit region, built with
/// Path.combine so its outer edge is exactly the disc circle — no
/// square corners or straight edges stick out of the disc. Lit region
/// (same terminator math as the old drawn moon): the lit half (right
/// while waxing, left while waning) plus, for gibbous, the terminator
/// ellipse bulging past the half; for crescent, the terminator ellipse
/// cut out of the lit half. k = |cos(phaseAngle)| is the terminator
/// ellipse's semi-axis as a fraction of r (1 at new/full, 0 at the
/// quarters).
///
/// SOFT TERMINATOR (v1.2.32): the user showed a reference half moon
/// where the light fades gradually into dark instead of a hard cut,
/// so the shadow is painted with a Gaussian blur
/// (MaskFilter.blur, sigma = 6% of the disc radius). The blur is
/// clipped to the disc by the caller's ClipOval, so the moon's outer
/// rim stays crisp while the terminator edge feathers — light fades
/// into dark over a soft band, like a real photograph. The dark side
/// itself is nearly black (alpha 0.96), with just a whisper of the
/// photo showing through (earthshine).
class MoonPhaseShadowPainter extends CustomPainter {
  final MoonPhase phase;

  MoonPhaseShadowPainter(this.phase);

  /// The lit region for [phase] inside a disc of radius [r] centred
  /// at [center]: the lit half (right while waxing, left while
  /// waning) plus, for gibbous, the terminator ellipse bulging past
  /// the half; for crescent, the terminator ellipse cut out of the
  /// lit half. k = |cos(phaseAngle)| is the terminator ellipse's
  /// semi-axis as a fraction of r (1 at new/full, 0 at the quarters).
  /// Shared by [shadowPathFor] and the glow painter, so the glow and
  /// the shadow always agree on where the light is. The region is
  /// NOT clipped to the disc here — callers that need it inside the
  /// disc intersect it with the disc themselves.
  static Path litRegionFor(MoonPhase phase, Offset center, double r) {
    final k = math.cos(phase.phaseAngle).abs();
    // Lit half: right while waxing, left while waning.
    final halfRect = phase.isWaxing
        ? Rect.fromLTRB(
            center.dx, center.dy - r, center.dx + r, center.dy + r)
        : Rect.fromLTRB(
            center.dx - r, center.dy - r, center.dx, center.dy + r);
    final lit = Path()..addRect(halfRect);
    if (k > 0.01) {
      final terminator = Path()
        ..addOval(Rect.fromCenter(
            center: center, width: 2 * r * k, height: 2 * r));
      if (phase.illumination > 0.5) {
        // Gibbous: lit bulges past the half.
        return Path.combine(PathOperation.union, lit, terminator);
      } else if (phase.illumination < 0.5) {
        // Crescent: dark bite out of the lit half.
        return Path.combine(PathOperation.difference, lit, terminator);
      }
    }
    // Quarters (k ~ 0): exactly half lit.
    return lit;
  }

  /// The shadow path for [phase] inside a disc of radius [r] centred
  /// at [center]. Exposed (and unit-tested) so the geometry can be
  /// checked without painting: the shadow must always stay inside
  /// the disc, must be the whole disc at new moon, and must be empty
  /// at full moon.
  static Path shadowPathFor(MoonPhase phase, Offset center, double r) {
    final disc = Path()..addOval(Rect.fromCircle(center: center, radius: r));
    return Path.combine(
        PathOperation.difference, disc, litRegionFor(phase, center, r));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;
    final path = shadowPathFor(phase, center, r);
    // Nearly black dark blue-black (alpha 0.96): the unlit side is
    // almost black, with just a whisper of the photo showing through
    // (earthshine). The blur feathers only the terminator edge — the
    // disc's outer rim stays crisp because the caller clips this
    // paint to the disc with ClipOval.
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF0B1020).withValues(alpha: 0.96)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.06),
    );
  }

  @override
  bool shouldRepaint(MoonPhaseShadowPainter oldDelegate) =>
      oldDelegate.phase.ageDays != phase.ageDays ||
      oldDelegate.phase.illumination != phase.illumination;
}
