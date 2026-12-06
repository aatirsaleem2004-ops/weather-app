// MoonPhase widget (v1.2.35, fixes v1.2.36) — the user's own moon
// photo, showing the real phase.
//
// The user attached his own moon image (a circular moon on a
// transparent background) and asked for a reusable widget that shows
// the real moon phase with it — replacing the old MoonOverlay (which
// drew its phase as a near-black shadow over the Luc Viatour photo).
//
// v1.2.40: the phase mask was broken — the lit layer drew the photo
// first and then the lit path with BlendMode.dstIn, but a dstIn draw
// only touches the pixels its shape covers, so it could never erase
// the photo outside the lit region: the moon rendered as a full
// bright moon at EVERY phase (measured: New Moon centre 183.7
// instead of the dim ~69; Last Quarter dark side 176.5 instead of
// ~69). Fixed by drawing the mask FIRST and the photo with
// BlendMode.srcIn (see _MoonPhasePainter). The photo itself was
// never blurry — full-moon pixels matched the raw asset exactly
// (plateau 182.4, rim transition 0px, same interior detail).
//
// v1.2.39: the phase label is now 10px ABOVE the moon (was below it),
// centred over it (see _DynamicBackground in home_screen.dart).
//
// v1.2.37: the moon floats on its nightly arc again (see
// _DynamicBackground in home_screen.dart): at moonrise it is on the
// left, it climbs to the top at mid-night and sinks to the right at
// moonset. The phase label ("Last Quarter · 45% lit") travels with
// it, 10px below the moon. The hero is the condition icon only.
//
// v1.2.36 bug fixes (the user reported all five; the phase shape
// logic is untouched — it was correct):
//   1. Dark SQUARE behind the moon: the PNG's moon disc is LARGER
//      than its frame — the disc's surface reaches all four edges
//      of the image (only the corners are transparent), so the dim
//      layer, rendered unclipped, showed a flat-sided dark square.
//      The moon layers are now clipped with a ClipOval, so only the
//      disc shows. (The glow stays OUTSIDE the clip — it is a soft
//      halo that must bleed past the disc.)
//   2. Blurry moon: the asset is now the user's 600px HD image
//      (assets/images/moon.png, PNG — never JPG), shown at 84px,
//      with FilterQuality.high on both moon images.
//   3. Dark side too black: the dim layer is now ~10% brightness
//      with a clearly visible NAVY tint — the darkest pixel is
//      (28, 42, 84), never pure black (see [moonDimColorMatrix]).
//   4. The illumination label ("Last Quarter · 45% lit") used to be
//      overlaid at the bottom of the disc, where it touched the
//      moon. It now lives OUTSIDE this widget: in the hero in
//      v1.2.36, and travelling with the moon on the arc since
//      v1.2.37 (10px below the moon, centred under it).
//   5. Cloud alignment: in v1.2.36 the moon and cloud shared one Row
//      with CrossAxisAlignment.center and a 26px gap; this widget's
//      layout size is exactly [size], so their centers aligned.
//      Since v1.2.37 the hero is the condition icon only — the moon
//      floats on the arc instead.
//
// How it works:
//   - The moon photo is drawn TWICE. Underneath, a dimmed copy at
//     ~10% brightness with a navy tint — so the dark part is a very
//     dim navy moon, NOT pure black and NOT a flat black
//     half-circle. On top, the lit part of the same photo, masked by
//     the lit region (see [moonLitRegionPath]) with a ~2px blurred
//     mask edge, so the terminator fades naturally instead of
//     cutting hard.
//   - A very soft white-blue outer glow (~18px blur, low opacity)
//     sits around the whole disc.
//   - The illumination percent and phase name are NOT shown here
//     any more — the label travels with the moon on the arc, 10px
//     below it (see _DynamicBackground in home_screen.dart).
//
// Phase shape (northern hemisphere), using the spec's math exactly:
//   q = phase if phase <= 0.5 else (1 - phase); k = cos(2 * PI * q);
//   terminator width rx = R * |k|. The lit region is the right half
//   of the disc plus/minus the terminator half-ellipse (width rx,
//   height R): k > 0 bulges right (crescent, thin sliver), k < 0
//   bulges left (gibbous, fat). Waning flips the region horizontally,
//   so the lit side is on the left. Sanity: new moon ≈ 0 lit, first
//   quarter = right half, full moon = whole disc, last quarter = left
//   half (see test/moon_phase_test.dart).
//
// Example — waning gibbous (phase 0.62, lit on the left):
// ```dart
// MoonPhase(
//   phase: 0.62,
//   size: 84,
// )
// ```
//
// No pure black (#000) is used anywhere on the moon: the darkest
// pixel of the dim layer is the navy tint (28, 42, 84) — see
// [moonDimColorMatrix].

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// The lit region of the moon for [phase] (0..1) inside a disc of
/// radius [r] centred at [center] — pure function, unit-tested.
///
/// 0 = New Moon, 0.25 = First Quarter, 0.5 = Full Moon,
/// 0.75 = Last Quarter, 1 = New Moon again. Waxing (0..0.5) is lit
/// on the right; waning (0.5..1) is the same shape flipped, lit on
/// the left. The region is always clipped to the disc, so nothing
/// sticks out of the moon.
Path moonLitRegionPath(double phase, Offset center, double r) {
  final p = phase.clamp(0.0, 1.0);
  final q = p <= 0.5 ? p : 1 - p;
  final k = math.cos(2 * math.pi * q);
  final rx = r * k.abs();
  // Waxing lit region (lit on the right): the right half of the disc.
  var lit = Path()
    ..addRect(
      Rect.fromLTRB(center.dx, center.dy - r, center.dx + r, center.dy + r),
    );
  if (rx > 0.01) {
    final terminator = Path()
      ..addOval(
        Rect.fromCenter(center: center, width: 2 * rx, height: 2 * r),
      );
    if (k > 0) {
      // Crescent: the terminator ellipse cuts a bite out of the lit
      // half, leaving a thin sliver on the right.
      lit = Path.combine(PathOperation.difference, lit, terminator);
    } else {
      // Gibbous: the lit area bulges past the half.
      lit = Path.combine(PathOperation.union, lit, terminator);
    }
  }
  final disc = Path()
    ..addOval(Rect.fromCircle(center: center, radius: r));
  lit = Path.combine(PathOperation.intersect, lit, disc);
  if (p > 0.5) {
    // Waning: flip the lit region horizontally (lit on the left):
    // x' = -x + 2 * center.dx.
    final flip = Matrix4.identity()
      ..setEntry(0, 0, -1.0)
      ..setEntry(0, 3, 2 * center.dx);
    lit = lit.transform(flip.storage);
  }
  return lit;
}

