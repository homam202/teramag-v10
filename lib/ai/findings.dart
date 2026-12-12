import 'dart:math' as math;
import '../core/processing/grid_math.dart';

enum Verdict { realMetal, possibleMetal, realVoid, possibleVoid, looseSoil, reliable, possible, uncertain }

/// One detected target.
class Finding {
  final String kind; // soil | void | moisture | organic | rock | metal
  final double confidence; // 0..1 (an estimate, not a calibrated probability)
  final double r0, c0, r1, c1; // cell bounds in ORIGINAL grid units (r1/c1 exclusive)
  final double peakDelta; // signed extreme deviation from the normal level (counts)
  final double widthCm, lengthCm, depthM;
  final Verdict verdict;
  final Map<String, double> probs; // class distribution for this target
  final String shape; // compact | linear | planar
  final bool edgeCut; // touches the scan border: probably continues outside
  final bool lowRes; // smaller than the scan resolution can describe
  const Finding(this.kind, this.confidence, this.r0, this.c0, this.r1, this.c1, this.peakDelta,
      this.widthCm, this.lengthCm, this.depthM, this.verdict,
      {this.probs = const {}, this.shape = 'compact', this.edgeCut = false, this.lowRes = false});
}

/// Knowledge-based classifier. Typical magnetic signatures:
///  - ferrous metal: strong, compact positive peak, usually with a weak negative side lobe (dipole)
///  - void / cavity: negative anomaly (less magnetic material than the surroundings)
///  - rock: broad, moderate positive anomaly
///  - moisture: broad, weak negative anomaly
/// The weights are hand-set heuristics (not trained on field data); treat results as guidance.
Map<String, double> classifyTarget({
  required double sign,
  required double ratio, // |peak| / threshold
  required int area, // cells
  required double compactness, // area / bounding-box area
  required double oppRatio, // opposite-polarity lobe / peak
}) {
  double sat(double x) => x < 1 ? x : 1;
  final pos = sign > 0;
  final s = <String, double>{
    'metal': pos
        ? 1.2 * sat(ratio / 4) + 0.8 * (area <= 9 ? 1 : (area <= 16 ? 0.5 : 0)) +
            0.6 * sat(oppRatio / 0.3) + 0.4 * (compactness > 0.6 ? 1 : 0)
        : 0.15,
    'rock': pos ? 0.8 * (area > 9 ? 1 : 0.3) + 0.5 * (ratio < 3 ? 1 : 0.3) + 0.4 * (oppRatio < 0.2 ? 1 : 0) : 0.1,
    'void': !pos ? 1.2 * sat(ratio / 3) + 0.6 * (area >= 2 ? 1 : 0.3) + 0.4 * (oppRatio < 0.15 ? 1 : 0) : 0.1,
    'moisture': !pos ? 0.8 * (area > 9 ? 1 : 0.2) + 0.5 * (ratio < 2.5 ? 1 : 0.2) : 0.1,
    'organic': 0.5 * (ratio < 1.8 ? 1 : 0) + 0.4 * (compactness < 0.5 ? 1 : 0) + 0.1,
    'soil': 0.3,
  };
  final e = s.map((k, v) => MapEntry(k, math.exp(2.0 * v)));
  final sum = e.values.reduce((a, b) => a + b);
  return e.map((k, v) => MapEntry(k, v / sum));
}

