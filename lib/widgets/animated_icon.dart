import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../theme/app_theme.dart';

/// Animated icons from useAnimations (https://useanimations.com) — free
/// MIT licence, no attribution needed. The 30 Lottie JSON files live in
/// assets/animations/ and are registered in pubspec.yaml.
///
/// NAMING (v1.2.20 — latent-crash fix): every "ty":"st" stroke and
/// "ty":"fl" fill item in those JSONs MUST carry a "nm" name. The
/// stroke-colour delegate below uses the ['**'] wildcard keypath, and
/// lottie 3.3.3's MiscUtils.resolveKeyPath does `content.name!` — an
/// unnamed stroke/fill crashes the app with `Null check operator used
/// on a null value` the moment its composition loads (on a real phone
/// the icons rendered blank/grey). The shipped files originally had
/// NO names at all (69 strokes + 1 fill); they were named
/// stroke-1… / fill-1 per file — v1.2.42 added chevron-left (1 stroke),
/// minus (1) and plus-circle (2), named the same way. If you add a new
/// icon JSON, name its strokes/fills the same way —
/// test/lottie_delegate_crash_test.dart fails the suite if any bundled
/// file breaks this rule.
///
/// COLOUR: every useAnimations icon is drawn in a single BLACK stroke —
/// checked in the JSON files (all stroke colours are (0,0,0,1); the only
/// exception is visibility.json, which also has a white fill that already
/// reads on dark). Black on this app's dark glass background would be
/// invisible, so the strokes are recoloured with a Lottie
/// [ValueDelegate.strokeColor] to [color] — cyan #38E1FF
/// ([AuroraColors.cyan], the same blueish colour as the search icon) by
/// default (v1.2.14: was white). The fill delegate is deliberately NOT
/// applied, so visibility.json's white fill stays white. Callers that
/// pass an explicit colour keep it: the More details dialog passes cyan
/// explicitly (v1.2.52: its old Colors.black54 icons were invisible on
/// the dark dialog); the sun stays amber; map pins stay amber
/// (favourites) / red (tapped point); the heart stays white while a
/// place is NOT favourited and turns cyan when it is.

/// Weather condition text (+ whether it is night) → animated asset.
/// Night is detected from the WeatherAPI icon URL, which contains
/// "/day/" or "/night/" (see [isNightIcon]).
String conditionAnimationAsset(String conditionText, {bool isNight = false}) {
  final t = conditionText.toLowerCase();
  if (t.contains('thunder')) {
    return 'assets/animations/cloud-lightning.json';
  }
  if (t.contains('rain') || t.contains('drizzle') || t.contains('shower')) {
    return 'assets/animations/cloud-rain.json';
  }
  if (t.contains('snow') ||
      t.contains('sleet') ||
      t.contains('ice') ||
      t.contains('blizzard')) {
    return 'assets/animations/cloud-snow.json';
  }
  if (isNight) return 'assets/animations/moon.json';
  if (t.contains('sun') || t.contains('clear') || t.contains('fair')) {
    return 'assets/animations/sun.json';
  }
  if (t.contains('fog') || t.contains('mist') || t.contains('haze')) {
    return 'assets/animations/cloud.json';
  }
  if (t.contains('wind')) return 'assets/animations/wind.json';
  return 'assets/animations/cloud.json';
}

/// True when a WeatherAPI condition icon URL is a night icon
/// (…/night/113.png). Empty / day URLs are not night.
bool isNightIcon(String iconUrl) => iconUrl.contains('/night/');

