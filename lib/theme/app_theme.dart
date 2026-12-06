import 'dart:ui';

import 'package:flutter/material.dart';

/// Aurora Glass visual identity (v1.1.0).
///
/// Replaces the reference slate blue-grey (#8E9EB3) with a deep indigo →
/// violet → teal gradient and soft aurora blobs behind glass cards.
class AuroraColors {
  static const Color indigoTop = Color(0xFF141B4D);
  static const Color violetMid = Color(0xFF5B2A86);
  static const Color tealBottom = Color(0xFF0E7C7B);
  static const Color cyan = Color(0xFF38E1FF);
  static const Color violetBlob = Color(0xFFA78BFA);
  static const Color amber = Color(0xFFFFB020);
  static const Color amberDeep = Color(0xFFFF8A00);

  /// Settings / permission dark surfaces.
  static const Color darkBg = Color(0xFF0F1226);
  static const Color darkCard = Color(0xFF1B1F3A);
  static const Color violetBorder = Color(0xFF5B2A86);
}

/// Aurora blobs only (no gradient) — layered at low opacity over the
/// dynamic background photo on the home screen (v1.2.0).
class AuroraBlobs extends StatelessWidget {
  const AuroraBlobs({super.key});

  Widget _blob({
    required double top,
    required double left,
    required double size,
    required Color color,
  }) {
    return Positioned(
      top: top,
      left: left,
      child: ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: 0.28),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        _blob(
          top: -80,
          left: 220,
          size: 300,
          color: AuroraColors.cyan,
        ),
        _blob(
          top: 320,
          left: -110,
          size: 280,
          color: AuroraColors.violetBlob,
        ),
        _blob(
          top: 680,
          left: 180,
          size: 300,
          color: AuroraColors.tealBottom,
        ),
      ],
    );
  }
}

/// Aurora background: vertical indigo → violet → teal gradient with
/// three large soft blurred blobs (cyan top-right, violet mid-left,
/// teal bottom) behind [child].
class AuroraBackground extends StatelessWidget {
  final Widget child;

  const AuroraBackground({super.key, required this.child});

  Widget _blob({
    required double top,
    required double left,
    required double size,
    required Color color,
  }) {
    return Positioned(
      top: top,
      left: left,
      child: ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: 0.45),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AuroraColors.indigoTop,
            AuroraColors.violetMid,
            AuroraColors.tealBottom,
          ],
        ),
      ),
      child: Stack(
        children: [
          _blob(
            top: -80,
            left: 220,
            size: 300,
            color: AuroraColors.cyan,
          ),
          _blob(
            top: 320,
            left: -110,
            size: 280,
            color: AuroraColors.violetBlob,
          ),
          _blob(
            top: 680,
            left: 180,
            size: 300,
            color: AuroraColors.tealBottom,
          ),
          child,
        ],
      ),
    );
  }
}
