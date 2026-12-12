import 'dart:math' as math;
import 'package:flutter/material.dart';

enum Layer { soil, minerals, moisture, voids, metals }

class ScanStats {
  final double min, avg, max;
  const ScanStats(this.min, this.avg, this.max);
}

/// Converts the 1-D stream of readings into a 2-D matrix (NaN = not yet measured).
/// [snake]=true -> Zigzag walking; false -> Parallel (every row same direction).
/// [startRight]=true -> first row starts at the right edge.
class GridProcessor extends ChangeNotifier {
  int rows, cols, spacingCm;
  bool snake, startRight;
  late List<List<double>> matrix;
  int _cursor = 0;
  int version = 0; // bumped on every change (cache key for the analysis)
  final List<(int, int)> _hist = []; // recorded cells, for undo

  GridProcessor({
    required this.rows,
    required this.cols,
    this.spacingCm = 30,
    this.snake = true,
    this.startRight = false,
  }) {
    _alloc();
  }

  @override
  void notifyListeners() {
    version++;
    super.notifyListeners();
  }

  void _alloc() {
    matrix = List.generate(rows, (_) => List.filled(cols, double.nan));
    _cursor = 0;
    _hist.clear();
  }

  void reset() {
    _alloc();
    notifyListeners();
  }

  void configure({int? rows, int? cols, int? spacingCm, bool? snake, bool? startRight}) {
    this.rows = rows ?? this.rows;
    this.cols = cols ?? this.cols;
    this.spacingCm = spacingCm ?? this.spacingCm;
    this.snake = snake ?? this.snake;
    this.startRight = startRight ?? this.startRight;
    _alloc();
    notifyListeners();
  }

  int get captured => _cursor;
  int get total => rows * cols;
  bool get isComplete => _cursor >= total;
  bool get hasData => matrix.any((r) => r.any((v) => !v.isNaN));
  double get fieldWidthM => cols * spacingCm / 100;
  double get fieldHeightM => rows * spacingCm / 100;

  int get cursor => _cursor;
  int get currentLine => math.min(_cursor ~/ cols + 1, rows);

  /// Cell (row, col) that the next reading will fill.
  (int, int) get nextCell {
    final i = math.min(_cursor, total - 1);
    final r = i ~/ cols;
    var c = i % cols;
    final reverse = snake ? (r.isOdd != startRight) : startRight;
    if (reverse) c = cols - 1 - c;
    return (r, c);
  }

  void addReading(double value) {
    if (isComplete) return;
    final (r, c) = nextCell;
    matrix[r][c] = value;
    _hist.add((r, c));
    _cursor++;
    notifyListeners();
  }

  void undoLast() {
    if (_hist.isEmpty) return;
    final (r, c) = _hist.removeLast();
    matrix[r][c] = double.nan;
    _cursor = math.max(0, _cursor - 1);
    notifyListeners();
  }

  void loadMatrix(List<List<double>> m, {int? spacing, int? cursor}) {
    rows = m.length;
    cols = m.first.length;
    matrix = [for (final r in m) List<double>.from(r)];
    if (spacing != null) spacingCm = spacing;
    _cursor = cursor ?? rows * cols;
    _hist.clear();
    notifyListeners();
  }

  ScanStats get stats {
    final v = matrix.expand((r) => r).where((x) => !x.isNaN).toList();
    if (v.isEmpty) return const ScanStats(0, 511.5, 1023);
    final lo = v.reduce(math.min), hi = v.reduce(math.max);
    return ScanStats(lo, v.reduce((a, b) => a + b) / v.length, hi);
  }

  /// Unmeasured cells replaced by the average.
  List<List<double>> filled() {
    final avg = stats.avg;
    return [for (final r in matrix) [for (final v in r) v.isNaN ? avg : v]];
  }

  Map<String, dynamic> toJson(String name) => {
        'name': name,
        'created': DateTime.now().toIso8601String(),
        'rows': rows,
        'cols': cols,
        'spacing_cm': spacingCm,
        'snake': snake,
        'start_right': startRight,
        'cursor': _cursor,
        'matrix': [for (final r in matrix) [for (final v in r) v.isNaN ? null : v]],
      };
}

/// Data-relative 5-anchor Jet palette. Returns r,g,b in 0..1.
(double, double, double) jetRelative(double v, ScanStats s) {
  final a = [s.min, (s.min + s.avg) / 2, s.avg, (s.avg + s.max) / 2, s.max];
  const cols = [
    (0.0, 0.0, 1.0),
    (0.0, 1.0, 1.0),
    (0.0, 1.0, 0.0),
    (1.0, 1.0, 0.0),
    (1.0, 0.0, 0.0),
  ];
  if (v <= a.first) return cols.first;
  if (v >= a.last) return cols.last;
  for (var i = 1; i < a.length; i++) {
    if (v < a[i]) {
      final span = a[i] - a[i - 1];
      final t = span <= 1e-9 ? 0.0 : (v - a[i - 1]) / span;
      final (r0, g0, b0) = cols[i - 1];
      final (r1, g1, b1) = cols[i];
      return (r0 + (r1 - r0) * t, g0 + (g1 - g0) * t, b0 + (b1 - b0) * t);
    }
  }
  return cols.last;
}

Color jetRelativeColor(double v, ScanStats s) {
  final (r, g, b) = jetRelative(v, s);
  return Color.fromRGBO((r * 255).round(), (g * 255).round(), (b * 255).round(), 1);
}

/// Which display layer a value belongs to (nearest Jet anchor).
Layer layerOf(double v, ScanStats s) {
  final a = [s.min, (s.min + s.avg) / 2, s.avg, (s.avg + s.max) / 2, s.max];
  if (s.max - s.min < 1e-9) return Layer.soil;
  if (v < (a[0] + a[1]) / 2) return Layer.voids;
  if (v < (a[1] + a[2]) / 2) return Layer.moisture;
  if (v < (a[2] + a[3]) / 2) return Layer.soil;
  if (v < (a[3] + a[4]) / 2) return Layer.minerals;
  return Layer.metals;
}
