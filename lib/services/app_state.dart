import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../core/processing/pipeline.dart';
import '../features/analysis_3d/grid_processor.dart';
import 'bt/classic_service.dart';
import 'tone_player.dart';
import 'trace_buffer.dart';

/// App-wide singleton. Only the locale uses ChangeNotifier (root rebuild);
/// everything that changes often uses ValueNotifier to keep rebuilds local.
class AppState extends ChangeNotifier {
  AppState._() {
    bt.samples.listen(_onSample);
    bt.points.listen(_onPoint);
    grid.addListener(_persist);
    for (final n in [aiUrl, aiKey, aiModel, useDb, thresholdNt, soil]) {
      n.addListener(savePrefs);
    }
    _restore();
    _loadPrefs();
  }
  static final I = AppState._();

  final bt = BtService();
  final grid = GridProcessor(rows: 16, cols: 16, spacingCm: 30);
  final tone = TonePlayer();
  final trace = TraceBuffer();

  Locale locale = const Locale('en');
  void setLocale(Locale l) {
    locale = l;
    savePrefs();
    notifyListeners();
  }

  // ---- navigation / live values -------------------------------------------
  final tab = ValueNotifier<int>(0);
  final live = ValueNotifier<double>(0);
  final baseline = ValueNotifier<double?>(null);
  final peak = ValueNotifier<double>(0); // largest |delta| (nT) since the last reset

  // ---- scan settings ----------------------------------------------------
  final thresholdNt = ValueNotifier<double>(50); // detection threshold, nT
  final ntPerCount = ValueNotifier<double>(1.0); // legacy sensor scale (V2 values are already nT)
  final audioOn = ValueNotifier<bool>(true);
  final vibrateOn = ValueNotifier<bool>(true);
  final useDb = ValueNotifier<bool>(false); // map the total-field gradient (dB) instead of v

  // ---- last measured point (protocol V2) ----------------------------------
  final lastPoint = ValueNotifier<PointPacket?>(null);
  int _lastPointId = 0;
  bool _redoPending = false;

  // ---- analysis settings ------------------------------------------------
  final soil = ValueNotifier<int>(0); // index into soilTypes
  final refDepthCm = ValueNotifier<double>(0); // depth calibration (0 = off)
  final refAmpNt = ValueNotifier<double>(0);
  final steps = ValueNotifier<List<ProcStep>>(const []); // filter history

  // ---- AI (optional, needs internet) ---------------------------------------
  final aiUrl = ValueNotifier<String>('');
  final aiKey = ValueNotifier<String>('');
  final aiModel = ValueNotifier<String>('');

  void addStep(ProcStep s) => steps.value = [...steps.value, s];
  void undoStep() {
    if (steps.value.isNotEmpty) steps.value = steps.value.sublist(0, steps.value.length - 1);
  }

  void clearSteps() => steps.value = const [];

  /// nT per sensor unit: V2 values are already nT, legacy counts use the user's scale.
  double get scale => bt.ntMode ? 1.0 : ntPerCount.value;

  // ---- live processing --------------------------------------------------
  DateTime _lastBeep = DateTime.fromMillisecondsSinceEpoch(0);

  double deltaNt(double v) => baseline.value == null ? 0 : (v - baseline.value!) * scale;

  /// +1 = positive anomaly (metal), -1 = negative anomaly (void), 0 = normal.
  int alertState(double v) {
    if (baseline.value == null) return 0;
    final d = deltaNt(v);
    if (d > thresholdNt.value) return 1;
    if (d < -thresholdNt.value) return -1;
    return 0;
  }

  void _onSample(SensorSample s) {
    final v = (useDb.value && s.db != null) ? s.db! : s.value;
    live.value = v;
    trace.add(v);
    if (bt.ntMode && baseline.value == null) baseline.value = 0; // the device already subtracts its zero
    if (baseline.value != null) {
      final p = deltaNt(v).abs();
      if (p > peak.value) peak.value = p;
    }
    final st = alertState(v);
    final now = DateTime.now();
    if (st != 0 && now.difference(_lastBeep).inMilliseconds > 350) {
      _lastBeep = now;
      if (audioOn.value) st > 0 ? tone.metal() : tone.voidTone();
      if (vibrateOn.value) st > 0 ? HapticFeedback.heavyImpact() : HapticFeedback.selectionClick();
    }
  }

