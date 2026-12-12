import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/i18n.dart';
import '../../services/app_state.dart';
import '../../services/bt/classic_service.dart';
import '../../widgets/compass_widget.dart';
import '../../widgets/grid_mini_map.dart';
import '../../widgets/tech_background.dart';
import '../../widgets/thermal_bar.dart';
import '../../widgets/trace_chart.dart';
import 'grid_setup_dialog.dart';

class LiveScanScreen extends StatelessWidget {
  const LiveScanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppState.I;
    return Scaffold(
      body: TechBackground(
        child: SafeArea(
          child: Column(children: [
            _TopBar(s),
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), children: [
                _LiveSection(s),
                const SizedBox(height: 8),
                const TraceChart(height: 80),
                const SizedBox(height: 8),
                _PointCard(s),
                const SizedBox(height: 8),
                _RecordCard(s),
                const SizedBox(height: 8),
                GridMiniMap(grid: s.grid, height: 220),
                const SizedBox(height: 8),
                _ThresholdCard(s),
              ]),
            ),
            _Actions(s),
            const SizedBox(height: 8),
          ]),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final AppState s;
  const _TopBar(this.s);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Row(children: [
          StreamBuilder<BtStatus>(
            stream: s.bt.status,
            initialData: s.bt.current,
            builder: (_, snap) {
              final ok = snap.data == BtStatus.connected;
              return Chip(
                avatar: Icon(Icons.bluetooth, size: 18, color: ok ? TM.cyan : TM.grey),
                label: Text(ok ? tr(context, 'Connected', 'متصل') : tr(context, 'Disconnected', 'غير متصل')),
                side: BorderSide(color: ok ? TM.cyan : Colors.white24),
              );
            },
          ),
          const SizedBox(width: 8),
          ValueListenableBuilder<String>(
            valueListenable: s.bt.protocol,
            builder: (_, p, __) => p.isEmpty ? const SizedBox.shrink() : Chip(label: Text(p, style: const TextStyle(fontSize: 12))),
          ),
          const Spacer(),
          const CompassWidget(size: 54),
        ]),
      );
}

class _LiveSection extends StatelessWidget {
  final AppState s;
  const _LiveSection(this.s);
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([s.live, s.baseline, s.thresholdNt, s.ntPerCount, s.peak, s.bt.protocol]),
        builder: (_, __) {
          final v = s.live.value;
          final st = s.alertState(v);
          final alert = st != 0;
          final d = s.deltaNt(v);
          final nt = s.bt.ntMode; // V2: values are nT relative to the sensor's own zero
          final thr = s.thresholdNt.value;
          final fraction = nt ? 0.5 + d / (8 * thr) : v / 1023;
          final ticks = nt
              ? ['+${(4 * thr).round()}', '+${(2 * thr).round()}', '0', '-${(2 * thr).round()}', '-${(4 * thr).round()}']
              : ['1023', '768', '512', '256', '0'];
          return SizedBox(
            height: 300,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(padding: const EdgeInsets.fromLTRB(4, 8, 8, 8), child: ThermalBar(fraction: fraction, ticks: ticks)),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  FittedBox(child: Text('${v.round()}', style: Theme.of(context).textTheme.displayLarge)),
                  Text(
                    s.baseline.value == null
                        ? tr(context, 'Not calibrated', 'غير معايَر')
                        : 'Δ ${d >= 0 ? '+' : ''}${d.toStringAsFixed(0)} nT',
                    style: TextStyle(fontSize: 18, color: alert ? TM.gold : TM.grey, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: st > 0 ? TM.gold : (st < 0 ? TM.cyan : Colors.transparent),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: alert ? (st > 0 ? TM.gold : TM.cyan) : Colors.white24),
                    ),
                    child: Text(
                      st > 0 ? tr(context, 'METAL', 'معدن') : (st < 0 ? tr(context, 'VOID', 'فراغ') : tr(context, 'Normal', 'طبيعي')),
                      style: TextStyle(color: alert ? TM.navy : TM.grey, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('${tr(context, 'Peak', 'الذروة')}: ${s.peak.value.toStringAsFixed(0)} nT',
                        style: const TextStyle(color: TM.grey, fontSize: 13)),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: tr(context, 'Reset peak', 'تصفير الذروة'),
                      onPressed: s.resetPeak,
                      icon: const Icon(Icons.restart_alt, size: 20, color: TM.cyan),
                    ),
                  ]),
                ]),
              ),
            ]),
          );
        },
      );
}

