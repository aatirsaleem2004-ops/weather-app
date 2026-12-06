// Ken Burns effect — slow zoom in / out on a background photo (v1.2.26).
//
// The photo gently scales 1.0 → 1.12 → 1.0 over a 20-second cycle
// (10 s out, 10 s back, ease-in-out), looping forever. The scale never
// drops below 1.0, and the photo is always BoxFit.cover full-screen, so
// the edges never show a gap — the zoom only crops a little deeper into
// the photo at the peak, which is exactly the Ken Burns look.
//
// Used around the background Image.network in Home, the Map screen and
// the map tap sheet. The 800 ms AnimatedSwitcher crossfade still owns
// the photo *change*; Ken Burns only owns the slow movement while a
// photo is on screen.

import 'package:flutter/material.dart';

class KenBurns extends StatefulWidget {
  final Widget child;

  /// v1.2.60: freeze the zoom while the user is scrolling Home
  /// (the per-frame rebuild + glass-card blur recompute is what
  /// lags the scroll). When [paused] is true the controller stops
  /// at its current scale — never below 1.0 — and when it is false
  /// again the loop resumes from exactly that scale (repeat()
  /// starts from the controller's current value; the controller is
  /// never reset or recreated). Defaults to false (animating).
  final bool paused;

  const KenBurns({super.key, required this.child, this.paused = false});

  @override
  State<KenBurns> createState() => _KenBurnsState();
}

class _KenBurnsState extends State<KenBurns>
    with SingleTickerProviderStateMixin {
  /// One full zoom in + out cycle.
  static const Duration cycle = Duration(seconds: 20);

  /// Peak zoom — 12% in, slow enough to feel calm, not seasick.
  static const double peakScale = 1.12;

  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(duration: cycle, vsync: this);
    // v1.2.60: start paused if requested (a new photo arriving
    // mid-scroll must not start zooming under the user's finger).
    if (!widget.paused) _controller.repeat();
    _scale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: peakScale)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: Tween(begin: peakScale, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      ),
    ]).animate(_controller);
  }

  @override
  void didUpdateWidget(KenBurns oldWidget) {
    super.didUpdateWidget(oldWidget);
    // v1.2.60: pause/resume without resetting — stop() freezes the
    // current value, repeat() resumes from it (see repeat() in the
    // Flutter SDK: the repeating simulation starts at _value).
    if (widget.paused != oldWidget.paused) {
      if (widget.paused) {
        _controller.stop();
      } else {
        _controller.repeat();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _scale,
      builder: (_, child) => Transform.scale(
        scale: _scale.value,
        alignment: Alignment.center,
        child: child,
      ),
      child: widget.child,
    );
  }
}
