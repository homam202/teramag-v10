import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// One live reading. [value] is the field difference in nT (V2) or a 0..1023 count (legacy).
class SensorSample {
  final double value;
  final double? db; // total-field gradient in nT (V2 only)
  final DateTime t;
  SensorSample(this.value, this.t, {this.db});
}

/// One measured grid point, sent by the device when TRIG is pressed (protocol V2, "TM").
class PointPacket {
  final int id;
  final double v; // measured value, nT
  final double db; // total-field gradient, nT (less sensitive to tilt)
  final int quality; // 0..100
  final double tiltDeg; // largest tilt during the measurement
  final double sdNt; // noise of the 20 raw samples, nT
  final int flags; // 1 = warm-up, 2 = rotation calibration valid, 4 = noise measured
  const PointPacket(this.id, this.v, this.db, this.quality, this.tiltDeg, this.sdNt, this.flags);
  bool get warmUp => flags & 1 != 0;
  bool get calibrated => flags & 2 != 0;
}

enum BtStatus { disconnected, connecting, connected, reconnecting }

class BtDevice {
  final String name, address;
  final int? rssi;
  final bool bonded;
  const BtDevice(this.name, this.address, {this.rssi, this.bonded = false});
  bool get isTerraMag => name.toLowerCase().contains('terramag');
}

/// Bluetooth CLASSIC (SPP) link to the TerraMag sensor, through the native bridge in MainActivity.
///
/// Device protocol (firmware v8):
///  - LEGACY: one integer per line, "512\r\n" (= 512 + 10 * microtesla, clamped to 0..1023).
///  - V2: "$BODY*CS\r\n", CS = XOR of the BODY characters in 2 hex digits.
///      TL,<v nT>,<dB nT>                                        live reading
///      TM,<id>,<v nT>,<dB nT>,<quality %>,<tilt x10 deg>,<sd nT>,<flags>   one measured point
///    The app must answer a TM packet with "ACK,<id>\n" (within 1.5 s, otherwise the device resends
///    and finally shows "NO ACK"), or with "REDO\n" to ask for the last point to be measured again.
class BtService {
  static const _method = MethodChannel('terramag/bt');
  static const _events = EventChannel('terramag/bt_events');
  static const int _maxRetries = 5;

  final _samples = StreamController<SensorSample>.broadcast();
  final _points = StreamController<PointPacket>.broadcast();
  final _status = StreamController<BtStatus>.broadcast();
  Stream<SensorSample> get samples => _samples.stream;
  Stream<PointPacket> get points => _points.stream;
  Stream<BtStatus> get status => _status.stream;

  BtStatus current = BtStatus.disconnected;
  final ValueNotifier<List<BtDevice>> devices = ValueNotifier<List<BtDevice>>(const []);
  final ValueNotifier<bool> scanning = ValueNotifier<bool>(false);
  final ValueNotifier<String?> lastError = ValueNotifier<String?>(null);
  final ValueNotifier<String> protocol = ValueNotifier<String>(''); // '', 'LEGACY' or 'V2'
  final ValueNotifier<List<String>> rawLines = ValueNotifier<List<String>>(const []);
  final ValueNotifier<int> goodPackets = ValueNotifier<int>(0);
  final ValueNotifier<int> badPackets = ValueNotifier<int>(0);
  DateTime? lastSampleAt;
  String? connectedName;
  String? lastName;

  /// V2 values are nT relative to the device's own zero.
  bool get ntMode => protocol.value == 'V2';

  BtDevice? _device;
  List<BtDevice> _bonded = const [];
  final Map<String, BtDevice> _found = {};
  Timer? _retryTimer;
  String _buffer = '';
  bool _wantConnected = false;
  bool _opening = false;
  int _retry = 0;

  BtService() {
    _events.receiveBroadcastStream().listen(_onEvent, onError: (_) {});
  }

  void _emit(BtStatus s) {
    current = s;
    _status.add(s);
  }

  // ---- paired + nearby devices ----------------------------------------------
  void _publish() {
    final list = <BtDevice>[..._bonded];
    for (final d in _found.values) {
      if (!list.any((x) => x.address == d.address)) list.add(d);
    }
    list.sort((a, b) {
      if (a.isTerraMag != b.isTerraMag) return a.isTerraMag ? -1 : 1;
      if (a.bonded != b.bonded) return a.bonded ? -1 : 1;
      return a.name.compareTo(b.name);
    });
    devices.value = list;
  }