/// A single useAnimations Lottie icon, tinted [color] so it is visible
/// on the dark glass background. Loops by default; pass [repeat: false]
/// for small action-button icons, which play once when they appear.
///
/// SPEED (v1.2.10): every animation plays at HALF speed — the
/// [AnimationController] duration is set to twice the composition's own
/// duration when the file loads, so the motion is visibly slower.
///
/// DELAYED START (v1.2.16): [startDelay] holds the icon on its first
/// frame for that long after the file loads before playback starts
/// (the Home header Earth + search icons wait 10 s). The delay is
/// guarded by [State.mounted], so disposing the widget first is safe.
///
/// PRESS-ONLY (v1.2.16): pass [autoStart: false] and the icon never
/// plays on its own — it sits on its first frame until [playOnce] is
/// called (via a [GlobalKey] to the [AnimatedAppIconState], e.g. the
/// Home header settings gear). [playOnce] plays the animation once
/// and returns to the first frame.
///
/// WAIT-FOR-ANIMATION (v1.2.19): [playOnce] takes an optional
/// [onComplete] callback, called only after the animation has
/// finished and the icon is back on its first frame — the Home
/// header uses it so Settings opens only AFTER the gear has spun.
/// The press play runs at NORMAL speed (the composition's own
/// duration), not the 0.5x half-speed of the looping icons, so the
/// wait before Settings opens stays short.
///
/// TOGGLE MORPH (v1.2.44): [playForward] / [playReverse] drive a
/// toggle-style icon (the Location page's search-to-x) between its two
/// end states and STAY there — forward ends on the X, reverse ends on
/// the magnifier. Unlike [playOnce] they never reset, and a reverse
/// called mid-forward simply turns the animation around from its
/// current frame. Both run at NORMAL speed (the composition's own
/// duration), like the press plays.
class AnimatedAppIcon extends StatefulWidget {
  final String asset;
  final double size;
  final Color color;
  final bool repeat;
  final Duration startDelay;
  final bool autoStart;

  /// Shown if the Lottie file cannot be loaded.
  final Widget? fallback;

  const AnimatedAppIcon({
    super.key,
    required this.asset,
    this.size = 24,
    this.color = AuroraColors.cyan,
    this.repeat = true,
    this.startDelay = Duration.zero,
    this.autoStart = true,
    this.fallback,
  });

  @override
  State<AnimatedAppIcon> createState() => AnimatedAppIconState();
}

