import 'dart:math' as math;
import '../../core/processing/grid_math.dart';

/// The five filter chips of the 3D/4D screen.
class ScanFilters {
  bool errorCorrection = false; // clip outliers (mean +- 2.5 sigma)
  bool signalCorrection = false; // remove tilt (plane detrend)
  bool interpolation = false; // bicubic x2
  bool subdivision = false; // bilinear x2 (finer cells)
  int rotation = 0; // quarter turns
}

/// Returns (processed matrix, upsampling factor).
(List<List<double>>, int) applyFilters(List<List<double>> input, ScanFilters f) {
  var m = input;
  var factor = 1;
  if (f.errorCorrection) m = _clip(m);
  if (f.signalCorrection) m = removePlane(m);
  if (f.interpolation) {
    m = _upsample(m, 2, true);
    factor = 2;
  } else if (f.subdivision) {
    m = _upsample(m, 2, false);
    factor = 2;
  }
  for (var i = 0; i < f.rotation % 4; i++) {
    m = _rot90(m);
  }
  return (m, factor);
}

List<List<double>> _clip(List<List<double>> m) {
  final flat = m.expand((r) => r).toList();
  final mean = flat.reduce((a, b) => a + b) / flat.length;
  final sd = math.sqrt(flat.map((v) => (v - mean) * (v - mean)).reduce((a, b) => a + b) / flat.length);
  final lo = mean - 2.5 * sd, hi = mean + 2.5 * sd;
  return [for (final r in m) [for (final v in r) v.clamp(lo, hi).toDouble()]];
}

List<List<double>> _upsample(List<List<double>> m, int k, bool cubic) {
  final rows = m.length, cols = m.first.length;
  return List.generate(rows * k, (y) {
    final fy = ((y + 0.5) / k - 0.5).clamp(0.0, rows - 1.0).toDouble();
    return List.generate(cols * k, (x) {
      final fx = ((x + 0.5) / k - 0.5).clamp(0.0, cols - 1.0).toDouble();
      if (cubic) return bicubic(m, fy, fx);
      final iy = fy.floor(), ix = fx.floor();
      final iy1 = math.min(iy + 1, rows - 1), ix1 = math.min(ix + 1, cols - 1);
      final ty = fy - iy, tx = fx - ix;
      return (m[iy][ix] * (1 - tx) + m[iy][ix1] * tx) * (1 - ty) +
          (m[iy1][ix] * (1 - tx) + m[iy1][ix1] * tx) * ty;
    });
  });
}

List<List<double>> _rot90(List<List<double>> m) {
  final rows = m.length, cols = m.first.length;
  return List.generate(cols, (c) => List.generate(rows, (r) => m[rows - 1 - r][c]));
}