/// The last point measured on the device (protocol V2): quality, tilt, noise and a Redo button.
class _PointCard extends StatelessWidget {
  final AppState s;
  const _PointCard(this.s);
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<PointPacket?>(
        valueListenable: s.lastPoint,
        builder: (_, p, __) {
          if (p == null) {
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  const Icon(Icons.touch_app, color: TM.gold),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      tr(context, 'Press TRIG on the sensor to measure the next point.', 'اضغط TRIG في الحساس لقياس النقطة التالية.'),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ]),
              ),
            );
          }
          final q = p.quality;
          final qc = q >= 80 ? TM.cyan : (q >= 50 ? TM.gold : TM.hot);
          return Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: qc)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text('#${p.id}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  const SizedBox(width: 12),
                  Chip(
                    label: Text('${tr(context, 'Quality', 'الجودة')} $q%',
                        style: const TextStyle(color: TM.navy, fontWeight: FontWeight.bold)),
                    backgroundColor: qc,
                  ),
                  const Spacer(),
                  OutlinedButton.icon(
                    onPressed: s.redoLastPoint,
                    icon: const Icon(Icons.replay, size: 18),
                    label: Text(tr(context, 'Redo', 'إعادة القياس')),
                  ),
                ]),
                const SizedBox(height: 6),
                Text(
                  'v ${p.v.round()} nT • dB ${p.db.round()} nT • ${tr(context, 'tilt', 'ميل')} ${p.tiltDeg.toStringAsFixed(1)}° • '
                  '${tr(context, 'noise', 'ضجيج')} ${p.sdNt.round()} nT',
                  style: const TextStyle(fontSize: 12, color: TM.grey),
                ),
                if (p.warmUp)
                  Text('⚠ ${tr(context, 'Sensor still warming up: readings may drift.', 'الحساس ما زال يسخن: قد تنجرف القراءات.')}',
                      style: const TextStyle(fontSize: 12, color: TM.gold)),
                if (!p.calibrated)
                  Text('⚠ ${tr(context, 'Rotation calibration is missing on the device.', 'معايرة الدوران غير مكتملة في الجهاز.')}',
                      style: const TextStyle(fontSize: 12, color: TM.gold)),
                if (q < 50)
                  Text('⚠ ${tr(context, 'Low quality: consider measuring this point again.', 'جودة منخفضة: يُفضَّل إعادة قياس هذه النقطة.')}',
                      style: const TextStyle(fontSize: 12, color: TM.hot)),
              ]),
            ),
          );
        },
      );
}