  /// A point measured on the device (TRIG). Always acknowledged, recorded only once.
  void _onPoint(PointPacket p) {
    if (p.id == _lastPointId && !_redoPending) {
      bt.sendAck(p.id); // retransmission after a lost ACK
      return;
    }
    if (!grid.isComplete) {
      grid.addReading(useDb.value ? p.db : p.v);
      _lastPointId = p.id;
      _redoPending = false;
      lastPoint.value = p;
      if (vibrateOn.value) {
        p.quality < 50 ? HapticFeedback.heavyImpact() : HapticFeedback.lightImpact();
      }
    }
    bt.sendAck(p.id);
  }

  /// Throws away the last point and asks the device to measure it again with the same number.
  void redoLastPoint() {
    if (lastPoint.value == null) return;
    grid.undoLast();
    _redoPending = true;
    lastPoint.value = null;
    bt.sendRedo();
  }

  /// Records the current live reading (used with the legacy protocol).
  void capture() {
    if (!grid.isComplete) grid.addReading(live.value);
  }

  void zeroPoint() => baseline.value = live.value;
  void resetPeak() => peak.value = 0;

  /// Averages ~2 s of readings and uses the result as the local baseline.
  Future<double?> calibrate({Duration duration = const Duration(seconds: 2)}) async {
    final vals = <double>[];
    final sub = bt.samples.listen((s) => vals.add((useDb.value && s.db != null) ? s.db! : s.value));
    await Future.delayed(duration);
    await sub.cancel();
    if (vals.isEmpty) return null;
    baseline.value = vals.reduce((a, b) => a + b) / vals.length;
    peak.value = 0;
    return baseline.value;
  }

  // ---- the current scan survives app restarts / crashes ----------------
  Timer? _saveT;
  Future<File> _curFile() async =>
      File('${(await getApplicationSupportDirectory()).path}/current_scan.json');

  void _persist() {
    _saveT?.cancel();
    _saveT = Timer(const Duration(milliseconds: 500), () async {
      try {
        await (await _curFile()).writeAsString(jsonEncode(grid.toJson('current')));
      } catch (_) {}
    });
  }

  Future<void> _restore() async {
    try {
      final f = await _curFile();
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      final m = [
        for (final r in j['matrix'] as List)
          [for (final v in r as List) v == null ? double.nan : (v as num).toDouble()]
      ];
      grid.snake = j['snake'] as bool? ?? grid.snake;
      grid.startRight = j['start_right'] as bool? ?? grid.startRight;
      grid.loadMatrix(m, spacing: j['spacing_cm'] as int?, cursor: j['cursor'] as int?);
    } catch (_) {}
  }

  // ---- preferences (language, AI fields, a few options) ----------------------
  Timer? _prefsT;
  Future<File> _prefsFile() async =>
      File('${(await getApplicationSupportDirectory()).path}/prefs.json');

  void savePrefs() {
    _prefsT?.cancel();
    _prefsT = Timer(const Duration(milliseconds: 600), () async {
      try {
        await (await _prefsFile()).writeAsString(jsonEncode({
          'locale': locale.languageCode,
          'aiUrl': aiUrl.value,
          'aiKey': aiKey.value,
          'aiModel': aiModel.value,
          'useDb': useDb.value,
          'threshold': thresholdNt.value,
          'soil': soil.value,
        }));
      } catch (_) {}
    });
  }

  Future<void> _loadPrefs() async {
    try {
      final f = await _prefsFile();
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      final lc = j['locale'] as String?;
      if (lc == 'en' || lc == 'ar' || lc == 'fr') {
        locale = Locale(lc!);
        notifyListeners();
      }
      aiUrl.value = j['aiUrl'] as String? ?? '';
      aiKey.value = j['aiKey'] as String? ?? '';
      aiModel.value = j['aiModel'] as String? ?? '';
      useDb.value = j['useDb'] as bool? ?? false;
      thresholdNt.value = ((j['threshold'] as num?) ?? 50).toDouble().clamp(5.0, 2000.0).toDouble();
      soil.value = (j['soil'] as int? ?? 0).clamp(0, 99).toInt();
    } catch (_) {}
  }
}