/// The dimming applied to the moon photo for the dark part: ~10%
/// brightness with a clearly visible NAVY tint, never pure black.
/// A black pixel of the photo (0, 0, 0) becomes (28, 42, 84) — a
/// dark navy, not black. Unit-tested (see test/moon_phase_test.dart).
const List<double> moonDimColorMatrix = <double>[
  0.10, 0, 0, 0, 28,
  0, 0.10, 0, 0, 42,
  0, 0, 0.10, 0, 84,
  0, 0, 0, 1, 0,
];

/// Shows the real moon phase using the user's own moon photo.
///
/// [phase] is 0..1 (0 = New Moon, 0.25 = First Quarter, 0.5 = Full
/// Moon, 0.75 = Last Quarter, 1 = New Moon again). [size] is the
/// widget's layout size (default 84); the disc fills it exactly,
/// so a Row with CrossAxisAlignment.center aligns the moon's center
/// with its neighbours.
///
/// [image] is a test-only override for the moon photo; production
/// always uses the bundled photo (assets/images/moon.png, the user's
/// 600px HD transparent PNG).
class MoonPhase extends StatefulWidget {
  final double phase;
  final double size;
  final ImageProvider? image;

  const MoonPhase({
    super.key,
    required this.phase,
    this.size = 84,
    this.image,
  });

  @override
  State<MoonPhase> createState() => _MoonPhaseState();
}