class AnimatedAppIconState extends State<AnimatedAppIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _pendingPlayOnce = false;
  VoidCallback? _pendingPlayOnceCallback;
  Duration? _compositionDuration;
  Timer? _delayTimer;

  /// Toggle-morph (v1.2.44): a morph requested before the file loaded
  /// (1 = forward, 2 = reverse; the latest request wins). Played in
  /// onLoaded once the composition arrives.
  int _pendingMorph = 0;

  /// The status listener of the in-flight morph play, so a new morph
  /// request replaces it instead of stacking listeners.
  void Function(AnimationStatus)? _morphListener;

  /// True once the Lottie file has loaded (the controller has a
  /// duration). Before that, [playOnce] can only queue the play —
  /// callers that must not wait (e.g. opening Settings) should open
  /// straight away instead when this is false.
  bool get isLoaded => _controller.duration != null;

  /// Current animation position, 0.0 (first frame) to 1.0 (last
  /// frame). For a toggle morph (search-to-x) 0.0 is the magnifier
  /// and 1.0 is the X. (v1.2.44, for tests.)
  double get progress => _controller.value;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  @override
  void dispose() {
    // Cancel the pending start-delay timer: a still-pending Timer
    // (unlike a completed one) fails the flutter_test invariant
    // "no timers pending after the widget tree is disposed".
    _delayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _start() {
    if (widget.repeat) {
      _controller.repeat();
    } else {
      _controller.forward();
    }
  }

  /// Plays the animation ONCE from the first frame, then returns to
  /// the first frame. Used for press-only icons ([autoStart] false).
  /// Safe to call before the file has loaded — the play is queued
  /// until the composition arrives.
  ///
  /// [onComplete] runs only after the animation has finished and the
  /// icon is back on its first frame. The press play runs at NORMAL
  /// speed (the composition's own duration), not the 0.5x half-speed
  /// of the looping icons. (v1.2.21: the Settings header no longer
  /// waits on [onComplete] — it opens Settings 350 ms after the tap
  /// while the gear is still spinning; [onComplete] is kept for any
  /// future caller that does need the full spin.) A second tap while
  /// a play is already running is ignored — the first play's
  /// [onComplete] still fires.
  void playOnce({VoidCallback? onComplete}) {
    if (_controller.duration == null) {
      _pendingPlayOnce = true;
      _pendingPlayOnceCallback = onComplete;
      return;
    }
    if (_controller.isAnimating) return;
    // Normal speed for the press play (v1.2.19): the controller's
    // duration is twice the composition's for the 0.5x loops.
    if (_compositionDuration != null) {
      _controller.duration = _compositionDuration;
    }
    void onStatus(AnimationStatus status) {
      if (status == AnimationStatus.completed) {
        _controller.removeStatusListener(onStatus);
        if (mounted) {
          _controller.reset();
          onComplete?.call();
        }
      }
    }

    _controller.addStatusListener(onStatus);
    _controller.forward(from: 0);
  }

  /// Plays the animation forward to its LAST frame and STAYS there
  /// (toggle morph, v1.2.44 — the Location page's search-to-x ends on
  /// the X). Safe to call before the file has loaded: the morph is
  /// queued and played once the composition arrives. A call while a
  /// morph is already running turns it around from the current frame
  /// instead of restarting. [onComplete] runs when the animation
  /// reaches the last frame. Runs at NORMAL speed (the composition's
  /// own duration).
  void playForward({VoidCallback? onComplete}) {
    _playMorph(forward: true, onComplete: onComplete);
  }

  /// Plays the animation backward to its FIRST frame and STAYS there
  /// (toggle morph, v1.2.44 — the Location page's search-to-x returns
  /// to the magnifier). Mirrors [playForward] in every other way.
  void playReverse({VoidCallback? onComplete}) {
    _playMorph(forward: false, onComplete: onComplete);
  }

  void _playMorph({required bool forward, VoidCallback? onComplete}) {
    if (_controller.duration == null) {
      // Not loaded yet — remember the latest request for onLoaded.
      _pendingMorph = forward ? 1 : 2;
      return;
    }
    // Already at the target end: nothing to play.
    if (forward && _controller.value >= 1.0) return;
    if (!forward && _controller.value <= 0.0) return;
    // Normal speed for the morph (v1.2.19): the controller's duration
    // is twice the composition's for the 0.5x loops.
    if (_compositionDuration != null) {
      _controller.duration = _compositionDuration;
    }
    // Replace any in-flight morph listener so a mid-flight reversal
    // does not leave a stale onComplete behind.
    if (_morphListener != null) {
      _controller.removeStatusListener(_morphListener!);
    }
    void onStatus(AnimationStatus status) {
      final done = forward
          ? status == AnimationStatus.completed
          : status == AnimationStatus.dismissed;
      if (done) {
        _controller.removeStatusListener(onStatus);
        if (_morphListener == onStatus) _morphListener = null;
        onComplete?.call();
      }
    }

    _morphListener = onStatus;
    _controller.addStatusListener(onStatus);
    if (forward) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Lottie.asset(
      widget.asset,
      width: widget.size,
      height: widget.size,
      fit: BoxFit.contain,
      controller: _controller,
      onLoaded: (composition) {
        // Half speed: run the animation over twice its own duration.
        if (!mounted) return;
        _compositionDuration = composition.duration;
        _controller.duration = composition.duration * 2;
        if (_pendingPlayOnce) {
          _pendingPlayOnce = false;
          final queuedCallback = _pendingPlayOnceCallback;
          _pendingPlayOnceCallback = null;
          playOnce(onComplete: queuedCallback);
          return;
        }
        if (_pendingMorph != 0) {
          final morph = _pendingMorph;
          _pendingMorph = 0;
          if (morph == 1) {
            playForward();
          } else {
            playReverse();
          }
          return;
        }
        if (!widget.autoStart) return;
        if (widget.startDelay > Duration.zero) {
          // A cancellable Timer (not Future.delayed): dispose() cancels
          // it, so no timer is left pending when the tree goes away.
          _delayTimer?.cancel();
          _delayTimer = Timer(widget.startDelay, () {
            if (!mounted) return;
            _start();
          });
        } else {
          _start();
        }
      },
      delegates: LottieDelegates(
        values: [
          // Recolour every stroke ('**' = all layers). Fills are left
          // alone — see the COLOUR note at the top of this file.
          ValueDelegate.strokeColor(const ['**'], value: widget.color),
        ],
      ),
      errorBuilder: (_, _, _) =>
          widget.fallback ??
          Icon(Icons.image_not_supported, size: widget.size, color: widget.color),
    );
  }
}

