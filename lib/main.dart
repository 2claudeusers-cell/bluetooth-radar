import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:material_ui/material_ui.dart';

import 'distance.dart';

void main() {
  runApp(const BleNearbyApp());
}

class BleNearbyApp extends StatelessWidget {
  const BleNearbyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '藍牙雷達',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.dark,
        ),
      ),
      home: const ScannerPage(),
    );
  }
}

/// 一台被偵測到的裝置，以及它最近的訊號紀錄。
class NearbyDevice {
  NearbyDevice(this.id);

  final String id;
  String name = '';
  bool connectable = false;
  int? txPowerLevel;
  int? manufacturerId;
  final RssiSmoother smoother = RssiSmoother();
  DateTime lastSeen = DateTime.now();

  double get rssi => smoother.value;
  double get meters => estimateDistance(rssi, txPowerLevel: txPowerLevel);
  Proximity get proximity => proximityFor(meters);

  String get displayName {
    if (name.isNotEmpty) return name;
    final brand = manufacturerId == null ? null : knownManufacturers[manufacturerId];
    return brand == null ? '未命名裝置' : '未命名裝置（$brand）';
  }
}

class ScannerPage extends StatefulWidget {
  const ScannerPage({super.key});

  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<ScannerPage> {
  /// 超過這段時間沒收到訊號，就從清單移除。
  static const _forgetAfter = Duration(seconds: 15);

  final Map<String, NearbyDevice> _devices = {};
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<BluetoothAdapterState>? _adapterSub;
  StreamSubscription<bool>? _isScanningSub;
  Timer? _tick;

  BluetoothAdapterState _adapter = BluetoothAdapterState.unknown;
  bool _scanning = false;
  bool _showRadar = true;
  bool _hideUnnamed = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _adapterSub = FlutterBluePlus.adapterState.listen((s) {
      setState(() => _adapter = s);
      if (s == BluetoothAdapterState.on && !_scanning) _startScan();
    });
    _isScanningSub = FlutterBluePlus.isScanning.listen((v) {
      if (mounted) setState(() => _scanning = v);
    });
    _scanSub = FlutterBluePlus.onScanResults.listen(_onResults);
    // 每秒更新一次畫面並清掉太久沒出現的裝置
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      final now = DateTime.now();
      _devices.removeWhere((_, d) => now.difference(d.lastSeen) > _forgetAfter);
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _scanSub?.cancel();
    _adapterSub?.cancel();
    _isScanningSub?.cancel();
    FlutterBluePlus.stopScan();
    super.dispose();
  }

  void _onResults(List<ScanResult> results) {
    for (final r in results) {
      final id = r.device.remoteId.str;
      final d = _devices.putIfAbsent(id, () => NearbyDevice(id));
      final adv = r.advertisementData;
      final name = adv.advName.isNotEmpty ? adv.advName : r.device.platformName;
      if (name.isNotEmpty) d.name = name;
      d.connectable = adv.connectable;
      d.txPowerLevel = adv.txPowerLevel ?? d.txPowerLevel;
      if (adv.manufacturerData.isNotEmpty) {
        d.manufacturerId = adv.manufacturerData.keys.first;
      }
      d.smoother.add(r.rssi);
      d.lastSeen = r.timeStamp;
    }
  }

  Future<void> _startScan() async {
    setState(() => _error = null);
    try {
      await FlutterBluePlus.startScan(
        continuousUpdates: true, // 同一台裝置持續回報訊號強度
        androidScanMode: AndroidScanMode.lowLatency,
        androidCheckLocationServices: false,
      );
    } catch (e) {
      setState(() => _error = '無法開始掃描：$e');
    }
  }

  Future<void> _stopScan() => FlutterBluePlus.stopScan();

