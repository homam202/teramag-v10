import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';

/// Subtle technical pattern: blueprint grid + radar arcs + survey dots.
class TechBackground extends StatelessWidget {
  final Widget child;
  const TechBackground({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        const CustomPaint(painter: _TechPainter()),
        child,
      ]);
}

class _TechPainter extends CustomPainter {
  const _TechPainter();
  @override
  void paint(Canvas canvas, Size s) {
    final line = Paint()
      ..color = TM.cyan.withOpacity(0.05)
      ..strokeWidth = 1;
    for (double x = 0; x < s.width; x += 36) {
      canvas.drawLine(Offset(x, 0), Offset(x, s.height), line);
    }
    for (double y = 0; y < s.height; y += 36) {
      canvas.drawLine(Offset(0, y), Offset(s.width, y), line);
    }
    final arc = Paint()
      ..color = TM.cyan.withOpacity(0.07)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final c = Offset(s.width * 0.9, s.height * 0.85);
    for (var r = 60.0; r < s.width * 1.3; r += 60) {
      canvas.drawCircle(c, r, arc);
    }
    final dot = Paint()..color = TM.gold.withOpacity(0.18);
    final rnd = math.Random(3);
    for (var i = 0; i < 24; i++) {
      canvas.drawCircle(Offset(rnd.nextDouble() * s.width, rnd.nextDouble() * s.height), 2, dot);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