/// Looping animated weather-condition icon (hero, hourly, daily).
/// Falls back to a Material icon if the Lottie file cannot be loaded.
class AnimatedConditionIcon extends StatelessWidget {
  final String conditionText;
  final String iconUrl;
  final double size;
  final Color color;
  final Widget? fallback;

  const AnimatedConditionIcon({
    super.key,
    required this.conditionText,
    this.iconUrl = '',
    this.size = 28,
    this.color = AuroraColors.cyan,
    this.fallback,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedAppIcon(
      asset: conditionAnimationAsset(
        conditionText,
        isNight: isNightIcon(iconUrl),
      ),
      size: size,
      color: color,
      fallback: fallback,
    );
  }
}

/// Animated clothing icon (v1.2.11) — Life Index "Wear light,
/// breathable clothing". There is NO shirt/clothing/t-shirt icon in the
/// useAnimations catalog (300 icons, checked), so the Material
/// checkroom glyph (a shirt on a hanger — a proper clothes icon) is
/// kept, but it is animated in code: a slow, gentle sway pivoting at
/// the top, like a shirt swinging on its hook. The 2.4 s swing matches
/// the half-speed feel of the 0.5x Lottie animations.
class AnimatedClothingIcon extends StatefulWidget {
  final double size;
  final Color color;

  const AnimatedClothingIcon({
    super.key,
    this.size = 32,
    this.color = AuroraColors.cyan,
  });

  @override
  State<AnimatedClothingIcon> createState() => _AnimatedClothingIconState();
}

class _AnimatedClothingIconState extends State<AnimatedClothingIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _sway;

  @override
  void initState() {
    super.initState();
    // Slow swing: 2.4 s from one side to the other, easing in and out.
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
    _sway = Tween<double>(begin: -0.10, end: 0.10).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _sway,
      builder: (context, child) {
        return Transform.rotate(
          angle: _sway.value,
          // Pivot at the top, like a hanger hook.
          alignment: Alignment.topCenter,
          child: child,
        );
      },
      child: Icon(
        Icons.checkroom,
        size: widget.size,
        color: widget.color,
      ),
    );
  }
}

/// Leaf sway (v1.2.22, made clearly visible in v1.2.23) — the Air
/// Quality card's leaf icon, animated in code like
/// [AnimatedClothingIcon]. v1.2.22's sway (±0.08 rad) was too subtle
/// to notice, so v1.2.23 makes it obvious at a glance: a bigger tilt
/// (±0.18 rad) plus a slight lift (−2.5 px) and a soft grow (×1.08),
/// all on the same 2.4 s ease-in-out cycle, pivoting at the bottom
/// centre, like a leaf on its stem. Still smooth and calm. The leaf
/// glyph itself is unchanged (Icons.eco_outlined, cyan, size 20) —
/// there is no leaf Lottie in the useAnimations catalog, so no
/// Lottie swap.
class AnimatedLeafIcon extends StatefulWidget {
  final double size;
  final Color color;

  const AnimatedLeafIcon({
    super.key,
    this.size = 20,
    this.color = AuroraColors.cyan,
  });

  @override
  State<AnimatedLeafIcon> createState() => _AnimatedLeafIconState();
}

