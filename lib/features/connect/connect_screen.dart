import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/i18n.dart';
import '../../services/app_state.dart';
import '../../services/bt/classic_service.dart';
import '../../widgets/language_menu.dart';
import '../../widgets/tech_background.dart';
import '../../widgets/terramag_logo.dart';
import 'settings_sheet.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});
  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final s = AppState.I;
  String? _last;

  @override
  void initState() {
    super.initState();
    s.bt.lastDevice().then((m) {
      if (mounted) setState(() => _last = m?['name']);
    });
    s.bt.refreshDevices(discover: false); // paired devices only, no scan at start-up
    s.bt.autoConnectLast();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: TechBackground(
        child: SafeArea(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Row(children: [
              const TerraMagLogo(size: 52),
              const SizedBox(width: 12),
              const Text('TerraMag', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
              const Spacer(),
              const LanguageMenu(),
            ]),
            const SizedBox(height: 20),
            _statusCard(context),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _Tile(Icons.menu_book, tr(context, 'Quick Manual', 'دليل سريع'), () => showQuickManual(context))),
              const SizedBox(width: 12),
              Expanded(child: _Tile(Icons.settings, tr(context, 'Settings', 'الإعدادات'), () => showSettingsSheet(context))),
            ]),
            const SizedBox(height: 20),
            Row(children: [
              Text(tr(context, 'Sensors', 'الحساسات'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const Spacer(),
              ValueListenableBuilder<bool>(
                valueListenable: s.bt.scanning,
                builder: (_, busy, __) => TextButton.icon(
                  onPressed: busy ? null : () => s.bt.refreshDevices(),
                  icon: busy
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.search),
                  label: Text(tr(context, 'Search', 'بحث')),
                ),
              ),
            ]),
            ValueListenableBuilder<List<BtDevice>>(
              valueListenable: s.bt.devices,
              builder: (_, list, __) {
                if (list.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(children: [
                      Text(tr(context, 'No sensor found yet.', 'لم يُعثر على حساس بعد.'), style: const TextStyle(color: TM.grey)),
                      const SizedBox(height: 8),
                      Text(
                        tr(context,
                            '1) Switch the sensor on. 2) Pair it once in the phone\'s Bluetooth settings '
                            '(name TerraMag_Sensor, PIN 1234 or 0000 if asked). 3) Come back and tap Search.',
                            '1) شغّل الحساس. 2) اقرنه مرة واحدة من إعدادات البلوتوث في الهاتف '
                            '(الاسم TerraMag_Sensor، والرقم السري 1234 أو 0000 إن طُلب). 3) ارجع واضغط بحث.'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, color: TM.grey),
                      ),
                    ]),
                  );
                }
                return Column(children: [
                  for (final d in list.take(30))
                    Card(
                      shape: d.isTerraMag
                          ? RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: const BorderSide(color: TM.gold, width: 1.5))
                          : null,
                      child: ListTile(
                        leading: Icon(Icons.bluetooth, color: d.isTerraMag ? TM.gold : TM.cyan),
                        title: Text(d.name.isEmpty ? d.address : d.name),
                        subtitle: Text([
                          d.address,
                          if (d.bonded) tr(context, 'paired', 'مقترن'),
                          if (d.rssi != null) '${d.rssi} dBm',
                        ].join(' • ')),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => s.bt.connect(d),
                      ),
                    ),
                ]);
              },
            ),
          ]),
        ),
      ),
    );
  }

  Widget _statusCard(BuildContext context) => StreamBuilder<BtStatus>(
        stream: s.bt.status,
        initialData: s.bt.current,
        builder: (_, snap) {
          final st = snap.data ?? BtStatus.disconnected;
          final ok = st == BtStatus.connected;
          final label = switch (st) {
            BtStatus.connected => tr(context, 'Connected', 'متصل'),
            BtStatus.connecting => tr(context, 'Connecting…', 'جارٍ الاتصال…'),
            BtStatus.reconnecting => tr(context, 'Reconnecting…', 'إعادة الاتصال…'),
            BtStatus.disconnected => tr(context, 'Disconnected', 'غير متصل'),
          };
          return Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: ok ? TM.cyan : Colors.white24, width: 1.5),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(children: [
                Icon(ok ? Icons.bluetooth_connected : Icons.bluetooth_searching, size: 64, color: ok ? TM.cyan : TM.grey),
                const SizedBox(height: 8),
                Text(label, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: ok ? TM.cyan : Colors.white)),
                const SizedBox(height: 4),
                Text(
                  '${tr(context, 'Last device', 'آخر جهاز')}: '
                  '${s.bt.connectedName ?? _last ?? tr(context, 'none', 'لا يوجد')}',
                  style: const TextStyle(color: TM.grey),
                ),
                _ConnectionInfo(connected: ok),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: FilledButton.icon(
                    onPressed: ok ? s.bt.disconnect : s.bt.autoConnectLast,
                    icon: Icon(ok ? Icons.link_off : Icons.autorenew),
                    label: Text(
                      ok ? tr(context, 'Disconnect', 'قطع الاتصال') : tr(context, 'Auto-Reconnect', 'إعادة الاتصال التلقائي'),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ]),
            ),
          );
        },
      );
}

