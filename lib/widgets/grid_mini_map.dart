import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../features/analysis_3d/grid_processor.dart';
import '../features/analysis_3d/palettes.dart';

/// Live map of the scan grid: measured cells are coloured, the next cell is outlined in gold.
class GridMiniMap extends StatelessWidget {
  final GridProcessor grid;
  final double height;
  const GridMiniMap({super.key, required this.grid, this.height = 220});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: grid,
        builder: (_, __) => SizedBox(
          height: height,
          child: CustomPaint(size: Size.infinite, painter: _MapPainter(grid)),
        ),
      );
}

class _MapPainter extends CustomPainter {
  final GridProcessor g;
  _MapPainter(this.g);
  @override
  void paint(Canvas canvas, Size size) {
    final rows = g.rows, cols = g.cols;
    final cell = math.min(size.width / cols, size.height / rows);
    final ox = (size.width - cell * cols) / 2, oy = (size.height - cell * rows) / 2;
    final scale = ColorScale(PaletteId.magnetic, false, g.stats);
    final fill = Paint(), line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..color = Colors.white24;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final rect = Rect.fromLTWH(ox + c * cell, oy + r * cell, cell, cell);
        final v = g.matrix[r][c];
        if (!v.isNaN) {
          fill.color = scale.colorOf(v);
          canvas.drawRect(rect, fill);
        }
        canvas.drawRect(rect, line);
      }
    }
    if (!g.isComplete) {
      final (r, c) = g.nextCell;
      canvas.drawRect(Rect.fromLTWH(ox + c * cell, oy + r * cell, cell, cell), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = TM.gold);
    }
  }

  @override
  bool shouldRepaint(covariant _MapPainter old) => true;
}
