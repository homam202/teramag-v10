import 'dart:math' as math;
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';

/// Synthesised alert tones (no audio assets needed):
/// metal = high double beep, void = low long tone.
class TonePlayer {
  final AudioPlayer _p = AudioPlayer();
  late final Uint8List _metal = _wav([[1500, 0.09], [0, 0.05], [1500, 0.09]]);
  late final Uint8List _void = _wav([[320, 0.30]]);

  Future<void> metal() => _play(_metal);
  Future<void> voidTone() => _play(_void);

  Future<void> _play(Uint8List b) async {
    try {
      await _p.stop();
      await _p.play(BytesSource(b));
    } catch (_) {/* audio is best-effort */}
  }

  /// segments: [frequencyHz (0 = silence), seconds]. 16-bit mono PCM WAV, 22.05 kHz.
  static Uint8List _wav(List<List<double>> segs) {
    const rate = 22050;
    final samples = <int>[];
    for (final s in segs) {
      final n = (s[1] * rate).round();
      for (var i = 0; i < n; i++) {
        final fade = math.min(1.0, math.min(i, n - i) / (rate * 0.008)); // click-free edges
        final v = s[0] == 0 ? 0.0 : math.sin(2 * math.pi * s[0] * i / rate) * 0.8 * fade;
        samples.add((v * 32767).round());
      }
    }
    final data = ByteData(44 + samples.length * 2);
    void str(int o, String t) {
      for (var i = 0; i < t.length; i++) {
        data.setUint8(o + i, t.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    data.setUint32(4, 36 + samples.length * 2, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, 1, Endian.little);
    data.setUint32(24, rate, Endian.little);
    data.setUint32(28, rate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    str(36, 'data');
    data.setUint32(40, samples.length * 2, Endian.little);
    for (var i = 0; i < samples.length; i++) {
      data.setInt16(44 + i * 2, samples[i], Endian.little);
    }
    return data.buffer.asUint8List();
  }
}
