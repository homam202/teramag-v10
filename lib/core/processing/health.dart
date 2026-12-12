import 'dart:math' as math;
import 'grid_math.dart';

/// Scan quality report (6 metrics, 0..1 each) with a grade and plain-language diagnostics.
class HealthReport {
  final Map<String, double> metrics; // coverage, saturation, purity, coherence, background, support
  final double score; // 0..1
  final String grade; // E | G | F | P
  final List<String> issues; // dg0..dg6
  final int unscanned, saturated;
  const HealthReport(this.metrics, this.score, this.grade, this.issues, this.unscanned, this.saturated);
}

HealthReport computeHealth({
  required List<List<double>> raw, // NaN = not measured
  required int spacingCm,
  required double thrCounts,
  double satMax = 1023,
}) {
  final rows = raw.length, cols = raw.first.length;
  final total = rows * cols;
  final measured = [for (final r in raw) ...r.where((v) => !v.isNaN)];
  final unscanned = total - measured.length;
  final double coverage = total == 0 ? 0.0 : measured.length / total;
  if (measured.length < 6) {
    return HealthReport(
        {'coverage': coverage, 'saturation': 1, 'purity': 1, 'coherence': 1, 'background': 1, 'support': 1},
        coverage * 0.5, 'P', ['dg1'], unscanned, 0);
  }
  final med0 = median(measured);
  final m = [for (final r in raw) [for (final v in r) v.isNaN ? med0 : v]];

  // saturation only makes sense for 0..1023 counts; nT values (V2) can legitimately be 0 or negative
  final isCounts = measured.every((v) => v >= 0 && v <= satMax);
  final saturated = isCounts ? measured.where((v) => v <= 0 || v >= satMax).length : 0;
  final double satFree = (1 - saturated / measured.length).toDouble();

  final med3 = median3x3(m);
  final res = [for (var r = 0; r < rows; r++) [for (var c = 0; c < cols; c++) m[r][c] - med3[r][c]]];
  final sg = math.max(robustSigma([for (final r in res) ...r]), 1.0);
  final spikes = [for (final r in res) ...r].where((v) => v.abs() > 3.5 * sg).length;
  final spikeFrac = spikes / total;
  final double purity = (1 - math.min(1.0, spikeFrac * 5)).toDouble();

  final tilt = <double>[];
  final flat = removePlane(m, tilt: tilt);
  // Striping = row-to-row jumps. The 2nd difference of the row medians ignores smooth real anomalies.
  final diffs = <double>[];
  for (var r = 0; r < rows; r++) {
    for (var c = 0; c + 1 < cols; c++) {
      diffs.add(m[r][c + 1] - m[r][c]);
    }
  }
  final noise = math.max(robustSigma(diffs) / math.sqrt(2), 1.0); // within-row noise
  final offs = [for (final r in flat) median(r)];
  double coherence = 1.0;
  if (rows >= 5) {
    final d2 = [for (var i = 1; i + 1 < rows; i++) (offs[i + 1] - 2 * offs[i] + offs[i - 1]).abs()];
    final stripeSd = median(d2) * 1.4826 / math.sqrt(6);
    final expected = noise / math.sqrt(cols) * 1.25;
    final ratio = stripeSd / math.max(expected, 0.5);
    coherence = (1 - ((ratio - 1.5) / 4).clamp(0.0, 1.0)).toDouble();
  }

  final drift = math.sqrt(math.pow(tilt[0] * cols, 2) + math.pow(tilt[1] * rows, 2));
  final double background = (1 - (drift / math.max(3 * thrCounts, 1)).clamp(0.0, 1.0)).toDouble();

  final normal = median([for (final r in m) ...r]);
  var anomalous = 0, supported = 0;
  for (var r = 0; r < rows; r++) {
    for (var c = 0; c < cols; c++) {
      final dv = m[r][c] - normal;
      if (dv.abs() <= thrCounts) continue;
      anomalous++;
      var ok = false;
      for (final d in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
        final rr = r + d.$1, cc = c + d.$2;
        if (rr < 0 || rr >= rows || cc < 0 || cc >= cols) continue;
        if ((m[rr][cc] - normal) * dv > 0 && (m[rr][cc] - normal).abs() > thrCounts) ok = true;
      }
      if (ok) supported++;
    }
  }
  final double support = anomalous == 0 ? 1.0 : supported / anomalous;

  final score = (1.5 * coverage + satFree + purity + coherence + background + support) / 6.5;
  final grade = score >= 0.85 ? 'E' : (score >= 0.7 ? 'G' : (score >= 0.5 ? 'F' : 'P'));

  final issues = <String>[];
  if (unscanned > 0) issues.add('dg1');
  if (saturated > 0) issues.add('dg2');
  if (spikeFrac > 0.03) issues.add('dg3');
  if (coherence < 0.7) issues.add('dg4');
  if (background < 0.7) issues.add('dg5');
  if (spacingCm > 40) issues.add('dg6');
  if (issues.isEmpty) issues.add('dg0');

  return HealthReport({
    'coverage': coverage,
    'saturation': satFree,
    'purity': purity,
    'coherence': coherence,
    'background': background,
    'support': support,
  }, score, grade, issues, unscanned, saturated);
}