/// Smart engine: always works, never needs a model.
List<Finding> buildFindings({
  required List<List<double>> m, // values to analyse, no NaN
  required int spacingCm,
  required double thrCounts, // user threshold converted to sensor counts
  required double soilFactor,
  double ntPerCount = 1.0,
  double refDepthCm = 0, // optional depth calibration: known depth ...
  double refAmpNt = 0, // ... at a known amplitude
}) {
  final rows = m.length, cols = m.first.length;
  final flat = [for (final r in m) ...r];
  final normal = median(flat); // "normal soil value"
  final sigma = robustSigma(flat);
  final thr = math.max(thrCounts, 3 * sigma).clamp(1.0, 1e9).toDouble();
  final calibrated = refDepthCm > 0 && refAmpNt > 0;

  double depthAt(int pr, int pc) {
    final peak = m[pr][pc] - normal;
    final sign = peak >= 0 ? 1.0 : -1.0;
    final half = peak.abs() / 2;
    int run(int dr, int dc) {
      var n = 0, r = pr + dr, c = pc + dc;
      while (r >= 0 && r < rows && c >= 0 && c < cols && sign * (m[r][c] - normal) >= half) {
        n++;
        r += dr;
        c += dc;
      }
      return n;
    }

    final w = ((run(0, -1) + run(0, 1) + 1) + (run(-1, 0) + run(1, 0) + 1)) / 2;
    final fwhm = w * spacingCm / 100; // metres
    final byWidth = fwhm / 1.5 * soilFactor; // rough rule of thumb
    if (!calibrated) return byWidth.clamp(0.1, 5.0).toDouble();
    // point-source amplitude falls roughly with 1/z^3
    final ampNt = math.max(peak.abs() * ntPerCount, 1e-6);
    final byAmp = refDepthCm / 100 * math.pow(refAmpNt / ampNt, 1 / 3);
    return (0.5 * byWidth + 0.5 * byAmp).clamp(0.1, 5.0).toDouble();
  }

  Verdict verdictFor(String kind, double conf, double peak) {
    final okMetal = peak > 0.8 * thr, okVoid = peak < -0.8 * thr;
    if (kind == 'metal') {
      if (okMetal) return conf >= 0.6 ? Verdict.realMetal : Verdict.possibleMetal;
      return conf >= 0.35 ? Verdict.looseSoil : Verdict.uncertain;
    }
    if (kind == 'void') {
      if (okVoid) return conf >= 0.6 ? Verdict.realVoid : Verdict.possibleVoid;
      return conf >= 0.35 ? Verdict.looseSoil : Verdict.uncertain;
    }
    return conf >= 0.6 ? Verdict.reliable : (conf >= 0.4 ? Verdict.possible : Verdict.uncertain);
  }

  final out = <Finding>[];
  final seen = List.generate(rows, (_) => List.filled(cols, false));
  for (var r = 0; r < rows; r++) {
    for (var c = 0; c < cols; c++) {
      final dv = m[r][c] - normal;
      if (seen[r][c] || dv.abs() <= thr) continue;
      final sign = dv > 0 ? 1.0 : -1.0;
      final stack = [(r, c)];
      seen[r][c] = true;
      var rMin = r, rMax = r, cMin = c, cMax = c, area = 0, pr = r, pc = c;
      var peak = dv;
      while (stack.isNotEmpty) {
        final (cr, cc) = stack.removeLast();
        area++;
        rMin = math.min(rMin, cr);
        rMax = math.max(rMax, cr);
        cMin = math.min(cMin, cc);
        cMax = math.max(cMax, cc);
        final v = m[cr][cc] - normal;
        if (v.abs() > peak.abs()) {
          peak = v;
          pr = cr;
          pc = cc;
        }
        for (final (dr, dc) in [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
          final nr = cr + dr, nc = cc + dc;
          if (nr < 0 || nr >= rows || nc < 0 || nc >= cols || seen[nr][nc]) continue;
          if ((m[nr][nc] - normal) * sign > thr) {
            seen[nr][nc] = true;
            stack.add((nr, nc));
          }
        }
      }
      final ratio = peak.abs() / thr;
      if (area == 1 && ratio < 2) continue; // lone weak cell = noise

      // opposite-polarity side lobe near the target (dipole signature)
      var opp = 0.0;
      for (var rr = math.max(0, rMin - 2); rr <= math.min(rows - 1, rMax + 2); rr++) {
        for (var cc = math.max(0, cMin - 2); cc <= math.min(cols - 1, cMax + 2); cc++) {
          final o = -(m[rr][cc] - normal) * sign;
          if (o > opp) opp = o;
        }
      }
      final bw = cMax - cMin + 1, bh = rMax - rMin + 1;
      final compactness = area / (bw * bh);
      final probs = classifyTarget(
        sign: sign,
        ratio: ratio,
        area: area,
        compactness: compactness,
        oppRatio: opp / peak.abs(),
      );
      final best = probs.entries.reduce((a, b) => a.value >= b.value ? a : b);
      if (best.key == 'soil') continue; // ambiguous -> treat as background

      final aspect = math.max(bw, bh) / math.min(bw, bh);
      final shape = (aspect >= 3 && math.min(bw, bh) <= 2)
          ? 'linear'
          : ((area >= 16 && compactness > 0.5 && math.min(bw, bh) >= 4) ? 'planar' : 'compact');
      out.add(Finding(best.key, best.value, rMin.toDouble(), cMin.toDouble(), rMax + 1.0, cMax + 1.0, peak,
          bw * spacingCm.toDouble(), bh * spacingCm.toDouble(), depthAt(pr, pc),
          verdictFor(best.key, best.value, peak),
          probs: probs,
          shape: shape,
          edgeCut: rMin == 0 || cMin == 0 || rMax == rows - 1 || cMax == cols - 1,
          lowRes: area <= 1));
    }
  }

  out.sort((a, b) => b.confidence.compareTo(a.confidence));
  return out;
}
