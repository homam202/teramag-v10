import 'dart:math' as math;
import 'grid_math.dart';

/// Processing steps (non-destructive stack, like a filter history).
enum ProcStep { despike, destripe, background, smooth }

List<List<double>> applySteps(List<List<double>> m, List<ProcStep> steps) {
  var cur = m;
  for (final s in steps) {
    cur = applyStep(cur, s);
  }
  return cur;
}

List<List<double>> applyStep(List<List<double>> m, ProcStep s) {
  switch (s) {
    case ProcStep.despike:
      return _despike(m);
    case ProcStep.destripe:
      return _destripe(m);
    case ProcStep.background:
      return _background(m);
    case ProcStep.smooth:
      return gaussianBlur(m, 1.0);
  }
}

List<double> _flat(List<List<double>> m) => [for (final r in m) ...r];

List<List<double>> gaussianBlur(List<List<double>> m, double sigma) {
  final rows = m.length, cols = m.first.length;
  final rad = math.max(1, (3 * sigma).ceil());
  final k = [for (var i = -rad; i <= rad; i++) math.exp(-(i * i) / (2 * sigma * sigma))];
  final sum = k.reduce((a, b) => a + b);
  for (var i = 0; i < k.length; i++) {
    k[i] /= sum;
  }
  final tmp = List.generate(rows, (r) => List.generate(cols, (c) {
        var acc = 0.0;
        for (var i = -rad; i <= rad; i++) {
          acc += m[r][(c + i).clamp(0, cols - 1)] * k[i + rad];
        }
        return acc;
      }));
  return List.generate(rows, (r) => List.generate(cols, (c) {
        var acc = 0.0;
        for (var i = -rad; i <= rad; i++) {
          acc += tmp[(r + i).clamp(0, rows - 1)][c] * k[i + rad];
        }
        return acc;
      }));
}

/// Replaces isolated spikes by the local median.
List<List<double>> _despike(List<List<double>> m) {
  final med = median3x3(m);
  final rows = m.length, cols = m.first.length;
  final res = [for (var r = 0; r < rows; r++) [for (var c = 0; c < cols; c++) m[r][c] - med[r][c]]];
  final sg = math.max(robustSigma(_flat(res)), 1.0);
  return [
    for (var r = 0; r < rows; r++)
      [for (var c = 0; c < cols; c++) res[r][c].abs() > 3.5 * sg ? med[r][c] : m[r][c]]
  ];
}

/// Levels each line (row) to the common median, ignoring the overall tilt.
List<List<double>> _destripe(List<List<double>> m) {
  final flat = removePlane(m);
  final gm = median(_flat(flat));
  return [
    for (var r = 0; r < m.length; r++)
      () {
        final off = median(flat[r]) - gm;
        return [for (final v in m[r]) v - off];
      }()
  ];
}

/// Subtracts a smooth regional field (heavy blur of the outlier-clipped data).
List<List<double>> _background(List<List<double>> m) {
  final all = _flat(m);
  final med = median(all);
  final sg = math.max(robustSigma(all), 1.0);
  final clip = [for (final r in m) [for (final v in r) v.clamp(med - 2 * sg, med + 2 * sg).toDouble()]];
  final sigma = math.max(2.0, math.min(m.length, m.first.length) / 4);
  final low = gaussianBlur(clip, sigma);
  return [
    for (var r = 0; r < m.length; r++) [for (var c = 0; c < m.first.length; c++) m[r][c] - low[r][c] + med]
  ];
}
