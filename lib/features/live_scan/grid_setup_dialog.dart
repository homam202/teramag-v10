import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/i18n.dart';
import '../../services/app_state.dart';

/// Grid Setup modal: start point, pattern, grid size, field dimensions.
Future<void> showGridSetup(BuildContext context) {
  final g = AppState.I.grid;
  var right = g.startRight;
  var zig = g.snake;
  var sp = g.spacingCm;
  var rows = g.rows, cols = g.cols;

  return showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      Widget label(String t) => Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 6),
            child: Text(t, style: const TextStyle(color: TM.grey, fontWeight: FontWeight.w600)),
          );
      Widget stepper(String name, int v, void Function(int) on) => Row(children: [
            Expanded(child: Text(name)),
            IconButton(onPressed: v > 4 ? () => set(() => on(v - 1)) : null, icon: const Icon(Icons.remove_circle_outline)),
            SizedBox(width: 36, child: Center(child: Text('$v', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)))),
            IconButton(onPressed: v < 64 ? () => set(() => on(v + 1)) : null, icon: const Icon(Icons.add_circle_outline)),
          ]);

      return Dialog(
        backgroundColor: TM.navySurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: TM.cyan)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.grid_on, color: TM.cyan),
                const SizedBox(width: 8),
                Text(tr(ctx, 'Grid Setup', 'إعداد الشبكة'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ]),
              label(tr(ctx, 'Start Point', 'نقطة البداية')),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: false, label: Text(tr(ctx, 'Left', 'يسار'))),
                    ButtonSegment(value: true, label: Text(tr(ctx, 'Right', 'يمين'))),
                  ],
                  selected: {right},
                  onSelectionChanged: (v) => set(() => right = v.first),
                ),
              ),
              label(tr(ctx, 'Pattern', 'النمط')),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: false, label: Text(tr(ctx, 'Parallel', 'متوازٍ'))),
                    ButtonSegment(value: true, label: Text(tr(ctx, 'Zigzag', 'متعرّج'))),
                  ],
                  selected: {zig},
                  onSelectionChanged: (v) => set(() => zig = v.first),
                ),
              ),
              label(tr(ctx, 'Grid Size', 'المسافة بين النقاط')),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 30, label: Text('30 cm')),
                    ButtonSegment(value: 40, label: Text('40 cm')),
                  ],
                  selected: {sp},
                  onSelectionChanged: (v) => set(() => sp = v.first),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  sp == 30
                      ? tr(ctx, '30 cm: denser grid, better for small and medium targets.', '30 سم: شبكة أكثف، أفضل للأهداف الصغيرة والمتوسطة.')
                      : tr(ctx, '40 cm: fewer points, faster, suited to large targets.', '40 سم: نقاط أقل وأسرع، مناسبة للأهداف الكبيرة.'),
                  style: const TextStyle(color: TM.grey, fontSize: 12),
                ),
              ),
              label(tr(ctx, 'Points', 'عدد النقاط')),
              stepper(tr(ctx, 'Columns', 'أعمدة'), cols, (v) => cols = v),
              stepper(tr(ctx, 'Rows', 'صفوف'), rows, (v) => rows = v),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: TM.gold.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: TM.gold),
                ),
                child: Text(
                  '${tr(ctx, 'Field Size', 'مساحة الحقل')}: '
                  '${(cols * sp / 100).toStringAsFixed(1)}m × ${(rows * sp / 100).toStringAsFixed(1)}m',
                  style: const TextStyle(color: TM.gold, fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
              const SizedBox(height: 6),
              Text(tr(ctx, 'Applying clears the current scan.', 'التطبيق يمسح المسح الحالي.'),
                  style: const TextStyle(color: TM.grey, fontSize: 12)),
              const SizedBox(height: 12),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr(ctx, 'Cancel', 'إلغاء'))),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () {
                    g.configure(rows: rows, cols: cols, spacingCm: sp, snake: zig, startRight: right);
                    Navigator.pop(ctx);
                  },
                  child: Text(tr(ctx, 'Apply', 'تطبيق')),
                ),
              ]),
            ]),
          ),
        ),
      );
    }),
  );
}