class _MoonPhaseState extends State<MoonPhase> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ui.Image? _image;

  ImageProvider get _provider =>
      widget.image ?? const AssetImage('assets/images/moon.png');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveImage();
  }

  @override
  void didUpdateWidget(MoonPhase oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image) _resolveImage();
  }

  void _resolveImage() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    final stream = _provider.resolve(createLocalImageConfiguration(context));
    _stream = stream;
    _listener = ImageStreamListener((ImageInfo info, bool _) {
      if (!mounted) return;
      setState(() => _image = info.image);
    });
    stream.addListener(_listener!);
  }

  @override
  void dispose() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        // The soft glow bleeds ~18px past the disc; let it.
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // Very soft white-blue outer glow around the whole disc.
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFBFD4FF).withValues(alpha: 0.25),
                  blurRadius: 18,
                ),
              ],
            ),
          ),
          // The moon itself, clipped to a circle: the photo's disc
          // is LARGER than its frame (its surface reaches all four
          // edges; only the corners are transparent), so rendering
          // it unclipped shows a flat-sided dark square behind the
          // lit moon (v1.2.36 bug 1). The clip keeps only the disc.
          // The glow stays OUTSIDE this clip — it must bleed past
          // the disc, and clipping it would cut the halo off.
          ClipOval(
            child: SizedBox(
              width: size,
              height: size,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // The dark part: the full moon photo dimmed to
                  // ~10% brightness with a clearly visible navy
                  // tint — a very dim navy moon, never pure black
                  // (darkest pixel is the navy tint 28, 42, 84).
                  // 600px HD asset shown at 84px, high filter
                  // quality, so it stays sharp (v1.2.36 bugs 2, 3).
                  ColorFiltered(
                    colorFilter:
                        const ColorFilter.matrix(moonDimColorMatrix),
                    child: Image(
                      image: _provider,
                      width: size,
                      height: size,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.high,
                    ),
                  ),
                  // The lit part: the same photo at full brightness,
                  // masked to the lit region with a ~2px blurred
                  // mask edge, so the terminator fades naturally.
                  SizedBox(
                    width: size,
                    height: size,
                    child: CustomPaint(
                      painter: _MoonPhasePainter(
                        image: _image,
                        phase: widget.phase,
                      ),
                    ),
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

/// Paints the lit part of the moon photo: the photo is kept only where
/// the lit region is ([moonLitRegionPath]), with the mask edge blurred
/// ~2px (MaskFilter.blur) so the terminator looks natural, not sharp.
/// The layer is the disc's bounding square, so the blur is cut at the
/// disc rim — the rim stays crisp, only the terminator feathers.
///
/// v1.2.40 fix — the mask order matters: the old code drew the photo
/// FIRST and then the lit path with BlendMode.dstIn, but a dstIn draw
/// only touches the pixels its shape covers, so it can never erase
/// the photo OUTSIDE the lit region. Measured: the moon rendered as
/// a full bright moon at EVERY phase (New Moon centre 183.7 instead
/// of the dim ~69; Last Quarter dark side 176.5 instead of ~69).
/// The working order is mask FIRST, then the photo with
/// BlendMode.srcIn, which keeps the photo only where the mask is
/// opaque. The photo's own transparent corners stay transparent
/// (srcIn multiplies alphas), and the outer ClipOval still clips
/// the disc.
class _MoonPhasePainter extends CustomPainter {
  final ui.Image? image;
  final double phase;

  _MoonPhasePainter({required this.image, required this.phase});

  @override
  void paint(Canvas canvas, Size size) {
    final img = image;
    if (img == null) return;
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;
    final dstRect = Rect.fromCircle(center: center, radius: r);
    canvas.saveLayer(dstRect, Paint());
    // 1. The lit-region mask (opaque white — only its alpha matters
    // for srcIn), blurred ~2px so the terminator feathers.
    canvas.drawPath(
      moonLitRegionPath(phase, center, r),
      Paint()
        ..color = Colors.white
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    // 2. The photo, kept only where the mask is opaque (srcIn).
    // 600px HD asset shown at 84px: high filter quality keeps the
    // downscale sharp instead of blurry (v1.2.36 bug 2).
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      dstRect,
      Paint()
        ..blendMode = BlendMode.srcIn
        ..filterQuality = FilterQuality.high,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MoonPhasePainter oldDelegate) =>
      oldDelegate.image != image || oldDelegate.phase != phase;
}
