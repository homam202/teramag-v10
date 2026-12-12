import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_compass/flutter_compass.dart';
import '../core/theme/app_theme.dart';

/// Digital compass driven by the phone's magnetometer (works offline).
class CompassWidget extends StatelessWidget {
  final double size;
  const CompassWidget({super.key, this.size = 56});
  @override
  Widget build(BuildContext context) => StreamBuilder<CompassEvent>(
        stream: FlutterCompass.events,
        builder: (_, snap) {
          final h = snap.data?.heading;
          return SizedBox(
            width: size,
            height: size,
            child: CustomPaint(
              painter: _CompassPainter(h),
              child: Center(
                child: Text(h == null ? '--' : '${((h % 360 + 360) % 360).round()}°',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ),
          );
        },
      );
}

class _CompassPainter extends CustomPainter {
  final double? heading;
  _CompassPainter(this.heading);
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2 - 2;
    canvas.drawCircle(c, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = TM.cyan);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-(heading ?? 0) * math.pi / 180);
    final north = Path()
      ..moveTo(0, -r)
      ..lineTo(-5, -r + 10)
      ..lineTo(5, -r + 10)
      ..close();
    canvas.drawPath(north, Paint()..color = TM.hot);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CompassPainter o) => o.heading != heading;
}
