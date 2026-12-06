import 'package:flutter/material.dart';

import '../services/weather_background.dart';
import '../theme/app_theme.dart';
import 'ken_burns.dart';

/// The Home background photo, reused on another screen (v1.2.45:
/// Settings). Given the [WeatherBackground] Home computed — the same
/// `backgroundFor` call Home's `_DynamicBackground` makes — it paints
/// the SAME Pexels photo with the SAME Ken Burns zoom and the SAME
/// dark scrim (v1.2.47: rgba(10, 12, 38) 46% / 30% / 52%, no aurora
/// blobs over the photo, like Home) so the glass cards stay readable.
/// No moon overlay and no day/night timer: this is a snapshot of
/// Home's background at the moment the screen opened. When
/// [background] is null (Home had no weather yet) it falls back to
/// the plain Aurora gradient, exactly like Home's null case.
class WeatherBackgroundView extends StatelessWidget {
  final WeatherBackground? background;
  final Widget child;

  const WeatherBackgroundView({
    super.key,
    required this.background,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final bg = background;
    if (bg == null) return AuroraBackground(child: child);
    return Stack(
      children: [
        Positioned.fill(
          child: KenBurns(
            child: Image.network(
              bg.imageUrl,
              width: double.infinity,
              height: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  const AuroraBackground(child: SizedBox.expand()),
            ),
          ),
        ),
        // Dark scrim (v1.2.47): the sidebar's `.bg-scrim` values
        // (same as Home) — rgba(10, 12, 38) 46% / 30% / 52%.
        Positioned.fill(
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.0, 0.38, 1.0],
                colors: [
                  const Color(0xFF0A0C26).withValues(alpha: 0.46),
                  const Color(0xFF0A0C26).withValues(alpha: 0.30),
                  const Color(0xFF0A0C26).withValues(alpha: 0.52),
                ],
              ),
            ),
          ),
        ),
        // v1.2.47: no aurora blobs over the photo (see Home).
        child,
      ],
    );
  }
}
