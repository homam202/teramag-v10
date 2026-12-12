import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../features/analysis_3d/grid_processor.dart';
import '../features/analysis_3d/palettes.dart';

/// Isometric voxel view. Auto-fits the canvas, rotates about the vertical axis,
/// hides layers, and outlines the AI detection in gold.
class IsoGridPainter extends CustomPainter {
  final List<List<double>> m; // already filtered, raw units
  final double depth; // 0.2 .. 2.0
  final bool volumetric;
  final double rotation; // radians
  final double elevation; // camera elevation in radians (~0.61 = isometric, 1.57 = top view)
  final Set<Layer> hidden;
  final Rect? highlight; // in cell units of [m]
  final PaletteId palette;
  final bool reverse;
  final bool wireframe;

  IsoGridPainter(this.m,
      {this.depth = 1,
      this.volumetric = false,
      this.rotation = 0.6,
      this.elevation = 0.61,
      this.hidden = const {},
      this.highlight,
      this.palette = PaletteId.magnetic,
      this.reverse = false,
      this.wireframe = false});

  @override
  void paint(Canvas canvas, Size size) {
    final rows = m.length, cols = m.first.length;
    final flat = m.expand((r) => r).toList();
    final lo = flat.reduce(math.min), hi = flat.reduce(math.max);
    final stats = ScanStats(lo, flat.reduce((a, b) => a + b) / flat.length, hi);
    final span = (hi - lo).abs() < 1e-9 ? 1.0 : hi - lo;
    final colors = ColorScale(palette, reverse, stats);

    final cr = math.cos(rotation), sr = math.sin(rotation);
    final se = math.sin(elevation), ce = math.cos(elevation);
    Offset pu(double x, double y, double z) {
      final rx = x * cr - y * sr, ry = x * sr + y * cr;
      return Offset((rx - ry) * 0.7071, (rx + ry) * 0.7071 * se - z * ce);
    }

    final maxH = 5.0 * depth;
    var minX = 1e9, maxX = -1e9, minY = 1e9, maxY = -1e9;
    for (final x in [-cols / 2, cols / 2]) {
      for (final y in [-rows / 2, rows / 2]) {
        for (final z in [0.0, maxH]) {
          final p = pu(x, y, z);
          minX = math.min(minX, p.dx);
          maxX = math.max(maxX, p.dx);
          minY = math.min(minY, p.dy);
          maxY = math.max(maxY, p.dy);
        }
      }
    }
    final scale = math.min(size.width * 0.94 / (maxX - minX), size.height * 0.92 / (maxY - minY));
    final bc = Offset((minX + maxX) / 2, (minY + maxY) / 2);
    final center = Offset(size.width / 2, size.height / 2);
    Offset P(double x, double y, double z) => center + (pu(x, y, z) - bc) * scale;

    // Floor outline
    final floor = Path()
      ..moveTo(P(-cols / 2, -rows / 2, 0).dx, P(-cols / 2, -rows / 2, 0).dy)
      ..lineTo(P(cols / 2, -rows / 2, 0).dx, P(cols / 2, -rows / 2, 0).dy)
      ..lineTo(P(cols / 2, rows / 2, 0).dx, P(cols / 2, rows / 2, 0).dy)
      ..lineTo(P(-cols / 2, rows / 2, 0).dx, P(-cols / 2, rows / 2, 0).dy)
      ..close();
    canvas.drawPath(floor, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = TM.cyan.withOpacity(0.4));

    // Painter's order: far -> near (larger rx+ry is nearer to the viewer).
    final order = <List<num>>[];
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final x = c - cols / 2 + 0.5, y = r - rows / 2 + 0.5;
        order.add([r, c, (x * cr - y * sr) + (x * sr + y * cr)]);
      }
    }
    order.sort((a, b) => a[2].compareTo(b[2]));

    void quad(List<Offset> pts, Color color, {double stroke = 0, Color? sc}) {
      final path = Path()..addPolygon(pts, true);
      canvas.drawPath(path, Paint()..color = color);
      canvas.drawPath(path, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke == 0 ? (wireframe ? 0.9 : 0.4) : stroke
        ..color = sc ?? (wireframe ? Colors.white54 : Colors.black26));
    }

    for (final o in order) {
      final r = o[0].toInt(), c = o[1].toInt();
      final v = m[r][c];
      final hid = hidden.contains(layerOf(v, stats));
      final n = ((v - lo) / span).clamp(0.0, 1.0);
      final h = hid ? 0.1 : math.max(0.15, n * maxH);
      final base = hid
          ? Colors.blueGrey.withOpacity(0.18)
          : colors.colorOf(v).withOpacity(wireframe ? 0.12 : (volumetric ? 0.4 : 1.0));
      final x = c - cols / 2, y = r - rows / 2;

      // [x1,y1,x2,y2,nx,ny] for the 4 side faces
      final sides = [
        [x, y, x + 1, y, 0.0, -1.0],
        [x + 1, y, x + 1, y + 1, 1.0, 0.0],
        [x + 1, y + 1, x, y + 1, 0.0, 1.0],
        [x, y + 1, x, y, -1.0, 0.0],
      ];
      for (var i = 0; i < 4; i++) {
        final s = sides[i];
        final nx = s[4], ny = s[5];
        final vis = (nx * cr - ny * sr) + (nx * sr + ny * cr) > 0;
        if (!vis) continue;
        quad([P(s[0], s[1], 0), P(s[2], s[3], 0), P(s[2], s[3], h), P(s[0], s[1], h)],
            Color.lerp(base, Colors.black, i.isEven ? 0.4 : 0.25)!);
      }
      final marked = highlight != null && !hid && highlight!.contains(Offset(c + 0.5, r + 0.5));
      quad([P(x, y, h), P(x + 1, y, h), P(x + 1, y + 1, h), P(x, y + 1, h)], base,
          stroke: marked ? 1.8 : 0, sc: marked ? TM.gold : null);
    }
  }

  @override
  bool shouldRepaint(covariant IsoGridPainter old) => true;
}
