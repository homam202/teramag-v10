import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/i18n.dart';
import '../../services/ai/ai_client.dart';
import '../../services/app_state.dart';
import '../../widgets/language_menu.dart';

void showQuickManual(BuildContext context) {
  final steps = [
    ('1', tr(context, 'Switch the sensor on and pair it once in the phone\'s Bluetooth settings (TerraMag_Sensor). Then open Connect and tap it.',
        'شغّل الحساس واقرنه مرة واحدة من إعدادات البلوتوث في الهاتف (TerraMag_Sensor). ثم افتح الاتصال واضغط عليه.')),
    ('2', tr(context, 'Open Live Scan to see the live value. Keep the sensor away from metal and use Smart Calibrate for a local zero.',
        'افتح المسح المباشر لرؤية القراءة الحية. أبعد الحساس عن المعادن واستخدم المعايرة الذكية لضبط صفر محلي.')),
    ('3', tr(context, 'Set the grid (start point, pattern, 30/40 cm) with the grid button.',
        'اضبط الشبكة (نقطة البداية والنمط و30/40 سم) من زر الشبكة.')),
    ('4', tr(context, 'Press TRIG on the sensor at each point. The app records it by itself; if the quality is low, tap Redo.',
        'اضغط TRIG في الحساس عند كل نقطة. يسجّلها التطبيق تلقائيًا؛ وإن كانت الجودة منخفضة اضغط إعادة القياس.')),
    ('5', tr(context, 'Open 3D/4D: switch between the 3D view, the 2D map, the values and a profile line.',
        'افتح تحليل 3D/4D: بدّل بين العرض الثلاثي والخريطة والقيم ومقطع خطي.')),
    ('6', tr(context, 'Use Filters to clean the data and the Report for scan health and the target list.',
        'استخدم الفلاتر لتنظيف البيانات والتقرير لصحة المسح وقائمة الأهداف.')),
    ('7', tr(context, 'For a second opinion, enter an AI API URL in Settings and tap the sparkle icon in the analysis screen.',
        'لرأي ثانٍ، أدخل رابط واجهة ذكاء اصطناعي في الإعدادات واضغط أيقونة النجمة في شاشة التحليل.')),
    ('8', tr(context, 'Save the scan in Files; export to CSV, share it, or share the view as an image.',
        'احفظ المسح في الملفات وصدّره CSV أو شاركه، أو شارك العرض كصورة.')),
  ];
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(children: [
        const Icon(Icons.menu_book, color: TM.gold),
        const SizedBox(width: 8),
        Text(tr(ctx, 'Quick Manual', 'دليل سريع')),
      ]),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final s in steps)
            ListTile(
              dense: true,
              leading: CircleAvatar(radius: 12, backgroundColor: TM.cyan,
                  child: Text(s.$1, style: const TextStyle(color: TM.navy, fontSize: 12))),
              title: Text(s.$2),
            ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr(ctx, 'Close', 'إغلاق')))],
    ),
  );
}

