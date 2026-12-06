import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// First-launch location permission screen, modelled on reference
/// screenshot 1. Precise / Approximate is a display-only choice (the
/// system dialog decides the real accuracy); the three buttons decide
/// what the app does next.
class PermissionScreen extends StatefulWidget {
  final VoidCallback onWhileUsing;
  final VoidCallback onOnlyThisTime;
  final VoidCallback onDontAllow;

  const PermissionScreen({
    super.key,
    required this.onWhileUsing,
    required this.onOnlyThisTime,
    required this.onDontAllow,
  });

  @override
  State<PermissionScreen> createState() => _PermissionScreenState();
}

class _PermissionScreenState extends State<PermissionScreen> {
  bool _precise = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuroraColors.darkBg,
      body: AuroraBackground(
        child: SafeArea(
          child: Center(
          child: SingleChildScrollView(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
              decoration: BoxDecoration(
                color: AuroraColors.darkCard,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: AuroraColors.violetBorder.withValues(alpha: 0.6),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    color: Colors.white70,
                    size: 32,
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Allow Weather to access this device\'s location?',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _MapOption(
                        label: 'Precise',
                        selected: _precise,
                        showPin: true,
                        onTap: () => setState(() => _precise = true),
                      ),
                      _MapOption(
                        label: 'Approximate',
                        selected: !_precise,
                        showPin: false,
                        onTap: () => setState(() => _precise = false),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),
                  _PermissionButton(
                    label: 'While using the app',
                    onTap: widget.onWhileUsing,
                  ),
                  const SizedBox(height: 12),
                  _PermissionButton(
                    label: 'Only this time',
                    onTap: widget.onOnlyThisTime,
                  ),
                  const SizedBox(height: 12),
                  _PermissionButton(
                    label: "Don't allow",
                    onTap: widget.onDontAllow,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class _PermissionButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _PermissionButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      child: Text(
        label,
        style: const TextStyle(
          color: AuroraColors.cyan,
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _MapOption extends StatelessWidget {
  final String label;
  final bool selected;
  final bool showPin;
  final VoidCallback onTap;

  const _MapOption({
    required this.label,
    required this.selected,
    required this.showPin,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AuroraColors.darkBg,
              border: Border.all(
                color: selected ? AuroraColors.cyan : Colors.transparent,
                width: 3,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: const Size(112, 112),
                  painter: _MapGridPainter(),
                ),
                if (showPin)
                  const Icon(
                    Icons.location_on,
                    color: AuroraColors.cyan,
                    size: 44,
                  )
                else
                  const Icon(
                    Icons.location_on,
                    color: Colors.transparent,
                    size: 44,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : Colors.white54,
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _MapGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    for (var i = 1; i < 5; i++) {
      final x = size.width * i / 5;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      final y = size.height * i / 5;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    final road = Paint()
      ..color = AuroraColors.cyan
      ..strokeWidth = 2;
    canvas.drawLine(
      Offset(size.width * 0.1, size.height * 0.7),
      Offset(size.width * 0.9, size.height * 0.3),
      road,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
