import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/i18n.dart';
import '../../services/app_state.dart';
import '../../services/storage/scan_store.dart';
import '../../widgets/tech_background.dart';

class FileManagerScreen extends StatefulWidget {
  const FileManagerScreen({super.key});
  @override
  State<FileManagerScreen> createState() => _FileManagerScreenState();
}

class _FileManagerScreenState extends State<FileManagerScreen> {
  final store = ScanStore.I;
  final s = AppState.I;
  String q = '';
  late Future<List<ScanEntry>> fut = store.list();

  void _refresh() => setState(() => fut = store.list(q: q));
  void _snack(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  String _two(int n) => n.toString().padLeft(2, '0');

  Future<String?> _askName(String title, String initial) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr(ctx, 'Cancel', 'إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text(tr(ctx, 'OK', 'موافق'))),
        ],
      ),
    );
  }

  Future<bool> _confirmDelete(ScanEntry e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, 'Delete scan?', 'حذف المسح؟')),
        content: Text(e.name),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr(ctx, 'Cancel', 'إلغاء'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: TM.hot),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr(ctx, 'Delete', 'حذف')),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _save() async {
    if (!s.grid.hasData) {
      _snack(tr(context, 'Nothing to save yet', 'لا توجد بيانات للحفظ'));
      return;
    }
    final name = await _askName(tr(context, 'Save current scan', 'حفظ المسح الحالي'), await store.nextName());
    if (name == null || name.isEmpty) return;
    await store.save(name, s.grid);
    _refresh();
  }

  Future<void> _import() async {
    try {
      final res = await FilePicker.platform.pickFiles(type: FileType.any);
      final path = res?.files.single.path;
      if (path == null) return;
      final raw = await ScanStore.readMatrixFile(path);
      final m = raw; // NaN cells stay "not measured"
      s.grid.loadMatrix(m);
      await store.save(p.basenameWithoutExtension(path), s.grid);
      _refresh();
      _snack(tr(context, 'Scan imported', 'تم استيراد المسح'));
    } catch (e) {
      _snack('Import failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _save,
        icon: const Icon(Icons.save),
        label: Text(tr(context, 'Save scan', 'حفظ المسح')),
      ),
      body: TechBackground(
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    onChanged: (v) {
                      q = v;
                      _refresh();
                    },
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: tr(context, 'Search scans…', 'ابحث في المسوحات…'),
                      filled: true,
                      fillColor: TM.navySurface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _import,
                  icon: const Icon(Icons.upload_file),
                  label: Text(tr(context, 'Import', 'استيراد')),
                ),
              ]),
            ),
            Expanded(
              child: FutureBuilder<List<ScanEntry>>(
                future: fut,
                builder: (_, snap) {
                  final list = snap.data ?? const <ScanEntry>[];
                  if (snap.connectionState == ConnectionState.waiting && list.isEmpty) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (list.isEmpty) {
                    return Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.folder_open, size: 72, color: TM.grey),
                        const SizedBox(height: 8),
                        Text(tr(context, 'No saved scans', 'لا توجد مسوحات محفوظة'), style: const TextStyle(color: TM.grey)),
                      ]),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
                    itemCount: list.length,
                    itemBuilder: (_, i) => _card(list[i]),
                  );
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _card(ScanEntry e) {
    final d = e.created;
    return Dismissible(
      key: ValueKey(e.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => _confirmDelete(e),
      onDismissed: (_) async {
        await store.delete(e);
        _refresh();
      },
      background: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(color: TM.hot, borderRadius: BorderRadius.circular(16)),
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 4),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () async {
            await store.load(e, s.grid);
            s.tab.value = 2;
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.insert_drive_file, color: TM.cyan),
                const SizedBox(width: 8),
                Expanded(child: Text('${e.name}.json', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
              ]),
              const SizedBox(height: 4),
              Text(
                '${d.year}-${_two(d.month)}-${_two(d.day)}  ${_two(d.hour)}:${_two(d.minute)}'
                '   •   ${e.rows}×${e.cols}   •   ${e.spacingCm} cm',
                style: const TextStyle(color: TM.grey, fontSize: 12),
              ),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                IconButton(
                  tooltip: tr(context, 'Rename', 'إعادة تسمية'),
                  icon: const Icon(Icons.edit, size: 20),
                  onPressed: () async {
                    final n = await _askName(tr(context, 'Rename', 'إعادة تسمية'), e.name);
                    if (n != null && n.isNotEmpty) {
                      await store.rename(e, n);
                      _refresh();
                    }
                  },
                ),
                IconButton(
                  tooltip: tr(context, 'Export to CSV', 'تصدير CSV'),
                  icon: const Icon(Icons.table_view, size: 20),
                  onPressed: () async {
                    final out = await store.exportCsv(e);
                    _snack('${tr(context, 'Saved', 'تم الحفظ')}: ${p.basename(out)}');
                  },
                ),
                IconButton(
                  tooltip: tr(context, 'Share', 'مشاركة'),
                  icon: const Icon(Icons.share, size: 20),
                  onPressed: () async {
                    final out = await store.exportCsv(e);
                    await Share.shareXFiles([XFile(out), XFile(e.path)], text: e.name);
                  },
                ),
                IconButton(
                  tooltip: tr(context, 'Delete', 'حذف'),
                  icon: const Icon(Icons.delete, size: 20, color: TM.hot),
                  onPressed: () async {
                    if (await _confirmDelete(e)) {
                      await store.delete(e);
                      _refresh();
                    }
                  },
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
