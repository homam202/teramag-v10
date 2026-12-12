import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../ai/findings.dart';
import '../../core/processing/grid_math.dart';
import '../../core/processing/health.dart';
import '../../core/processing/pipeline.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/i18n.dart';
import '../../services/app_state.dart';
import '../../services/ai/ai_prompt.dart';
import '../../services/storage/scan_store.dart';
import '../connect/settings_sheet.dart';
import 'ai_sheet.dart';
import '../../widgets/heatmap_painter.dart';
import '../../widgets/iso_grid_painter.dart';
import 'filters.dart';
import 'grid_processor.dart';
import 'palettes.dart';
import 'soil_types.dart';

Color kindColor(String k) => switch (k) {
      'metal' => TM.gold,
      'void' => TM.cyan,
      'rock' => const Color(0xFFFF9800),
      'moisture' => const Color(0xFF64B5F6),
      'soil' => const Color(0xFFA1887F),
      _ => const Color(0xFF81C784),
    };

String kindName(BuildContext c, String k) => switch (k) {
      'metal' => tr(c, 'Metal', 'معدن'),
      'void' => tr(c, 'Void', 'فراغ'),
      'rock' => tr(c, 'Rock', 'صخر'),
      'soil' => tr(c, 'Soil', 'تربة'),
      'moisture' => tr(c, 'Moisture', 'رطوبة'),
      _ => tr(c, 'Organic', 'عضوي'),
    };

String verdictText(BuildContext c, Verdict v) => switch (v) {
      Verdict.realMetal => tr(c, 'Real metal likely', 'معدن حقيقي مرجّح'),
      Verdict.possibleMetal => tr(c, 'Possible metal', 'معدن محتمل'),
      Verdict.realVoid => tr(c, 'Real void likely', 'فراغ حقيقي مرجّح'),
      Verdict.possibleVoid => tr(c, 'Possible void', 'فراغ محتمل'),
      Verdict.looseSoil => tr(c, 'May be loose soil', 'قد تكون تربة رخوة'),
      Verdict.reliable => tr(c, 'Reliable detection', 'كشف موثوق'),
      Verdict.possible => tr(c, 'Possible detection', 'كشف محتمل'),
      Verdict.uncertain => tr(c, 'Uncertain detection', 'كشف غير مؤكد'),
    };

String shapeText(BuildContext c, String s) => switch (s) {
      'linear' => tr(c, 'Linear', 'خطي'),
      'planar' => tr(c, 'Planar', 'سطحي'),
      _ => tr(c, 'Compact', 'مدمج'),
    };

String stepName(BuildContext c, ProcStep s) => switch (s) {
      ProcStep.despike => tr(c, 'Despike', 'إزالة النبضات الشاذّة'),
      ProcStep.destripe => tr(c, 'Destripe', 'إزالة الخطوط'),
      ProcStep.background => tr(c, 'Background removal', 'إزالة الخلفية'),
      ProcStep.smooth => tr(c, 'Smooth', 'تنعيم'),
    };