  /// Lists the paired devices and (optionally) searches for new ones.
  Future<void> refreshDevices({bool discover = true}) async {
    lastError.value = null;
    try {
      final granted = await _method.invokeMethod<bool>('requestPermissions') ?? false;
      if (!granted) {
        lastError.value =
            'Bluetooth permission was denied. Allow "Nearby devices" (and Location on Android 11 or older) for TerraMag in the phone settings.';
      }
      final enabled = await _method.invokeMethod<bool>('isEnabled') ?? false;
      if (!enabled) {
        lastError.value = 'Bluetooth is off. Turn it on, then search again.';
        return;
      }
      final list = await _method.invokeMethod<List<dynamic>>('bonded') ?? const [];
      _bonded = [
        for (final m in list)
          BtDevice(((m as Map)['name'] ?? '') as String, m['address'] as String, bonded: true)
      ];
      _publish();
      if (discover && granted) {
        _found.clear();
        scanning.value = true;
        await _method.invokeMethod('startDiscovery');
      }
    } catch (e) {
      scanning.value = false;
      lastError.value = _explain(e);
    }
  }

  // ---- native events ----------------------------------------------------------
  void _onEvent(dynamic ev) {
    if (ev is! Map) return;
    switch (ev['t']) {
      case 'found':
        final addr = ev['address'] as String?;
        if (addr == null) return;
        _found[addr] = BtDevice((ev['name'] ?? '') as String, addr, rssi: ev['rssi'] as int?);
        _publish();
        break;
      case 'scanDone':
        scanning.value = false;
        break;
      case 'data':
        final b = ev['b'];
        if (b is Uint8List) _onBytes(b);
        break;
      case 'closed':
        // the link dropped (a user-requested disconnect clears _wantConnected first)
        if (_wantConnected && current == BtStatus.connected) {
          _retry = 0;
          _failed();
        }
        break;
    }
  }

  // ---- connect / auto-reconnect --------------------------------------------------
  Future<void> connect(BtDevice d) async {
    _retryTimer?.cancel();
    _retry = 0;
    _wantConnected = true;
    _device = d;
    connectedName = d.name.isEmpty ? d.address : d.name;
    lastName = connectedName;
    await _saveLast(d.address, connectedName!);
    await _open(userInitiated: true);
  }

  Future<void> autoConnectLast() async {
    if (current == BtStatus.connected || current == BtStatus.connecting) return;
    final info = await lastDevice();
    if (info == null) return;
    lastName = info['name'];
    _retryTimer?.cancel();
    _retry = 0;
    _wantConnected = true;
    _device = BtDevice(info['name'] ?? '', info['address']!, bonded: true);
    connectedName = info['name'];
    await _open(userInitiated: false);
  }

  Future<void> _open({required bool userInitiated}) async {
    if (_opening) return;
    final d = _device;
    if (d == null) return;
    _opening = true;
    try {
      _emit(BtStatus.connecting);
      final granted = await _method.invokeMethod<bool>('requestPermissions') ?? false;
      if (!granted) throw PlatformException(code: 'permission', message: 'permission');
      if (userInitiated) {
        try {
          await _method.invokeMethod('stopDiscovery');
        } catch (_) {}
        scanning.value = false;
      }
      await _method.invokeMethod('connect', {'address': d.address}).timeout(const Duration(seconds: 25));
      _buffer = '';
      _retry = 0;
      lastError.value = null;
      _emit(BtStatus.connected);
    } catch (e) {
      lastError.value = _explain(e);
      _failed();
    } finally {
      _opening = false;
    }
  }

  String _explain(Object e) {
    if (e is TimeoutException) {
      return 'The connection took too long. Check that the sensor is on, close to the phone, and not connected to another phone.';
    }
    if (e is PlatformException) {
      switch (e.code) {
        case 'permission':
          return 'Bluetooth permission denied. Allow "Nearby devices" for TerraMag in the phone settings.';
        case 'unsupported':
          return 'This phone has no Bluetooth.';
        case 'connect':
          return 'Could not open the serial port of the sensor. Make sure it is on, paired '
              '(phone Bluetooth settings, PIN 1234 or 0000 if asked), in range, and not connected to another phone. '
              '(${e.message ?? ''})';
      }
      return e.message ?? e.code;
    }
    final t = e.toString();
    return t.length > 300 ? t.substring(0, 300) : t;
  }

