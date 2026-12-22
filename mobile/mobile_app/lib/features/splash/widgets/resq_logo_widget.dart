import 'package:flutter/material.dart';

/// A custom-drawn, ultra-crisp ResQ AI insignia.
/// Renders an authoritative emergency shield with an AI neural pulse beacon
/// in refined deep navy (#0B192C), porcelain (#FFFCF4), and restrained emergency crimson (#DC2626).
class ResqLogoWidget extends StatelessWidget {
  final double size;
  final bool animateGlow;

  const ResqLogoWidget({
    super.key,
    this.size = 96.0,
    this.animateGlow = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ResqLogoPainter(),
      ),
    );
  }
}

class _ResqLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w / 2, h / 2);

    // 1. Subtle Outer Ambient Halo
    final haloPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF0B192C).withValues(alpha: 0.08),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: w * 0.5));
    canvas.drawCircle(center, w * 0.48, haloPaint);

    // 2. Shield Container Path
    final shieldPath = Path();
    final topY = h * 0.12;
    final bottomY = h * 0.88;
    final leftX = w * 0.16;
    final rightX = w * 0.84;
    final midX = w * 0.5;

    shieldPath.moveTo(midX, topY);
    shieldPath.quadraticBezierTo(rightX, topY, rightX, h * 0.44);
    shieldPath.cubicTo(rightX, h * 0.68, midX, bottomY * 0.95, midX, bottomY);
    shieldPath.cubicTo(midX, bottomY * 0.95, leftX, h * 0.68, leftX, h * 0.44);
    shieldPath.quadraticBezierTo(leftX, topY, midX, topY);
    shieldPath.close();

    // Fill Shield with Authoritative Deep Navy & subtle gradient
    final shieldFill = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF1E293B), // Slate 800
          Color(0xFF0B192C), // Deep Navy
        ],
      ).createShader(Rect.fromLTWH(leftX, topY, rightX - leftX, bottomY - topY));
    canvas.drawPath(shieldPath, shieldFill);

    // Delicate Outer Porcelain Rim
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.025
      ..color = const Color(0xFFFFFCF4).withValues(alpha: 0.35);
    canvas.drawPath(shieldPath, rimPaint);

    // 3. AI Predictive Emergency Pulse (Cross + Neural Chevron)
    final pulsePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = w * 0.05
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFFF8FAFC), // Pure Off-White
          Color(0xFFE2E8F0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h));

    // Horizontal Pulse Line with ECG Peak
    final pulsePath = Path();
    pulsePath.moveTo(w * 0.28, h * 0.46);
    pulsePath.lineTo(w * 0.42, h * 0.46);
    pulsePath.lineTo(w * 0.50, h * 0.32); // Pulse Peak
    pulsePath.lineTo(w * 0.58, h * 0.58); // Pulse Valley
    pulsePath.lineTo(w * 0.64, h * 0.46);
    pulsePath.lineTo(w * 0.72, h * 0.46);
    canvas.drawPath(pulsePath, pulsePaint);

    // 4. Central Emergency Core Beacon (Crimson Accent)
    final beaconPaint = Paint()
      ..color = const Color(0xFFDC2626) // Restrained Crimson
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(midX, h * 0.46), w * 0.05, beaconPaint);

    final innerCorePaint = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(midX, h * 0.46), w * 0.02, innerCorePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
