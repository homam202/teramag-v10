import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../features/analysis_3d/grid_processor.dart';
import '../features/analysis_3d/palettes.dart';

class HeatBox {
  final Rect rect; // cell units of the drawn matrix
  final String label;
  final Color color;
  const HeatBox(this.rect, this.label, this.color);
}

/// Flat 2-D heat-map with detection boxes and labels.
class HeatmapPainter extends CustomPainter {
  final bool rtl;
  final List<List<double>> m;
  final List<HeatBox> boxes;
  final PaletteId palette;
  final bool reverse;
  final ScanStats? statsOverride; // e.g. symmetric range for difference maps
  HeatmapPainter(this.rtl, this.m, this.boxes,
      {this.palette = PaletteId.magnetic, this.reverse = false, this.statsOverride});

  @override
  void paint(Canvas canvas, Size size) {
    final rows = m.length, cols = m.first.length;
    final flat = m.expand((r) => r).toList();
    final stats = statsOverride ??
        ScanStats(flat.reduce(math.min), flat.reduce((a, b) => a + b) / flat.length, flat.reduce(math.max));
    final scale = ColorScale(palette, reverse, stats);
    final cell = math.min((size.width - 16) / cols, (size.height - 16) / rows);
    final ox = (size.width - cell * cols) / 2, oy = (size.height - cell * rows) / 2;
    final paint = Paint();
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        paint.color = scale.colorOf(m[r][c]);
        canvas.drawRect(Rect.fromLTWH(ox + c * cell, oy + r * cell, cell + 0.6, cell + 0.6), paint);
      }
    }
    for (final b in boxes) {
      final rc = Rect.fromLTRB(ox + b.rect.left * cell, oy + b.rect.top * cell, ox + b.rect.right * cell, oy + b.rect.bottom * cell);
      canvas.drawRect(rc, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = b.color);
      final tp = TextPainter(
        text: TextSpan(text: b.label, style: TextStyle(color: TM.navy, fontSize: 11, fontWeight: FontWeight.bold, backgroundColor: b.color)),
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(rc.left, math.max(0, rc.top - tp.height)));
    }
  }

  @override
  bool shouldRepaint(covariant HeatmapPainter old) => true;
}

/// Cross-section line chart (one row or column) with the normal level and the threshold band.
class ProfilePainter extends CustomPainter {
  final List<double> values;
  final double normal, thr;
  ProfilePainter(this.values, this.normal, this.thr);

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 28.0;
    final w = size.width - pad * 2, h = size.height - pad * 2;
    var lo = values.reduce(math.min), hi = values.reduce(math.max);
    lo = math.min(lo, normal - thr);
    hi = math.max(hi, normal + thr);
    final span = (hi - lo).abs() < 1e-9 ? 1.0 : hi - lo;
    double y(double v) => pad + h - (v - lo) / span * h;
    double x(int i) => pad + (values.length == 1 ? 0 : i / (values.length - 1)) * w;

    canvas.drawRect(Rect.fromLTRB(pad, y(normal + thr), pad + w, y(normal - thr)), Paint()..color = TM.cyan.withOpacity(0.10));
    canvas.drawLine(Offset(pad, y(normal)), Offset(pad + w, y(normal)), Paint()
      ..color = TM.grey
      ..strokeWidth = 1);
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final p = Offset(x(i), y(values[i]));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = TM.cyan);
    for (var i = 0; i < values.length; i++) {
      final out = (values[i] - normal).abs() > thr;
      canvas.drawCircle(Offset(x(i), y(values[i])), out ? 4.5 : 2.5, Paint()..color = out ? TM.gold : TM.cyan);
    }
    void label(String t, Offset o) {
      final tp = TextPainter(text: TextSpan(text: t, style: const TextStyle(color: TM.grey, fontSize: 10)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, o);
    }

    label('${hi.round()}', const Offset(2, pad - 6));
    label('${lo.round()}', Offset(2, pad + h - 6));
    label('normal ${normal.round()}', Offset(pad + 4, y(normal) - 13));
  }

  @override
  bool shouldRepaint(covariant ProfilePainter old) => true;
}