  void _failed() {
    if (!_wantConnected) return;
    if (_retry >= _maxRetries) {
      _wantConnected = false;
      _emit(BtStatus.disconnected);
      lastError.value =
          '${lastError.value ?? 'Connection failed.'}\n(Stopped after $_maxRetries attempts. Tap Auto-Reconnect or search again.)';
      return;
    }
    _emit(BtStatus.reconnecting);
    final delay = Duration(seconds: 2 << _retry.clamp(0, 4));
    _retry++;
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      if (_wantConnected) _open(userInitiated: false);
    });
  }

  Future<void> disconnect() async {
    _wantConnected = false;
    _retryTimer?.cancel();
    try {
      await _method.invokeMethod('disconnect');
    } catch (_) {}
    _emit(BtStatus.disconnected);
  }

  // ---- commands to the device -------------------------------------------------------
  Future<void> _write(String text) async {
    try {
      await _method.invokeMethod('write', {'bytes': Uint8List.fromList(utf8.encode(text))});
    } catch (_) {
      // a lost ACK is repeated by the device, so a failed write is not fatal
    }
  }

  void sendAck(int pointId) => _write('ACK,$pointId\n');
  void sendRedo() => _write('REDO\n');

  // ---- parsing ---------------------------------------------------------------------------
  void _onBytes(List<int> bytes) {
    _buffer += utf8.decode(bytes, allowMalformed: true);
    if (_buffer.length > 4000) _buffer = '';
    int nl;
    while ((nl = _buffer.indexOf('\n')) >= 0) {
      final line = _buffer.substring(0, nl).trim();
      _buffer = _buffer.substring(nl + 1);
      if (line.isNotEmpty) _parseLine(line);
    }
  }

  void _pushRaw(String line) {
    final l = [...rawLines.value, line];
    rawLines.value = l.length > 40 ? l.sublist(l.length - 40) : l;
  }

  void _setProtocol(String p) {
    if (protocol.value != p) protocol.value = p;
  }

  void _emitSample(double v, {double? db}) {
    final now = DateTime.now();
    lastSampleAt = now;
    _samples.add(SensorSample(v, now, db: db));
  }

  void _parseLine(String line) {
    _pushRaw(line);
    if (line.startsWith(r'$')) {
      _parseV2(line);
      return;
    }
    final v = double.tryParse(line);
    if (v != null && v.isFinite) {
      _setProtocol('LEGACY');
      goodPackets.value++;
      _emitSample(v);
      return;
    }
    badPackets.value++;
  }

  void _parseV2(String line) {
    final star = line.lastIndexOf('*');
    if (star < 2 || line.length < star + 3) {
      badPackets.value++;
      return;
    }
    final body = line.substring(1, star);
    final given = int.tryParse(line.substring(star + 1, star + 3), radix: 16);
    var cs = 0;
    for (final u in body.codeUnits) {
      cs ^= u;
    }
    if (given == null || given != cs) {
      badPackets.value++; // not acknowledged: the device resends the point
      return;
    }
    final f = body.split(',');
    try {
      if (f[0] == 'TL' && f.length >= 3) {
        _setProtocol('V2');
        goodPackets.value++;
        _emitSample(int.parse(f[1]).toDouble(), db: int.parse(f[2]).toDouble());
      } else if (f[0] == 'TM' && f.length >= 8) {
        _setProtocol('V2');
        goodPackets.value++;
        _points.add(PointPacket(int.parse(f[1]), int.parse(f[2]).toDouble(), int.parse(f[3]).toDouble(),
            int.parse(f[4]), int.parse(f[5]) / 10.0, int.parse(f[6]).toDouble(), int.parse(f[7])));
      } else {
        badPackets.value++;
      }
    } catch (_) {
      badPackets.value++;
    }
  }

  // ---- last device (JSON file) ----------------------------------------------------------------
  Future<File> _cfg() async => File('${(await getApplicationSupportDirectory()).path}/last_bt_device.json');

  Future<void> _saveLast(String address, String name) async {
    try {
      await (await _cfg()).writeAsString(jsonEncode({'address': address, 'name': name}));
    } catch (_) {}
  }

  Future<Map<String, String>?> lastDevice() async {
    try {
      final f = await _cfg();
      if (!await f.exists()) return null;
      final m = jsonDecode(await f.readAsString()) as Map;
      if (m['address'] == null) return null;
      return {'address': m['address'] as String, 'name': (m['name'] ?? m['address']) as String};
    } catch (_) {
      return null;
    }
  }
}
