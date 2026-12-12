import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';

/// Logo: navy tile, cyan isometric grid, two magnetic waves, gold detection cell.
class TerraMagLogo extends StatelessWidget {
  final double size;
  const TerraMagLogo({super.key, this.size = 56});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _LogoPainter());
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size sz) {
    final s = sz.width;
    final tile = RRect.fromRectAndRadius(Offset.zero & sz, Radius.circular(s * 0.22));
    canvas.drawRRect(tile, Paint()..color = TM.navyDeep);
    canvas.drawRRect(tile, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.03
      ..color = TM.cyan.withOpacity(0.6));

    final w = s * 0.30, h = s * 0.15, top = s * 0.46, cx = s / 2;
    Offset pt(double u, double v) => Offset(cx + (u - v) * w, top + (u + v) * h);
    final grid = Paint()
      ..color = TM.cyan.withOpacity(0.55)
      ..strokeWidth = s * 0.018;
    for (var i = 0; i <= 3; i++) {
      final t = i / 3;
      canvas.drawLine(pt(t, 0), pt(t, 1), grid);
      canvas.drawLine(pt(0, t), pt(1, t), grid);
    }
    final cell = Path()
      ..moveTo(pt(1 / 3, 1 / 3).dx, pt(1 / 3, 1 / 3).dy)
      ..lineTo(pt(2 / 3, 1 / 3).dx, pt(2 / 3, 1 / 3).dy)
      ..lineTo(pt(2 / 3, 2 / 3).dx, pt(2 / 3, 2 / 3).dy)
      ..lineTo(pt(1 / 3, 2 / 3).dx, pt(1 / 3, 2 / 3).dy)
      ..close();
    canvas.drawPath(cell, Paint()..color = TM.gold);

    for (var k = 0; k < 2; k++) {
      final path = Path();
      for (var i = 0; i <= 40; i++) {
        final x = s * 0.14 + (s * 0.72) * i / 40;
        final y = s * (0.24 + 0.09 * k) + s * 0.06 * math.sin(i / 40 * 2 * math.pi * 1.5 + k * 1.2);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.035
        ..strokeCap = StrokeCap.round
        ..color = TM.cyan.withOpacity(k == 0 ? 1 : 0.55));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
