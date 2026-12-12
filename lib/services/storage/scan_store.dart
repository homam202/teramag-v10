import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import '../../features/analysis_3d/grid_processor.dart';

class ScanEntry {
  final int id;
  final String name, path;
  final DateTime created;
  final int rows, cols, spacingCm;
  ScanEntry(this.id, this.name, this.path, this.created, this.rows, this.cols, this.spacingCm);
}

/// SQLite index (table `scans`) + one JSON file per scan.
class ScanStore {
  ScanStore._();
  static final ScanStore I = ScanStore._();
  Database? _db;

  Future<Database> get db async => _db ??= await openDatabase(
        p.join(await getDatabasesPath(), 'terramag.db'),
        version: 1,
        onCreate: (d, _) => d.execute(
            'CREATE TABLE scans(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, path TEXT, '
            'created_at TEXT, rows INTEGER, cols INTEGER, spacing_cm INTEGER)'),
      );

  Future<Directory> _dir(String sub) async {
    final d = Directory(p.join((await getApplicationDocumentsDirectory()).path, sub));
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  String _safe(String n) => n.replaceAll(RegExp(r'[^A-Za-z0-9_\-\u0600-\u06FF]'), '_');

  Future<String> nextName() async {
    final n = Sqflite.firstIntValue(await (await db).rawQuery('SELECT COUNT(*) FROM scans')) ?? 0;
    return 'Scan_${(n + 1).toString().padLeft(2, '0')}_Target';
  }

  Future<int> save(String name, GridProcessor g) async {
    var path = p.join((await _dir('scans')).path, '${_safe(name)}.json');
    if (await File(path).exists()) {
      path = p.join((await _dir('scans')).path,
          '${_safe(name)}_${DateTime.now().millisecondsSinceEpoch}.json');
    }
    await File(path).writeAsString(jsonEncode(g.toJson(name)));
    return (await db).insert('scans', {
      'name': name,
      'path': path,
      'created_at': DateTime.now().toIso8601String(),
      'rows': g.rows,
      'cols': g.cols,
      'spacing_cm': g.spacingCm,
    });
  }

  Future<List<ScanEntry>> list({String q = ''}) async {
    final rows = await (await db).query('scans',
        where: q.isEmpty ? null : 'name LIKE ?',
        whereArgs: q.isEmpty ? null : ['%$q%'],
        orderBy: 'id DESC');
    return [
      for (final r in rows)
        ScanEntry(r['id'] as int, r['name'] as String, r['path'] as String,
            DateTime.parse(r['created_at'] as String), r['rows'] as int, r['cols'] as int,
            r['spacing_cm'] as int)
    ];
  }

  Future<void> rename(ScanEntry e, String newName) async {
    final newPath = p.join(p.dirname(e.path), '${_safe(newName)}.json');
    var path = e.path;
    if (await File(e.path).exists() && !await File(newPath).exists()) {
      await File(e.path).rename(newPath);
      path = newPath;
    }
    await (await db).update('scans', {'name': newName, 'path': path},
        where: 'id = ?', whereArgs: [e.id]);
  }

  Future<void> delete(ScanEntry e) async {
    final f = File(e.path);
    if (await f.exists()) await f.delete();
    await (await db).delete('scans', where: 'id = ?', whereArgs: [e.id]);
  }

  Future<void> load(ScanEntry e, GridProcessor g) async {
    final j = jsonDecode(await File(e.path).readAsString()) as Map<String, dynamic>;
    final m = [
      for (final r in j['matrix'] as List)
        [for (final v in r as List) v == null ? double.nan : (v as num).toDouble()]
    ];
    g.snake = j['snake'] as bool? ?? g.snake;
    g.startRight = j['start_right'] as bool? ?? g.startRight;
    g.loadMatrix(m, spacing: j['spacing_cm'] as int?);
  }

  /// CSV: one matrix row per line, empty field = not measured.
  Future<String> exportCsv(ScanEntry e) async {
    final g = GridProcessor(rows: 1, cols: 1);
    await load(e, g);
    final sb = StringBuffer('# TerraMag spacing_cm=${g.spacingCm} rows=${g.rows} cols=${g.cols}\n');
    for (final r in g.matrix) {
      sb.writeln(r.map((v) => v.isNaN ? '' : v.toStringAsFixed(1)).join(','));
    }
    final out = p.join((await _dir('exports')).path, '${_safe(e.name)}.csv');
    await File(out).writeAsString(sb.toString());
    return out;
  }

  /// Matrix CSV (one grid row per line, empty field = not measured) or "x,y,value" triples.
  static List<List<double>> parseCsv(String text) {
    final rows = <List<double>>[];
    for (final line in const LineSplitter().convert(text)) {
      final t = line.trim();
      if (t.isEmpty || t.startsWith('#')) continue;
      rows.add(t.split(RegExp(r'[,;\t]')).map((s) => double.tryParse(s.trim()) ?? double.nan).toList());
    }
    if (rows.isEmpty) throw const FormatException('Empty CSV');

    // x,y,value triples: integer indices whose extent matches the number of lines
    if (rows.length >= 4 && rows.every((r) => r.length == 3 && !r[0].isNaN && !r[1].isNaN)) {
      final ints = rows.every((r) => r[0] == r[0].roundToDouble() && r[1] == r[1].roundToDouble() && r[0] >= 0 && r[1] >= 0);
      if (ints) {
        final w = rows.map((r) => r[0].toInt()).reduce((a, b) => a > b ? a : b) + 1;
        final h = rows.map((r) => r[1].toInt()).reduce((a, b) => a > b ? a : b) + 1;
        if (w * h == rows.length) {
          final g = List.generate(h, (_) => List.filled(w, double.nan));
          for (final r in rows) {
            g[r[1].toInt()][r[0].toInt()] = r[2];
          }
          return g;
        }
      }
    }
    final w = rows.map((r) => r.length).reduce((a, b) => a > b ? a : b);
    return [for (final r in rows) [...r, ...List.filled(w - r.length, double.nan)]];
  }

  /// Reads a scan file: our JSON format, or CSV.
  static Future<List<List<double>>> readMatrixFile(String path) async {
    final text = await File(path).readAsString();
    if (path.toLowerCase().endsWith('.json')) {
      final j = jsonDecode(text) as Map<String, dynamic>;
      return [
        for (final r in j['matrix'] as List)
          [for (final v in r as List) v == null ? double.nan : (v as num).toDouble()]
      ];
    }
    return parseCsv(text);
  }
}