void showSettingsSheet(BuildContext context) {
  final s = AppState.I;
  final dCtl = TextEditingController(text: s.refDepthCm.value > 0 ? s.refDepthCm.value.toStringAsFixed(0) : '');
  final aCtl = TextEditingController(text: s.refAmpNt.value > 0 ? s.refAmpNt.value.toStringAsFixed(0) : '');
  final urlCtl = TextEditingController(text: s.aiUrl.value);
  final keyCtl = TextEditingController(text: s.aiKey.value);
  final modelCtl = TextEditingController(text: s.aiModel.value);
  final hideKey = ValueNotifier<bool>(true);
  void applyCal() {
    s.refDepthCm.value = double.tryParse(dCtl.text.trim()) ?? 0;
    s.refAmpNt.value = double.tryParse(aCtl.text.trim()) ?? 0;
  }

  showModalBottomSheet(
    context: context,
    backgroundColor: TM.navySurface,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr(ctx, 'Settings', 'الإعدادات'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.translate),
            title: Text(tr(ctx, 'Language', 'اللغة')),
            trailing: const LanguageMenu(),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: s.audioOn,
            builder: (_, v, __) => SwitchListTile(
              secondary: const Icon(Icons.volume_up),
              title: Text(tr(ctx, 'Audio feedback', 'التنبيه الصوتي')),
              value: v,
              onChanged: (x) => s.audioOn.value = x,
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: s.vibrateOn,
            builder: (_, v, __) => SwitchListTile(
              secondary: const Icon(Icons.vibration),
              title: Text(tr(ctx, 'Vibration', 'الاهتزاز')),
              value: v,
              onChanged: (x) => s.vibrateOn.value = x,
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: s.useDb,
            builder: (_, v, __) => SwitchListTile(
              secondary: const Icon(Icons.swap_vert),
              title: Text(tr(ctx, 'Map the total-field gradient (dB)', 'رسم تدرج المجال الكلي (dB)')),
              subtitle: Text(tr(ctx, 'Less sensitive to tilt than the measured value v', 'أقل تأثرًا بالميلان من القيمة المقاسة v')),
              value: v,
              onChanged: (x) => s.useDb.value = x,
            ),
          ),
          ValueListenableBuilder<double>(
            valueListenable: s.ntPerCount,
            builder: (_, v, __) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(left: 16, right: 16),
                child: Text('${tr(ctx, 'Legacy protocol scale', 'معامل البروتوكول القديم')}: ${v.toStringAsFixed(1)} nT / count'),
              ),
              Slider(value: v.clamp(0.1, 200.0).toDouble(), min: 0.1, max: 200, onChanged: (x) => s.ntPerCount.value = x),
            ]),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(tr(ctx, 'Depth calibration (optional)', 'معايرة العمق (اختياري)'),
                style: const TextStyle(fontWeight: FontWeight.bold, color: TM.cyan)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(tr(ctx, 'If you know a target\'s true depth and its amplitude, enter them so the depth estimate follows your site.',
                    'إن عرفت العمق الحقيقي لهدف وسعة إشارته فأدخلهما ليتبع تقدير العمق موقعك.'),
                style: const TextStyle(fontSize: 12, color: TM.grey)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: dCtl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: tr(ctx, 'Known depth (cm)', 'العمق المعروف (سم)')),
                  onChanged: (_) => applyCal(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: aCtl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: tr(ctx, 'At amplitude (nT)', 'عند سعة (nT)')),
                  onChanged: (_) => applyCal(),
                ),
              ),
            ]),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(children: [
              const Icon(Icons.auto_awesome, size: 18, color: TM.gold),
              const SizedBox(width: 8),
              Text(tr(ctx, 'AI analysis (optional, needs internet)', 'تحليل بالذكاء الاصطناعي (اختياري، يحتاج إنترنت)'),
                  style: const TextStyle(fontWeight: FontWeight.bold, color: TM.cyan)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: TextField(
              controller: urlCtl,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: tr(ctx, 'API URL', 'رابط الواجهة (API URL)'),
                hintText: 'https://api.openai.com/v1/chat/completions',
              ),
              onChanged: (v) => s.aiUrl.value = v.trim(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: ValueListenableBuilder<String>(
              valueListenable: s.aiUrl,
              builder: (_, url, __) => ValueListenableBuilder<String>(
                valueListenable: s.aiModel,
                builder: (_, model, __) {
                  if (url.isEmpty) {
                    return Text(
                      tr(ctx, 'Paste your provider\'s API URL: the app recognises the provider and the request format from it.',
                          'الصق رابط واجهة المزوّد: يتعرّف التطبيق منه على المزوّد وصيغة الطلب.'),
                      style: const TextStyle(fontSize: 12, color: TM.grey),
                    );
                  }
                  final p = detectProvider(url);
                  if (p == null) {
                    return Text(tr(ctx, 'This does not look like a valid URL.', 'هذا لا يبدو رابطًا صالحًا.'),
                        style: const TextStyle(fontSize: 12, color: TM.hot));
                  }
                  final m = model.trim().isNotEmpty
                      ? model.trim()
                      : (p.defaultModel.isEmpty ? tr(ctx, 'type the model name below', 'اكتب اسم النموذج أدناه') : p.defaultModel);
                  return Text('✓ ${tr(ctx, 'Detected', 'تم التعرّف')}: ${p.name}  •  ${tr(ctx, 'model', 'النموذج')}: $m',
                      style: const TextStyle(fontSize: 12, color: TM.cyan));
                },
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: ValueListenableBuilder<bool>(
              valueListenable: hideKey,
              builder: (_, hide, __) => TextField(
                controller: keyCtl,
                obscureText: hide,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: tr(ctx, 'API key', 'مفتاح الواجهة (API key)'),
                  suffixIcon: IconButton(
                    icon: Icon(hide ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => hideKey.value = !hide,
                  ),
                ),
                onChanged: (v) => s.aiKey.value = v.trim(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              controller: modelCtl,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: tr(ctx, 'Model (optional)', 'النموذج (اختياري)'),
                hintText: tr(ctx, 'leave empty to use the suggested one', 'اتركه فارغًا لاستخدام المقترح'),
              ),
              onChanged: (v) => s.aiModel.value = v.trim(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              tr(ctx,
                  'Only when you tap the sparkle icon, a summary of the scan (statistics, detected targets and a reduced grid) is sent '
                  'to this service. The key is stored on this phone only. Everything else works offline.',
                  'فقط عند ضغط أيقونة النجمة يُرسَل ملخص المسح (إحصاءات والأهداف المكتشفة وشبكة مصغّرة) إلى هذه الخدمة. '
                  'يُحفظ المفتاح على هذا الهاتف فقط. وكل ما عدا ذلك يعمل دون إنترنت.'),
              style: const TextStyle(fontSize: 11, color: TM.grey),
            ),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    ),
  );
}