class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({super.key});
  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  final s = AppState.I;
  final filters = ScanFilters();
  final hidden = <Layer>{};
  final _viewKey = GlobalKey();
  double depth = 1, rot = 0.6;
  bool volumetric = false, wireframe = false, autoRotate = false, aiExpanded = true;
  Timer? _autoTimer;
  int view = 0; // 0 3D, 1 2D map, 2 values, 3 profile
  int profileIdx = 0;
  bool profileRow = true;

  // caches (filters / detection are recomputed only when the inputs change)
  String? _procKey, _findKey;
  List<List<double>> _proc = const [];
  List<Finding> _finds = const [];

  @override
  void dispose() {
    _autoTimer?.cancel();
    super.dispose();
  }

  void _toggleAuto() {
    setState(() => autoRotate = !autoRotate);
    _autoTimer?.cancel();
    if (autoRotate) {
      _autoTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
        if (mounted && view == 0) setState(() => rot += 0.012);
      });
    }
  }

  void _snack(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  // ------------------------------------------------------------- data
  List<List<double>> _procMatrix() {
    final key = '${s.grid.version}|${s.steps.value.map((e) => e.index).join(',')}';
    if (key != _procKey) {
      var base = s.grid.filled();
      try {
        base = applySteps(base, s.steps.value);
      } catch (_) {
        // a failing step must never break the screen: fall back to the unfiltered data
      }
      _proc = base;
      _procKey = key;
    }
    return _proc;
  }

  List<Finding> _findings(List<List<double>> m, {String tag = 'scan'}) {
    final key = '$tag|$_procKey|${s.thresholdNt.value}|${s.soil.value}|${s.scale}|'
        '${s.refDepthCm.value}|${s.refAmpNt.value}|${s.grid.spacingCm}|${m.length}x${m.first.length}';
    if (tag == 'scan' && key == _findKey) return _finds;
    final f = buildFindings(
      m: m,
      spacingCm: s.grid.spacingCm,
      thrCounts: s.thresholdNt.value / s.scale,
      soilFactor: soilTypes[s.soil.value].factor,
      ntPerCount: s.scale,
      refDepthCm: s.refDepthCm.value,
      refAmpNt: s.refAmpNt.value,
    );
    if (tag == 'scan') {
      _finds = f;
      _findKey = key;
    }
    return f;
  }

  ScanStats _stats(List<List<double>> m) {
    final flat = [for (final r in m) ...r];
    return ScanStats(flat.reduce((a, b) => a < b ? a : b), flat.reduce((a, b) => a + b) / flat.length,
        flat.reduce((a, b) => a > b ? a : b));
  }

  String _layerName(BuildContext c, Layer l) => switch (l) {
        Layer.soil => tr(c, 'Soil', 'تربة'),
        Layer.minerals => tr(c, 'Minerals', 'معادن خام'),
        Layer.moisture => tr(c, 'Moisture', 'رطوبة'),
        Layer.voids => tr(c, 'Voids', 'فراغات'),
        Layer.metals => tr(c, 'Metals', 'معادن'),
      };

  // ------------------------------------------------------------ build
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, '3D / 4D Analysis', 'تحليل 3D / 4D')),
        actions: [
          IconButton(
            tooltip: tr(context, 'AI analysis', 'تحليل بالذكاء الاصطناعي'),
            icon: const Icon(Icons.auto_awesome, color: TM.gold),
            onPressed: _askAi,
          ),
          IconButton(
            tooltip: tr(context, 'Report', 'التقرير'),
            icon: const Icon(Icons.assignment_outlined),
            onPressed: () => _showReport(context),
          ),
          IconButton(
            tooltip: tr(context, 'Share image', 'مشاركة صورة'),
            icon: const Icon(Icons.ios_share),
            onPressed: _exportPng,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            for (final l in Layer.values)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => hidden.contains(l) ? hidden.remove(l) : hidden.add(l)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(hidden.contains(l) ? Icons.visibility_off : Icons.visibility,
                        color: hidden.contains(l) ? TM.grey : TM.cyan),
                    Text(_layerName(context, l), style: const TextStyle(fontSize: 10)),
                  ]),
                ),
              ),
          ]),
        ),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          s.grid, s.steps, s.soil, s.thresholdNt, s.ntPerCount, s.refDepthCm, s.refAmpNt
        ]),
        builder: (_, __) {
          final has = s.grid.hasData;
          final proc = _procMatrix();
          final (m, factor) = applyFilters(proc, filters);
          final noRot = filters.rotation % 4 == 0;
          final fl = noRot ? _findings(proc) : const <Finding>[];
          final pst = _stats(m);
          return Column(children: [
            Expanded(
              child: RepaintBoundary(
                key: _viewKey,
                child: Container(
                  color: TM.navy,
                  child: Stack(children: [
                    _body(context, proc, m, factor, fl),
                    if (!has) _empty(context),
                    if (view <= 1 && has) PositionedDirectional(end: 8, top: 8, width: 160, child: _aiCard(context, fl)),
                  ]),
                ),
              ),
            ),
            _bottomPanel(context, pst),
          ]);
        },
      ),
    );
  }

  // ---------------------------------------------------------------- views
  Widget _body(BuildContext context, List<List<double>> proc, List<List<double>> m, int factor, List<Finding> fl) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    switch (view) {
      case 1:
        return CustomPaint(
          size: Size.infinite,
          painter: HeatmapPainter(rtl, m, [
            for (final f in fl)
              HeatBox(
                Rect.fromLTRB(f.c0 * factor, f.r0 * factor, f.c1 * factor, f.r1 * factor),
                '${kindName(context, f.kind)} ${(f.confidence * 100).round()}%',
                kindColor(f.kind),
              )
          ]),
        );
      case 2:
        return _valuesView(m);
      case 3:
        return _profileView(context, proc);
      default:
        final top = fl.isEmpty ? null : fl.first;
        return GestureDetector(
          onPanUpdate: (d) => setState(() => rot += d.delta.dx * 0.01),
          child: CustomPaint(
            size: Size.infinite,
            painter: IsoGridPainter(m,
                depth: depth,
                volumetric: volumetric,
                rotation: rot,
                hidden: hidden,
                wireframe: wireframe,
                highlight: top == null
                    ? null
                    : Rect.fromLTRB(top.c0 * factor, top.r0 * factor, top.c1 * factor, top.r1 * factor)),
          ),
        );
    }
  }

  Widget _empty(BuildContext context) => Center(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.view_in_ar, size: 40, color: TM.cyan),
              const SizedBox(height: 8),
              Text(tr(context, 'No scan data yet', 'لا توجد بيانات مسح'), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(
                tr(context, 'Press TRIG on the sensor to measure points, or import a CSV file in Files.',
                    'اضغط TRIG في الحساس لقياس النقاط، أو استورد ملف CSV من تبويب الملفات.'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: TM.grey, fontSize: 12),
              ),
            ]),
          ),
        ),
      );

  Widget _valuesView(List<List<double>> m) {
    final scale = ColorScale(PaletteId.magnetic, false, _stats(m));
    return InteractiveViewer(
      constrained: false,
      minScale: 0.5,
      maxScale: 3,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Table(
          defaultColumnWidth: const FixedColumnWidth(42),
          children: [
            for (final row in m)
              TableRow(children: [
                for (final v in row)
                  Container(
                    height: 26,
                    alignment: Alignment.center,
                    color: scale.colorOf(v).withOpacity(0.75),
                    child: Text(v.round().toString(),
                        style: const TextStyle(fontSize: 10, color: Colors.black, fontWeight: FontWeight.w600)),
                  ),
              ]),
          ],
        ),
      ),
    );
  }

  Widget _profileView(BuildContext context, List<List<double>> mat) {
    final g = s.grid;
    final n = profileRow ? g.rows : g.cols;
    final idx = profileIdx.clamp(0, n - 1);
    final vals = profileRow ? mat[idx] : [for (final r in mat) r[idx]];
    final normal = median([for (final r in mat) ...r]);
    final thr = s.thresholdNt.value / s.scale;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Row(children: [
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: true, label: Text(tr(context, 'Row', 'صف'))),
              ButtonSegment(value: false, label: Text(tr(context, 'Column', 'عمود'))),
            ],
            selected: {profileRow},
            onSelectionChanged: (v) => setState(() {
              profileRow = v.first;
              profileIdx = 0;
            }),
          ),
          Expanded(
            child: Slider(
              value: idx.toDouble(),
              min: 0,
              max: (n - 1).toDouble(),
              divisions: n > 1 ? n - 1 : null,
              label: '${idx + 1}',
              onChanged: (v) => setState(() => profileIdx = v.round()),
            ),
          ),
          Text('${idx + 1}/$n'),
        ]),
      ),
      Expanded(child: CustomPaint(size: Size.infinite, painter: ProfilePainter(vals, normal, thr))),
    ]);
  }

  // ------------------------------------------------------------ AI card
  // ------------------------------------------------------------ AI card
  List<MapEntry<String, double>> _dist(List<Finding> fl) {
    if (fl.isEmpty) return const [];
    final l = fl.first.probs.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return l.take(3).toList();
  }

  Widget _aiCard(BuildContext context, List<Finding> fl) {
    final dist = _dist(fl);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: TM.navySurface.withOpacity(0.94),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: TM.cyan, width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          const Icon(Icons.psychology, color: TM.cyan),
          const SizedBox(width: 6),
          Expanded(child: Text(tr(context, 'Smart Analysis', 'التحليل الذكي'), style: const TextStyle(fontWeight: FontWeight.bold))),
          InkWell(
            onTap: () => setState(() => aiExpanded = !aiExpanded),
            child: Icon(aiExpanded ? Icons.unfold_less : Icons.unfold_more, size: 20, color: TM.grey),
          ),
        ]),
        const SizedBox(height: 6),
        if (!aiExpanded) Text('${fl.length} ${tr(context, 'detections', 'كشوفات')}', style: const TextStyle(color: TM.gold)),
        if (aiExpanded) ...[
          if (fl.isEmpty)
            Text(tr(context, 'No anomaly detected', 'لا توجد شاذّة'), style: const TextStyle(color: TM.grey)),
          for (final e in dist.asMap().entries) ...[
            Text('${kindName(context, e.value.key)}: ${(e.value.value * 100).round()}%',
                style: TextStyle(fontWeight: FontWeight.bold, color: e.key == 0 ? TM.gold : Colors.white)),
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 6),
              child: LinearProgressIndicator(
                  value: e.value.value, minHeight: 6, color: kindColor(e.value.key), backgroundColor: Colors.white12),
            ),
          ],
          Row(children: [
            Expanded(
              child: Text(
                fl.isEmpty ? '' : '${fl.length} ${tr(context, 'targets', 'أهداف')}',
                style: const TextStyle(fontSize: 12, color: TM.grey),
              ),
            ),
            IconButton(
              tooltip: tr(context, 'Report', 'التقرير'),
              onPressed: () => _showReport(context),
              icon: Badge(label: Text('${fl.length}'), isLabelVisible: fl.isNotEmpty, child: const Icon(Icons.list_alt, color: TM.gold)),
            ),
          ]),
        ],
      ]),
    );
  }

  // -------------------------------------------------------------- report
  String _gradeText(BuildContext c, String g) => switch (g) {
        'E' => tr(c, 'Excellent', 'ممتاز'),
        'G' => tr(c, 'Good', 'جيد'),
        'F' => tr(c, 'Fair', 'مقبول'),
        _ => tr(c, 'Poor — rescan', 'ضعيف — أعد المسح'),
      };

  Color _gradeColor(String g) => switch (g) {
        'E' => TM.cyan,
        'G' => const Color(0xFF66BB6A),
        'F' => TM.gold,
        _ => TM.hot,
      };

  String _metricName(BuildContext c, String k) => switch (k) {
        'coverage' => tr(c, 'Grid coverage', 'تغطية الشبكة'),
        'saturation' => tr(c, 'Saturation-free', 'خلو من التشبع'),
        'purity' => tr(c, 'Signal purity', 'نقاء الإشارة'),
        'coherence' => tr(c, 'Line coherence', 'تماسك الخطوط'),
        'background' => tr(c, 'Background stability', 'ثبات الخلفية'),
        _ => tr(c, 'Spatial support', 'الدعم المكاني'),
      };

  String _issueText(BuildContext c, String k, HealthReport h) => switch (k) {
        'dg1' => trf(c, '${h.unscanned} cells were not scanned. Complete the grid.', 'هناك ${h.unscanned} خلية لم تُمسح. أكمل الشبكة.',
            '${h.unscanned} cellules n\'ont pas été mesurées. Complétez la grille.'),
        'dg2' => trf(c, '${h.saturated} saturated readings: the sensor was out of range.', '${h.saturated} قراءة مشبعة: الحساس خارج المدى.',
            '${h.saturated} mesures saturées : le capteur était hors plage.'),
        'dg3' => tr(c, 'Impulse noise (spikes): apply Despike.', 'ضجيج نبضي: طبّق إزالة النبضات الشاذّة.'),
        'dg4' => tr(c, 'Offsets between lines (striping): apply Destripe.', 'فروق بين الخطوط: طبّق إزالة الخطوط.'),
        'dg5' => tr(c, 'Background drift: apply Background removal or recalibrate.', 'انجراف في الخلفية: طبّق إزالة الخلفية أو أعد المعايرة.'),
        'dg6' => tr(c, 'Spacing above 40 cm may miss small targets.', 'مسافة أكبر من 40 سم قد تفوّت الأهداف الصغيرة.'),
        _ => tr(c, 'No problems found.', 'لا توجد مشكلات.'),
      };

  // ------------------------------------------------------------- AI (optional)
  void _askAi() {
    if (s.aiUrl.value.trim().isEmpty) {
      _snack(tr(context, 'Enter the AI API URL in Settings first.', 'أدخل رابط واجهة الذكاء الاصطناعي في الإعدادات أولًا.'));
      showSettingsSheet(context);
      return;
    }
    if (!s.grid.hasData) {
      _snack(tr(context, 'There is no scan data to analyse yet.', 'لا توجد بيانات مسح لتحليلها بعد.'));
      return;
    }
    final proc = _procMatrix();
    final fl = _findings(proc);
    final h = computeHealth(
      raw: s.grid.matrix,
      spacingCm: s.grid.spacingCm,
      thrCounts: s.thresholdNt.value / s.scale,
    );
    final lang = switch (Localizations.localeOf(context).languageCode) {
      'ar' => 'Arabic',
      'fr' => 'French',
      _ => 'English',
    };
    showAiAnalysis(
      context,
      system: aiSystemPrompt(lang),
      prompt: aiUserPrompt(
        rows: s.grid.rows,
        cols: s.grid.cols,
        spacingCm: s.grid.spacingCm,
        soil: soilTypes[s.soil.value].en,
        thresholdNt: s.thresholdNt.value,
        isNt: s.bt.ntMode,
        matrix: proc,
        health: h,
        findings: fl,
        filters: [for (final st in s.steps.value) st.name],
      ),
    );
  }

  void _showReport(BuildContext context) {
    final proc = _procMatrix();
    final fl = _findings(proc);
    final h = computeHealth(
      raw: s.grid.matrix,
      spacingCm: s.grid.spacingCm,
      thrCounts: s.thresholdNt.value / s.scale,
    );
    showModalBottomSheet(
      context: context,
      backgroundColor: TM.navySurface,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.95,
        builder: (_, sc) => ListView(controller: sc, padding: const EdgeInsets.all(16), children: [
          Row(children: [
            Expanded(child: Text(tr(ctx, 'Scan health', 'صحة المسح'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
            Chip(
              label: Text('${_gradeText(ctx, h.grade)} • ${(h.score * 100).round()}%',
                  style: const TextStyle(color: TM.navy, fontWeight: FontWeight.bold)),
              backgroundColor: _gradeColor(h.grade),
            ),
          ]),
          const SizedBox(height: 8),
          for (final e in h.metrics.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                SizedBox(width: 150, child: Text(_metricName(ctx, e.key), style: const TextStyle(fontSize: 13))),
                Expanded(
                  child: LinearProgressIndicator(
                    value: e.value.clamp(0.0, 1.0).toDouble(),
                    minHeight: 8,
                    color: e.value > 0.7 ? TM.cyan : (e.value > 0.4 ? TM.gold : TM.hot),
                    backgroundColor: Colors.white12,
                  ),
                ),
                SizedBox(width: 40, child: Text(' ${(e.value * 100).round()}%', style: const TextStyle(fontSize: 12))),
              ]),
            ),
          const SizedBox(height: 8),
          for (final k in h.issues)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(k == 'dg0' ? Icons.check_circle : Icons.info_outline, size: 18, color: k == 'dg0' ? TM.cyan : TM.gold),
                const SizedBox(width: 8),
                Expanded(child: Text(_issueText(ctx, k, h), style: const TextStyle(fontSize: 13))),
              ]),
            ),
          const Divider(height: 28),
          Row(children: [
            Expanded(child: Text('${tr(ctx, 'Targets', 'الأهداف')} (${fl.length})', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
            TextButton.icon(
              onPressed: fl.isEmpty ? null : () => _exportLog(fl),
              icon: const Icon(Icons.ios_share, size: 18),
              label: Text(tr(ctx, 'Export log', 'تصدير السجل')),
            ),
          ]),
          if (fl.isEmpty) Text(tr(ctx, 'No anomaly detected', 'لا توجد شاذّة'), style: const TextStyle(color: TM.grey)),
          for (final f in fl)
            Card(
              child: ListTile(
                leading: CircleAvatar(
                    backgroundColor: kindColor(f.kind),
                    child: Text('${(f.confidence * 100).round()}', style: const TextStyle(color: TM.navy, fontWeight: FontWeight.bold, fontSize: 12))),
                title: Text('${kindName(ctx, f.kind)} • ${verdictText(ctx, f.verdict)}'),
                isThreeLine: true,
                subtitle: Text(
                  '${tr(ctx, 'Size', 'الحجم')}: ${f.widthCm.round()}×${f.lengthCm.round()} cm • ${shapeText(ctx, f.shape)}\n'
                  '${tr(ctx, 'Est. depth', 'العمق التقريبي')}: ${f.depthM.toStringAsFixed(2)} m '
                  '(${tr(ctx, soilTypes[s.soil.value].en, soilTypes[s.soil.value].ar)})'
                  '${f.edgeCut ? '\n⚠ ${tr(ctx, 'Cut by the scan edge', 'مقطوع بحافة المسح')}' : ''}'
                  '${f.lowRes ? '\n⚠ ${tr(ctx, 'Below scan resolution', 'أصغر من دقة المسح')}' : ''}\n'
                  '${(f.probs.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(3).map((e) => '${kindName(ctx, e.key)} ${(e.value * 100).round()}%').join(' • ')}',
                ),
              ),
            ),
          const SizedBox(height: 8),
          Text(tr(ctx, 'Depth and size are rough estimates; confirm them in the field.', 'العمق والحجم تقديران تقريبيان؛ تحقق منهما ميدانيًا.'),
              style: const TextStyle(color: TM.grey, fontSize: 12)),
        ]),
      ),
    );
  }

  Future<void> _exportLog(List<Finding> fl) async {
    try {
      final sb = StringBuffer(
          'kind,confidence,verdict,width_cm,length_cm,depth_m,shape,peak_counts,row0,col0,row1,col1,edge_cut,low_res\n');
      for (final f in fl) {
        sb.writeln('${f.kind},${f.confidence.toStringAsFixed(2)},${f.verdict.name},${f.widthCm.round()},'
            '${f.lengthCm.round()},${f.depthM.toStringAsFixed(2)},${f.shape},${f.peakDelta.toStringAsFixed(1)},'
            '${f.r0.toStringAsFixed(0)},${f.c0.toStringAsFixed(0)},${f.r1.toStringAsFixed(0)},${f.c1.toStringAsFixed(0)},'
            '${f.edgeCut},${f.lowRes}');
      }
      final dir = await getTemporaryDirectory();
      final path = p.join(dir.path, 'terramag_targets_${DateTime.now().millisecondsSinceEpoch}.csv');
      await File(path).writeAsString(sb.toString());
      await Share.shareXFiles([XFile(path)], text: 'TerraMag targets');
    } catch (e) {
      _snack('Export failed: $e');
    }
  }

  Future<void> _exportPng() async {
    try {
      final b = _viewKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (b == null) return;
      final img = await b.toImage(pixelRatio: 2.0);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return;
      final dir = await getTemporaryDirectory();
      final path = p.join(dir.path, 'terramag_view_${DateTime.now().millisecondsSinceEpoch}.png');
      await File(path).writeAsBytes(bytes.buffer.asUint8List());
      await Share.shareXFiles([XFile(path)], text: 'TerraMag');
    } catch (e) {
      _snack('Export failed: $e');
    }
  }

  // ------------------------------------------------------------- sheets
  void _showFilters(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: TM.navySurface,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr(ctx, 'Processing filters', 'فلاتر المعالجة'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(tr(ctx, 'Applied in order, on a copy: your recorded data is never changed.', 'تُطبَّق بالترتيب على نسخة: بياناتك المسجَّلة لا تتغير.'),
                style: const TextStyle(fontSize: 12, color: TM.grey)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final st in ProcStep.values)
                ActionChip(label: Text(stepName(ctx, st)), avatar: const Icon(Icons.add, size: 16), onPressed: () => s.addStep(st)),
            ]),
            const SizedBox(height: 12),
            Text(tr(ctx, 'Applied filters', 'الفلاتر المطبّقة'), style: const TextStyle(color: TM.cyan, fontWeight: FontWeight.bold)),
            ValueListenableBuilder<List<ProcStep>>(
              valueListenable: s.steps,
              builder: (_, list, __) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (list.isEmpty) Text(tr(ctx, 'None', 'لا يوجد'), style: const TextStyle(color: TM.grey)),
                for (var i = 0; i < list.length; i++) Text('${i + 1}. ${stepName(ctx, list[i])}'),
                const SizedBox(height: 8),
                Row(children: [
                  OutlinedButton.icon(onPressed: list.isEmpty ? null : s.undoStep, icon: const Icon(Icons.undo), label: Text(tr(ctx, 'Undo', 'تراجع'))),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(onPressed: list.isEmpty ? null : s.clearSteps, icon: const Icon(Icons.clear_all), label: Text(tr(ctx, 'Clear all', 'مسح الكل'))),
                ]),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: list.isEmpty ? null : () => _saveModified(ctx),
                  icon: const Icon(Icons.save_as),
                  label: Text(tr(ctx, 'Save modified copy', 'حفظ نسخة معدّلة')),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Future<void> _saveModified(BuildContext ctx) async {
    final g = GridProcessor(rows: s.grid.rows, cols: s.grid.cols, spacingCm: s.grid.spacingCm);
    g.loadMatrix(_procMatrix(), spacing: s.grid.spacingCm);
    final name = '${await ScanStore.I.nextName()}_mod';
    await ScanStore.I.save(name, g);
    if (ctx.mounted) {
      Navigator.pop(ctx);
      _snack('${tr(ctx, 'Saved', 'تم الحفظ')}: $name');
    }
  }

  void _pickSoil(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(tr(ctx, 'Soil type (for depth)', 'نوع التربة (لتقدير العمق)')),
        children: [
          SizedBox(
            width: double.maxFinite,
            height: 380,
            child: ListView(children: [
              for (var i = 0; i < soilTypes.length; i++)
                ListTile(
                  dense: true,
                  leading: Icon(i == s.soil.value ? Icons.radio_button_checked : Icons.radio_button_off, color: TM.cyan),
                  title: Text(tr(ctx, soilTypes[i].en, soilTypes[i].ar)),
                  onTap: () {
                    s.soil.value = i;
                    Navigator.pop(ctx);
                  },
                ),
            ]),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------- bottom panel
  Widget _bottomPanel(BuildContext context, ScanStats st) {
    Widget chip(String label, bool on, VoidCallback tap, {IconData? icon}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FilterChip(
            avatar: icon == null ? null : Icon(icon, size: 16),
            label: Text(label),
            selected: on,
            onSelected: (_) => tap(),
            selectedColor: TM.cyan.withOpacity(0.3),
            checkmarkColor: TM.cyan,
          ),
        );
    Widget action(String label, IconData icon, VoidCallback tap) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: ActionChip(avatar: Icon(icon, size: 16), label: Text(label), onPressed: tap),
        );
    final scale = ColorScale(PaletteId.magnetic, false, st);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: TM.navySurface.withOpacity(0.96),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(children: [
            Text('${st.min.round()}', style: const TextStyle(fontSize: 11, color: TM.grey)),
            const SizedBox(width: 6),
            Expanded(
              child: Container(
                height: 8,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  gradient: LinearGradient(colors: scale.legendColors()),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text('${st.max.round()}', style: const TextStyle(fontSize: 11, color: TM.grey)),
          ]),
        ),
        const SizedBox(height: 6),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 0, icon: Icon(Icons.view_in_ar, size: 20), tooltip: '3D'),
            ButtonSegment(value: 1, icon: Icon(Icons.grid_on, size: 20), tooltip: '2D'),
            ButtonSegment(value: 2, icon: Icon(Icons.pin, size: 20), tooltip: '123'),
            ButtonSegment(value: 3, icon: Icon(Icons.show_chart, size: 20), tooltip: 'Profile'),
          ],
          selected: {view},
          onSelectionChanged: (v) => setState(() => view = v.first),
        ),
        const SizedBox(height: 4),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            action(tr(context, soilTypes[s.soil.value].en, soilTypes[s.soil.value].ar), Icons.terrain, () => _pickSoil(context)),
            action('${tr(context, 'Filters', 'فلاتر')}${s.steps.value.isEmpty ? '' : ' (${s.steps.value.length})'}', Icons.tune, () => _showFilters(context)),
            if (view == 0) ...[
              chip(tr(context, 'Volumetric', 'حجمي'), volumetric, () => setState(() => volumetric = !volumetric), icon: Icons.blur_on),
              chip(tr(context, 'Wireframe', 'شبكي'), wireframe, () => setState(() => wireframe = !wireframe), icon: Icons.grid_4x4),
              chip(tr(context, 'Auto-rotate', 'دوران تلقائي'), autoRotate, _toggleAuto, icon: Icons.threed_rotation),
              PopupMenuButton<double>(
                tooltip: tr(context, 'Camera', 'الكاميرا'),
                onSelected: (v) => setState(() => rot = v),
                itemBuilder: (_) => [
                  PopupMenuItem(value: 0.0, child: Text(tr(context, 'Front', 'أمامي'))),
                  PopupMenuItem(value: 1.5708, child: Text(tr(context, 'Side', 'جانبي'))),
                  PopupMenuItem(value: 0.6, child: Text(tr(context, 'Angled', 'مائل'))),
                  PopupMenuItem(value: 3.1416, child: Text(tr(context, 'Back', 'خلفي'))),
                ],
                child: Chip(avatar: const Icon(Icons.videocam, size: 16), label: Text(tr(context, 'Camera', 'الكاميرا'))),
              ),
            ],
            if (view <= 2) ...[
              chip(tr(context, 'Error Correction', 'تصحيح الأخطاء'), filters.errorCorrection,
                  () => setState(() => filters.errorCorrection = !filters.errorCorrection), icon: Icons.healing),
              chip(tr(context, 'Interpolation', 'استيفاء'), filters.interpolation,
                  () => setState(() => filters.interpolation = !filters.interpolation), icon: Icons.blur_circular),
              chip(tr(context, 'Signal Correction', 'تصحيح الإشارة'), filters.signalCorrection,
                  () => setState(() => filters.signalCorrection = !filters.signalCorrection), icon: Icons.show_chart),
              chip(tr(context, 'Subdivision', 'تقسيم'), filters.subdivision,
                  () => setState(() => filters.subdivision = !filters.subdivision), icon: Icons.grid_view),
              chip('${tr(context, 'Rotation', 'تدوير')} ${filters.rotation % 4 * 90}°', filters.rotation % 4 != 0,
                  () => setState(() => filters.rotation = (filters.rotation + 1) % 4), icon: Icons.rotate_90_degrees_cw),
            ],
          ]),
        ),
        if (view == 0)
          Row(children: [
            const Icon(Icons.height, color: TM.cyan),
            Expanded(child: Slider(value: depth, min: 0.2, max: 2, onChanged: (v) => setState(() => depth = v))),
            Text(tr(context, 'Z scale', 'تكبير Z')),
          ]),
      ]),
    );
  }
}
