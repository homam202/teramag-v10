import 'dart:math' as math;
import '../../ai/findings.dart';
import '../../core/processing/grid_math.dart';
import '../../core/processing/health.dart';

String aiSystemPrompt(String language) =>
    'You are a careful geophysics assistant for near-surface magnetic gradiometer surveys '
    '(ground search for buried metal, voids, rocks and moisture). You receive a summary of ONE grid scan and the '
    'targets found by the app\'s built-in detector. Interpret the scan, say which targets deserve a field check '
    'first and why, mention what could mislead the result (sensor tilt, noise, striping, soil type, nearby metal, '
    'targets cut by the scan edge) and suggest practical next steps (denser grid, repeat a line, other orientation). '
    'Be honest about uncertainty and never state that something is definitely buried. '
    'Use short bullet points, at most 250 words. Answer in $language.';

String aiUserPrompt({
  required int rows,
  required int cols,
  required int spacingCm,
  required String soil,
  required double thresholdNt,
  required bool isNt,
  required List<List<double>> matrix,
  required HealthReport health,
  required List<Finding> findings,
  required List<String> filters,
}) {
  final flat = [for (final r in matrix) ...r];
  final unit = isNt ? 'nT' : 'sensor units';
  final b = StringBuffer()
    ..writeln('Grid: $rows rows x $cols columns, point spacing $spacingCm cm '
        '(field ${(cols * spacingCm / 100).toStringAsFixed(1)} m x ${(rows * spacingCm / 100).toStringAsFixed(1)} m).')
    ..writeln('Soil preset: $soil. Detection threshold: ${thresholdNt.round()} nT. Values in $unit.')
    ..writeln('Filters applied: ${filters.isEmpty ? 'none' : filters.join(', ')}.')
    ..writeln('Statistics: min ${flat.reduce(math.min).round()}, max ${flat.reduce(math.max).round()}, '
        'median ${median(flat).round()}, noise sigma ${robustSigma(flat).round()}.')
    ..writeln('Scan health: ${health.grade} (${(health.score * 100).round()}%), '
        'unscanned cells ${health.unscanned}, issues: ${health.issues.join(', ')}.')
    ..writeln()
    ..writeln('Targets found by the detector (kind, confidence, size, depth estimate, peak, shape):');
  if (findings.isEmpty) {
    b.writeln('- none above the threshold');
  }
  for (final f in findings.take(12)) {
    b.writeln('- ${f.kind} ${(f.confidence * 100).round()}% | ${f.widthCm.round()}x${f.lengthCm.round()} cm | '
        '~${f.depthM.toStringAsFixed(2)} m | peak ${f.peakDelta.round()} | ${f.shape}'
        '${f.edgeCut ? ' | cut by the scan edge' : ''}${f.lowRes ? ' | below scan resolution' : ''}'
        ' | rows ${f.r0.round() + 1}-${f.r1.round()}, columns ${f.c0.round() + 1}-${f.c1.round()}');
  }
  // compact matrix (at most about 24 x 24 numbers)
  final step = math.max(1, (math.max(rows, cols) / 24).ceil());
  b
    ..writeln()
    ..writeln('Values (rows top to bottom, every ${step == 1 ? '' : '$step-th '}cell, rounded):');
  for (var r = 0; r < rows; r += step) {
    final line = <String>[];
    for (var c = 0; c < cols; c += step) {
      line.add(matrix[r][c].round().toString());
    }
    b.writeln(line.join(' '));
  }
  return b.toString();
}
