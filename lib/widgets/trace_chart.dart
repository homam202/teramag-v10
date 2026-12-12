import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../services/app_state.dart';

/// Live trace of the latest readings with the baseline and the detection band.
class TraceChart extends StatelessWidget {
  final double height;
  const TraceChart({super.key, this.height = 80});
  @override
  Widget build(BuildContext context) {
    final s = AppState.I;
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: TM.navySurface.withOpacity(0.7),
        borderRadius: BorderRadius.circular(12),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ListenableBuilder(
          listenable: Listenable.merge([s.trace, s.baseline, s.thresholdNt, s.ntPerCount]),
          builder: (_, __) => CustomPaint(
            size: Size.infinite,
            painter: _TracePainter(
              List<double>.from(s.trace.data),
              s.baseline.value,
              s.thresholdNt.value / s.scale,
            ),
          ),
        ),
      ),
    );
  }
}

class _TracePainter extends CustomPainter {
  final List<double> v;
  final double? base;
  final double thr; // counts
  _TracePainter(this.v, this.base, this.thr);

  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2) return;
    var lo = v.reduce(math.min), hi = v.reduce(math.max);
    if (base != null) {
      lo = math.min(lo, base! - thr);
      hi = math.max(hi, base! + thr);
    }
    final span = (hi - lo).abs() < 1e-9 ? 1.0 : hi - lo;
    double y(double val) => size.height - 6 - (val - lo) / span * (size.height - 12);
    double x(int i) => i / (v.length - 1) * size.width;

    if (base != null) {
      canvas.drawRect(Rect.fromLTRB(0, y(base! + thr), size.width, y(base! - thr)), Paint()..color = TM.cyan.withOpacity(0.10));
      canvas.drawLine(Offset(0, y(base!)), Offset(size.width, y(base!)), Paint()
        ..color = TM.grey
        ..strokeWidth = 1);
    }
    final path = Path();
    for (var i = 0; i < v.length; i++) {
      final p = Offset(x(i), y(v[i]));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = TM.cyan);
    canvas.drawCircle(Offset(x(v.length - 1), y(v.last)), 4, Paint()..color = TM.gold);
  }

  @override
  bool shouldRepaint(covariant _TracePainter old) => true;
}
