import 'dart:math' as math;

/// Small numeric helpers shared by the filters, the health report and the engine.
double median(List<double> v) {
  if (v.isEmpty) return 0;
  final s = [...v]..sort();
  final n = s.length;
  return n.isOdd ? s[n ~/ 2] : (s[n ~/ 2 - 1] + s[n ~/ 2]) / 2;
}

/// Robust sigma (1.4826 * MAD) of a sample.
double robustSigma(List<double> v) {
  if (v.isEmpty) return 0;
  final m = median(v);
  return 1.4826 * median([for (final x in v) (x - m).abs()]);
}

List<List<double>> copyMatrix(List<List<double>> m) => [for (final r in m) List<double>.from(r)];

/// Median of the 3x3 neighbourhood (edges use the available cells).
List<List<double>> median3x3(List<List<double>> m) {
  final rows = m.length, cols = m.first.length;
  return List.generate(rows, (r) {
    return List.generate(cols, (c) {
      final w = <double>[];
      for (var dr = -1; dr <= 1; dr++) {
        for (var dc = -1; dc <= 1; dc++) {
          final rr = r + dr, cc = c + dc;
          if (rr >= 0 && rr < rows && cc >= 0 && cc < cols) w.add(m[rr][cc]);
        }
      }
      return median(w);
    });
  });
}

/// Robust tilt removal (iterative plane fit that ignores outliers). Keeps the mean level.
/// Returns the corrected matrix; [tilt] (if given) receives a, b in counts per cell.
List<List<double>> removePlane(List<List<double>> m, {List<double>? tilt}) {
  final rows = m.length, cols = m.first.length;
  final xm = (cols - 1) / 2, ym = (rows - 1) / 2;
  var mask = List.generate(rows, (_) => List.filled(cols, true));
  double a = 0, b = 0;

  for (var iter = 0; iter < 4; iter++) {
    double sx = 0, sy = 0, sz = 0, sxx = 0, syy = 0, sxy = 0, sxz = 0, syz = 0, n = 0;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        if (!mask[r][c]) continue;
        final x = c - xm, y = r - ym, z = m[r][c];
        n++;
        sx += x;
        sy += y;
        sz += z;
        sxx += x * x;
        syy += y * y;
        sxy += x * y;
        sxz += x * z;
        syz += y * z;
      }
    }
    if (n < 6) break;
    final det = sxx * (syy * n - sy * sy) - sxy * (sxy * n - sy * sx) + sx * (sxy * sy - syy * sx);
    if (det.abs() < 1e-9) break;
    a = (sxz * (syy * n - sy * sy) - sxy * (syz * n - sy * sz) + sx * (syz * sy - syy * sz)) / det;
    b = (sxx * (syz * n - sz * sy) - sxz * (sxy * n - sy * sx) + sx * (sxy * sz - syz * sx)) / det;
    final c0 = (sxx * (syy * sz - sy * syz) - sxy * (sxy * sz - syz * sx) + sxz * (sxy * sy - syy * sx)) / det;

    final res = [
      for (var r = 0; r < rows; r++)
        for (var c = 0; c < cols; c++) m[r][c] - (a * (c - xm) + b * (r - ym) + c0)
    ];
    final med = median(res);
    final sigma = math.max(1.4826 * median([for (final v in res) (v - med).abs()]), 1.0);
    final next = [
      for (var r = 0; r < rows; r++)
        [for (var c = 0; c < cols; c++) (res[r * cols + c] - med).abs() < 2.5 * sigma]
    ];
    if (next.expand((r) => r).where((v) => v).length < 6) break;
    mask = next;
  }
  if (tilt != null) {
    tilt
      ..clear()
      ..addAll([a, b]);
  }
  return [
    for (var r = 0; r < rows; r++) [for (var c = 0; c < cols; c++) m[r][c] - a * (c - xm) - b * (r - ym)]
  ];
}

// Catmull-Rom cubic interpolation on a 4x4 neighbourhood.
double _cr(double t, double p0, double p1, double p2, double p3) =>
    0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t +
        (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t);

double bicubic(List<List<double>> m, double fy, double fx) {
  final rows = m.length, cols = m.first.length;
  final iy = fy.floor(), ix = fx.floor();
  final ty = fy - iy, tx = fx - ix;
  final col = List<double>.filled(4, 0);
  for (var j = -1; j <= 2; j++) {
    final r = (iy + j).clamp(0, rows - 1);
    double g(int dx) => m[r][(ix + dx).clamp(0, cols - 1)];
    col[j + 1] = _cr(tx, g(-1), g(0), g(1), g(2));
  }
  return _cr(ty, col[0], col[1], col[2], col[3]);
}

/// Bilinear resampling to [rows] x [cols] (used to align a reference scan with the current grid).
List<List<double>> resample(List<List<double>> m, int rows, int cols) {
  final r0 = m.length, c0 = m.first.length;
  if (r0 == rows && c0 == cols) return copyMatrix(m);
  return List.generate(rows, (r) {
    final fy = rows == 1 ? 0.0 : r * (r0 - 1) / (rows - 1);
    return List.generate(cols, (c) {
      final fx = cols == 1 ? 0.0 : c * (c0 - 1) / (cols - 1);
      final iy = fy.floor(), ix = fx.floor();
      final iy1 = math.min(iy + 1, r0 - 1), ix1 = math.min(ix + 1, c0 - 1);
      final ty = fy - iy, tx = fx - ix;
      return (m[iy][ix] * (1 - tx) + m[iy][ix1] * tx) * (1 - ty) + (m[iy1][ix] * (1 - tx) + m[iy1][ix1] * tx) * ty;
    });
  });
}

/// Pearson correlation of two equally sized matrices.
double correlation(List<List<double>> a, List<List<double>> b) {
  final x = [for (final r in a) ...r], y = [for (final r in b) ...r];
  final n = x.length;
  final mx = x.reduce((p, q) => p + q) / n, my = y.reduce((p, q) => p + q) / n;
  var sxy = 0.0, sxx = 0.0, syy = 0.0;
  for (var i = 0; i < n; i++) {
    sxy += (x[i] - mx) * (y[i] - my);
    sxx += (x[i] - mx) * (x[i] - mx);
    syy += (y[i] - my) * (y[i] - my);
  }
  final d = math.sqrt(sxx * syy);
  return d < 1e-9 ? 0 : sxy / d;
}
