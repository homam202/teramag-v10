import 'package:flutter/material.dart';
import 'grid_processor.dart';

enum PaletteId { magnetic, jet, hot, viridis, rainbow, electric }

const _stops = <PaletteId, List<List<double>>>{
  PaletteId.jet: [[0, 0, 1], [0, 1, 1], [0, 1, 0], [1, 1, 0], [1, 0, 0]],
  PaletteId.hot: [[0, 0, 0], [0.9, 0, 0], [1, 0.8, 0], [1, 1, 1]],
  PaletteId.viridis: [
    [0.267, 0.005, 0.329], [0.231, 0.318, 0.545], [0.128, 0.567, 0.551], [0.369, 0.789, 0.383], [0.993, 0.906, 0.144]
  ],
  PaletteId.rainbow: [
    [0.5, 0, 0.8], [0, 0, 1], [0, 0.8, 1], [0, 0.9, 0.2], [1, 1, 0], [1, 0.5, 0], [1, 0, 0]
  ],
  PaletteId.electric: [[0, 0, 0], [0.1, 0.1, 0.5], [0.5, 0.1, 0.7], [1, 0.5, 0.1], [1, 1, 0.8]],
};

Color _lerpStops(List<List<double>> s, double t) {
  final pos = t.clamp(0.0, 1.0) * (s.length - 1);
  final i = pos.floor().clamp(0, s.length - 2);
  final f = pos - i;
  double mix(int k) => s[i][k] + (s[i + 1][k] - s[i][k]) * f;
  return Color.fromRGBO((mix(0) * 255).round(), (mix(1) * 255).round(), (mix(2) * 255).round(), 1);
}

/// Maps a data value to a colour for the chosen palette.
/// `magnetic` = data-relative Jet anchored on min / avg / max (default).
class ColorScale {
  final PaletteId id;
  final bool reverse;
  final ScanStats stats;
  const ColorScale(this.id, this.reverse, this.stats);

  Color colorOf(double v) {
    final lo = stats.min, hi = stats.max;
    if (id == PaletteId.magnetic) {
      return jetRelativeColor(reverse ? lo + hi - v : v, stats);
    }
    final span = (hi - lo).abs() < 1e-9 ? 1.0 : hi - lo;
    var t = ((v - lo) / span).clamp(0.0, 1.0);
    if (reverse) t = 1 - t;
    return _lerpStops(_stops[id]!, t);
  }

  List<Color> legendColors() {
    if (id == PaletteId.magnetic) {
      const base = [Color(0xFF0000FF), Color(0xFF00FFFF), Color(0xFF00FF00), Color(0xFFFFFF00), Color(0xFFFF0000)];
      return reverse ? base.reversed.toList() : base;
    }
    final lo = stats.min, hi = stats.max;
    return [for (var i = 0; i < 9; i++) colorOf(lo + (hi - lo) * i / 8)];
  }
}

String paletteName(BuildContext c, PaletteId p, String Function(String, String) t) => switch (p) {
      PaletteId.magnetic => t('Default', 'افتراضي'),
      PaletteId.jet => 'Jet',
      PaletteId.hot => 'Hot',
      PaletteId.viridis => 'Viridis',
      PaletteId.rainbow => t('Rainbow', 'قوس قزح'),
      PaletteId.electric => 'Electric',
    };