  List<NearbyDevice> get _sorted {
    final list = _devices.values
        .where((d) => !_hideUnnamed || d.name.isNotEmpty)
        .toList()
      ..sort((a, b) => b.rssi.compareTo(a.rssi));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final devices = _sorted;
    return Scaffold(
      appBar: AppBar(
        title: const Text('藍牙雷達'),
        actions: [
          IconButton(
            tooltip: _hideUnnamed ? '顯示全部裝置' : '只顯示有名稱的裝置',
            icon: Icon(_hideUnnamed ? Icons.filter_alt : Icons.filter_alt_off),
            onPressed: () => setState(() => _hideUnnamed = !_hideUnnamed),
          ),
          IconButton(
            tooltip: _showRadar ? '隱藏雷達' : '顯示雷達',
            icon: Icon(_showRadar ? Icons.radar : Icons.list),
            onPressed: () => setState(() => _showRadar = !_showRadar),
          ),
        ],
      ),
      body: _adapter != BluetoothAdapterState.on
          ? _BluetoothOff(state: _adapter)
          : Column(
              children: [
                if (_error != null)
                  MaterialBanner(
                    content: Text(_error!),
                    actions: [TextButton(onPressed: _startScan, child: const Text('重試'))],
                  ),
                _StatusBar(count: devices.length, scanning: _scanning),
                if (_showRadar)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: CustomPaint(
                        painter: RadarPainter(
                          devices: devices,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: devices.isEmpty
                      ? const Center(child: Text('正在尋找附近的藍牙裝置…'))
                      : ListView.builder(
                          itemCount: devices.length,
                          itemBuilder: (_, i) => _DeviceTile(device: devices[i]),
                        ),
                ),
              ],
            ),
      floatingActionButton: _adapter == BluetoothAdapterState.on
          ? FloatingActionButton.extended(
              onPressed: _scanning ? _stopScan : _startScan,
              icon: Icon(_scanning ? Icons.stop : Icons.play_arrow),
              label: Text(_scanning ? '停止掃描' : '開始掃描'),
            )
          : null,
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.count, required this.scanning});
  final int count;
  final bool scanning;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          if (scanning)
            const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
          else
            const Icon(Icons.pause_circle_outline, size: 16),
          const SizedBox(width: 8),
          Text(scanning ? '掃描中，附近共 $count 台裝置' : '已暫停，附近共 $count 台裝置'),
        ],
      ),
    );
  }
}

class _BluetoothOff extends StatelessWidget {
  const _BluetoothOff({required this.state});
  final BluetoothAdapterState state;

  @override
  Widget build(BuildContext context) {
    final unsupported = state == BluetoothAdapterState.unavailable;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.bluetooth_disabled, size: 72),
            const SizedBox(height: 16),
            Text(
              unsupported
                  ? '這支手機不支援藍牙低功耗 (BLE)。'
                  : state == BluetoothAdapterState.unauthorized
                      ? '請允許「附近的裝置」權限，才能掃描藍牙。'
                      : '藍牙目前是關閉的。',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            if (!unsupported)
              FilledButton.icon(
                icon: const Icon(Icons.bluetooth),
                label: const Text('開啟藍牙'),
                onPressed: () async {
                  try {
                    await FlutterBluePlus.turnOn();
                  } catch (_) {}
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({required this.device});
  final NearbyDevice device;

  @override
  Widget build(BuildContext context) {
    final p = device.proximity;
    final secs = DateTime.now().difference(device.lastSeen).inSeconds;
    // RSSI 大約落在 -100（很弱）到 -30（很強）
    final strength = ((device.rssi + 100) / 70).clamp(0.0, 1.0);
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: p.color.withValues(alpha: 0.25),
        child: Icon(Icons.bluetooth, color: p.color),
      ),
      title: Text(device.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${device.id}${secs > 2 ? '　· $secs 秒前' : ''}',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 4),
          LinearProgressIndicator(value: strength, color: p.color, minHeight: 4),
        ],
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(p.label, style: TextStyle(color: p.color, fontWeight: FontWeight.bold)),
          Text('約 ${formatMeters(device.meters)}'),
          Text('${device.rssi.round()} dBm', style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

/// 雷達畫面：越靠近中心代表越近。
/// 藍牙訊號只能估距離、無法知道方向，所以每台裝置的角度只是固定排列，不代表真實方位。
class RadarPainter extends CustomPainter {
  RadarPainter({required this.devices, required this.color});

  final List<NearbyDevice> devices;
  final Color color;

  static const double maxMeters = 15;
  static const List<double> rings = [1, 3, 8, 15];

  double _radiusFor(double meters, double r) {
    // 用平方根壓縮，讓近距離看得比較清楚
    return r * math.sqrt((meters / maxMeters).clamp(0.0, 1.0));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 4;

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..color = color.withValues(alpha: 0.35);
    for (final m in rings) {
      final rr = _radiusFor(m, r);
      canvas.drawCircle(c, rr, ringPaint);
      final tp = TextPainter(
        text: TextSpan(text: '${m.toInt()}m', style: TextStyle(color: color, fontSize: 10)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c + Offset(4, -rr - 1));
    }
    canvas.drawCircle(c, 6, Paint()..color = color);

    for (final d in devices) {
      // 用裝置 ID 決定一個固定角度，讓同一台裝置不會在畫面上亂跳
      final angle = (d.id.hashCode % 360) * math.pi / 180;
      final rr = _radiusFor(d.meters, r);
      final pos = c + Offset(math.cos(angle) * rr, math.sin(angle) * rr);
      canvas.drawCircle(pos, 7, Paint()..color = d.proximity.color);
      if (d.name.isNotEmpty) {
        final tp = TextPainter(
          text: TextSpan(text: d.name, style: const TextStyle(color: Colors.white, fontSize: 10)),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: 90);
        tp.paint(canvas, pos + const Offset(9, -6));
      }
    }
  }

  @override
  bool shouldRepaint(covariant RadarPainter old) => true;
}