class _RecordCard extends StatelessWidget {
  final AppState s;
  const _RecordCard(this.s);
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([s.grid, s.bt.protocol]),
        builder: (_, __) {
          final g = s.grid;
          final (nr, nc) = g.nextCell;
          final legacy = s.bt.protocol.value == 'LEGACY';
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                Row(children: [
                  Text('${tr(context, 'Point', 'نقطة')} ${g.captured} / ${g.total}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  const Spacer(),
                  Text(
                    g.isComplete
                        ? tr(context, 'Scan complete', 'اكتمل المسح')
                        : '${tr(context, 'Line', 'خط')} ${g.currentLine}/${g.rows} • ${tr(context, 'next', 'التالي')}: ${nr + 1},${nc + 1}',
                    style: const TextStyle(fontSize: 12, color: TM.grey),
                  ),
                ]),
                Text('${g.rows}×${g.cols} • ${g.spacingCm} cm • ${g.fieldWidthM.toStringAsFixed(1)}×${g.fieldHeightM.toStringAsFixed(1)} m',
                    style: const TextStyle(fontSize: 11, color: TM.grey)),
                const SizedBox(height: 6),
                LinearProgressIndicator(value: g.total == 0 ? 0 : g.captured / g.total, color: TM.cyan, backgroundColor: Colors.white12),
                const SizedBox(height: 8),
                Row(children: [
                  if (legacy)
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: TM.gold, foregroundColor: TM.navy),
                        onPressed: g.isComplete ? null : s.capture,
                        icon: const Icon(Icons.add_location_alt),
                        label: Text(tr(context, 'RECORD', 'تسجيل'), style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    )
                  else
                    const Spacer(),
                  IconButton(tooltip: tr(context, 'Undo last point', 'تراجع عن آخر نقطة'), onPressed: g.captured == 0 ? null : g.undoLast, icon: const Icon(Icons.undo, color: TM.cyan)),
                  IconButton(tooltip: tr(context, 'Grid Setup', 'إعداد الشبكة'), onPressed: () => showGridSetup(context), icon: const Icon(Icons.grid_on, color: TM.cyan)),
                  IconButton(
                    tooltip: tr(context, 'New scan', 'مسح جديد'),
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text(tr(ctx, 'Clear the current scan?', 'مسح بيانات المسح الحالي؟')),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr(ctx, 'Cancel', 'إلغاء'))),
                            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr(ctx, 'Clear', 'مسح'))),
                          ],
                        ),
                      );
                      if (ok == true) g.reset();
                    },
                    icon: const Icon(Icons.delete_sweep, color: TM.grey),
                  ),
                ]),
              ]),
            ),
          );
        },
      );
}

class _ThresholdCard extends StatelessWidget {
  final AppState s;
  const _ThresholdCard(this.s);
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
        valueListenable: s.thresholdNt,
        builder: (_, t, __) => Column(children: [
          Row(children: [
            const Icon(Icons.tune, size: 18, color: TM.cyan),
            const SizedBox(width: 6),
            Text(tr(context, 'Detection threshold', 'عتبة الكشف')),
            const Spacer(),
            Text('${t.round()} nT', style: const TextStyle(color: TM.gold, fontWeight: FontWeight.bold)),
          ]),
          Slider(value: t.clamp(15.0, 500.0).toDouble(), min: 15, max: 500, onChanged: (x) => s.thresholdNt.value = x),
        ]),
      );
}

class _Actions extends StatelessWidget {
  final AppState s;
  const _Actions(this.s);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          IconButton.filledTonal(
            iconSize: 28,
            tooltip: tr(context, 'Zero-Point', 'نقطة الصفر'),
            onPressed: () {
              s.zeroPoint();
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(tr(context, 'Zero-point set at current reading', 'تم ضبط نقطة الصفر عند القراءة الحالية'))));
            },
            icon: const Icon(Icons.filter_center_focus),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SizedBox(
              height: 56,
              child: FilledButton.icon(
                onPressed: () async {
                  final m = ScaffoldMessenger.of(context);
                  m.showSnackBar(SnackBar(content: Text(tr(context, 'Calibrating… keep the sensor still (2 s)', 'جارٍ المعايرة… ثبّت الجهاز (ثانيتان)'))));
                  final r = await s.calibrate();
                  m.hideCurrentSnackBar();
                  m.showSnackBar(SnackBar(
                      content: Text(r == null
                          ? tr(context, 'No data received. Switch Live Scan on in the sensor menu.', 'لا توجد بيانات. فعّل Live Scan من قائمة الحساس.')
                          : '${tr(context, 'Baseline set', 'تم ضبط المرجع')}: ${r.round()}')));
                },
                icon: const Icon(Icons.auto_fix_high),
                label: Text(tr(context, 'Smart Calibrate', 'معايرة ذكية'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          ValueListenableBuilder<bool>(
            valueListenable: s.audioOn,
            builder: (_, on, __) => IconButton.filledTonal(
              iconSize: 28,
              tooltip: tr(context, 'Audio feedback', 'التنبيه الصوتي'),
              onPressed: () => s.audioOn.value = !on,
              icon: Icon(on ? Icons.volume_up : Icons.volume_off, color: on ? TM.gold : TM.grey),
            ),
          ),
        ]),
      );
}