/// Why a connection failed, which protocol the sensor speaks, and a raw data monitor.
class _ConnectionInfo extends StatelessWidget {
  final bool connected;
  const _ConnectionInfo({required this.connected});

  void _monitor(BuildContext context) {
    final b = AppState.I.bt;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, 'Received data', 'البيانات الواردة')),
        content: SizedBox(
          width: double.maxFinite,
          child: ValueListenableBuilder<List<String>>(
            valueListenable: b.rawLines,
            builder: (_, lines, __) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              ValueListenableBuilder<int>(
                valueListenable: b.badPackets,
                builder: (_, bad, __) => Text(
                  '${tr(ctx, 'Protocol', 'البروتوكول')}: ${b.protocol.value.isEmpty ? '-' : b.protocol.value} • '
                  '${tr(ctx, 'valid', 'سليمة')}: ${b.goodPackets.value} • ${tr(ctx, 'rejected', 'مرفوضة')}: $bad',
                  style: const TextStyle(color: TM.cyan, fontSize: 12),
                ),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: SingleChildScrollView(
                  reverse: true,
                  child: SelectableText(
                    lines.isEmpty ? tr(ctx, 'Nothing received yet.', 'لم يصل شيء بعد.') : lines.join('\n'),
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                  ),
                ),
              ),
            ]),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr(ctx, 'Close', 'إغلاق')))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = AppState.I.bt;
    return Column(children: [
      ValueListenableBuilder<String?>(
        valueListenable: b.lastError,
        builder: (_, e, __) => (e == null || connected)
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(top: 10),
                child: SelectableText(e, textAlign: TextAlign.center, style: const TextStyle(color: TM.hot, fontSize: 12)),
              ),
      ),
      if (connected)
        ListenableBuilder(
          listenable: Listenable.merge([b.protocol, b.goodPackets, b.badPackets]),
          builder: (_, __) => Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(children: [
              Text(
                b.goodPackets.value == 0
                    ? tr(context,
                        'Connected. Waiting for data: press TRIG on the sensor to measure a point, or switch Live Scan on in its menu.',
                        'متصل. بانتظار البيانات: اضغط TRIG في الحساس لقياس نقطة، أو فعّل Live Scan من قائمته.')
                    : '${tr(context, 'Protocol', 'البروتوكول')} ${b.protocol.value} • ${b.goodPackets.value} ${tr(context, 'packets', 'رزمة')}'
                        '${b.badPackets.value == 0 ? '' : ' • ${b.badPackets.value} ${tr(context, 'rejected', 'مرفوضة')}'}',
                textAlign: TextAlign.center,
                style: TextStyle(color: b.goodPackets.value == 0 ? TM.gold : TM.grey, fontSize: 12),
              ),
              TextButton(onPressed: () => _monitor(context), child: Text(tr(context, 'Show received data', 'عرض البيانات الواردة'))),
            ]),
          ),
        ),
    ]);
  }
}

class _Tile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Tile(this.icon, this.label, this.onTap);
  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Column(children: [
              Icon(icon, size: 34, color: TM.gold),
              const SizedBox(height: 8),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
}