class _AnimatedLeafIconState extends State<AnimatedLeafIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _sway;
  late final Animation<double> _lift;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    // 2.4 s from one side to the other, easing in and out.
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
    final curved = CurvedAnimation(parent: _controller, curve: Curves.easeInOut);
    _sway = Tween<double>(begin: -0.18, end: 0.18).animate(curved);
    // The leaf also rises a little and grows slightly as it sways,
    // so the motion reads clearly instead of a barely-visible tilt.
    _lift = Tween<double>(begin: 0.0, end: -2.5).animate(curved);
    _scale = Tween<double>(begin: 1.0, end: 1.08).animate(curved);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.rotate(
          angle: _sway.value,
          // Pivot at the bottom, like a leaf on its stem.
          alignment: Alignment.bottomCenter,
          child: Transform.translate(
            offset: Offset(0, _lift.value),
            child: Transform.scale(
              scale: _scale.value,
              child: child,
            ),
          ),
        );
      },
      child: Icon(
        Icons.eco_outlined,
        size: widget.size,
        color: widget.color,
      ),
    );
  }
}

/// Umbrella sway (v1.2.23) — the LIFE INDEX card's header icon,
/// animated in code like [AnimatedClothingIcon] / [AnimatedLeafIcon]:
/// a slow, gentle tilt (2.4 s from one side to the other, easing in
/// and out, ±0.10 rad) pivoting at the top centre, like a held
/// umbrella tilting. The umbrella glyph itself is unchanged
/// (Icons.umbrella_outlined, cyan, size 20) — there is no umbrella
/// Lottie in use here; the header icon was a static Material icon.
class AnimatedUmbrellaIcon extends StatefulWidget {
  final double size;
  final Color color;

  const AnimatedUmbrellaIcon({
    super.key,
    this.size = 20,
    this.color = AuroraColors.cyan,
  });

  @override
  State<AnimatedUmbrellaIcon> createState() => _AnimatedUmbrellaIconState();
}

class _AnimatedUmbrellaIconState extends State<AnimatedUmbrellaIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _sway;

  @override
  void initState() {
    super.initState();
    // Slow sway: 2.4 s from one side to the other, easing in and out.
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
    _sway = Tween<double>(begin: -0.10, end: 0.10).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _sway,
      builder: (context, child) {
        return Transform.rotate(
          angle: _sway.value,
          // Pivot at the top, like a held umbrella tilting.
          alignment: Alignment.topCenter,
          child: child,
        );
      },
      child: Icon(
        Icons.umbrella_outlined,
        size: widget.size,
        color: widget.color,
      ),
    );
  }
}


/// Gentle up-and-down bob (v1.2.14) — a small vertical translate of
/// [amplitude] (default ±1.5 px), looping slowly: [period] per full
/// up-and-down cycle (default 1.8 s), easing in and out. The same
/// half-speed feel as the 0.5x Lottie animations. Used for the search
/// icon. (v1.2.44: the search-to-x morph now plays on focus/blur, but
/// it never loops on its own — the bob is the only loop, and it keeps
/// running under the morph.)
///
/// DELAYED START (v1.2.16): [startDelay] holds the child perfectly
/// still (no Transform at all) for that long before the bob starts —
/// the Home header search icon waits 10 s. Guarded by [State.mounted].
class BobbingIcon extends StatefulWidget {
  final Widget child;
  final double amplitude;
  final Duration period;
  final Duration startDelay;

  const BobbingIcon({
    super.key,
    required this.child,
    this.amplitude = 1.5,
    this.period = const Duration(milliseconds: 1800),
    this.startDelay = Duration.zero,
  });

  @override
  State<BobbingIcon> createState() => _BobbingIconState();
}

class _BobbingIconState extends State<BobbingIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _bob;
  bool _started = false;
  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.period);
    _bob = Tween<double>(begin: -widget.amplitude, end: widget.amplitude)
        .animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
    if (widget.startDelay > Duration.zero) {
      // A cancellable Timer (not Future.delayed): dispose() cancels
      // it, so no timer is left pending when the tree goes away.
      _delayTimer = Timer(widget.startDelay, () {
        if (!mounted) return;
        setState(() => _started = true);
        _controller.repeat(reverse: true);
      });
    } else {
      _started = true;
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Before the delay elapses the child is rendered with no Transform
    // at all, so it is perfectly still — not even the tween's start
    // offset shows.
    if (!_started) return widget.child;
    return AnimatedBuilder(
      animation: _bob,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, _bob.value),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}
