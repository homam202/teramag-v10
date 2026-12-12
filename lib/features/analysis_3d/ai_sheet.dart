import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/i18n.dart';
import '../../services/ai/ai_client.dart';
import '../../services/app_state.dart';
import '../connect/settings_sheet.dart';

/// Sends the scan summary to the configured AI service and shows the answer.
void showAiAnalysis(BuildContext context, {required String system, required String prompt}) {
  final s = AppState.I;
  final provider = detectProvider(s.aiUrl.value);
  final future = askAi(
    url: s.aiUrl.value,
    key: s.aiKey.value,
    model: s.aiModel.value,
    system: system,
    prompt: prompt,
  );
  showModalBottomSheet(
    context: context,
    backgroundColor: TM.navySurface,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (_, sc) => FutureBuilder<String>(
        future: future,
        builder: (_, snap) {
          final waiting = snap.connectionState != ConnectionState.done;
          return ListView(controller: sc, padding: const EdgeInsets.all(16), children: [
            Row(children: [
              const Icon(Icons.auto_awesome, color: TM.gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(tr(ctx, 'AI analysis', 'تحليل بالذكاء الاصطناعي'),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ),
            ]),
            if (provider != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(provider.name, style: const TextStyle(color: TM.grey, fontSize: 12)),
              ),
            const SizedBox(height: 12),
            if (waiting)
              Column(children: [
                const SizedBox(height: 24),
                const CircularProgressIndicator(),
                const SizedBox(height: 12),
                Text(tr(ctx, 'Asking the AI service…', 'جارٍ سؤال خدمة الذكاء الاصطناعي…'),
                    style: const TextStyle(color: TM.grey)),
              ]),
            if (!waiting && snap.hasError) ...[
              Text(snap.error.toString(), style: const TextStyle(color: TM.hot)),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  showSettingsSheet(context);
                },
                icon: const Icon(Icons.settings),
                label: Text(tr(ctx, 'Open settings', 'فتح الإعدادات')),
              ),
            ],
            if (!waiting && snap.hasData) ...[
              SelectableText(snap.data!, style: const TextStyle(fontSize: 15, height: 1.45)),
              const SizedBox(height: 12),
              Row(children: [
                TextButton.icon(
                  onPressed: () => Clipboard.setData(ClipboardData(text: snap.data!)),
                  icon: const Icon(Icons.copy, size: 18),
                  label: Text(tr(ctx, 'Copy', 'نسخ')),
                ),
                TextButton.icon(
                  onPressed: () => Share.share(snap.data!),
                  icon: const Icon(Icons.ios_share, size: 18),
                  label: Text(tr(ctx, 'Share', 'مشاركة')),
                ),
              ]),
              const SizedBox(height: 8),
              Text(
                tr(ctx,
                    'AI suggestions are not measurements. Confirm any target in the field before acting on it.',
                    'اقتراحات الذكاء الاصطناعي ليست قياسات. تحقق من أي هدف ميدانيًا قبل التصرف بناءً عليه.'),
                style: const TextStyle(color: TM.grey, fontSize: 12),
              ),
            ],
          ]);
        },
      ),
    ),
  );
}
