import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// 1 公尺處的參考訊號強度 (dBm)。一般手機／耳機大約落在 -55 到 -65。
const double defaultMeasuredPower = -59;

/// 環境衰減係數：空曠處約 2，室內有牆和人約 2.5～3.5。
const double defaultPathLossExponent = 2.5;

/// 用「對數距離路徑損耗」公式，由 RSSI 估算距離（公尺）。
///
/// 如果裝置有廣播 TX Power（0 公尺發射功率），就用它推算 1 公尺參考值
/// （大約再減 41 dB）；否則用預設值。結果只是估計，誤差常有好幾公尺。
double estimateDistance(
  double rssi, {
  int? txPowerLevel,
  double pathLossExponent = defaultPathLossExponent,
}) {
  final measuredPower =
      txPowerLevel != null ? txPowerLevel - 41.0 : defaultMeasuredPower;
  final d = math.pow(10, (measuredPower - rssi) / (10 * pathLossExponent));
  return d.toDouble().clamp(0.1, 100.0);
}

String formatMeters(double m) =>
    m < 10 ? '${m.toStringAsFixed(1)} 公尺' : '${m.round()} 公尺';

enum Proximity {
  immediate('非常近', Colors.redAccent),
  near('近', Colors.orangeAccent),
  medium('中等', Colors.amber),
  far('遠', Colors.lightBlueAccent);

  const Proximity(this.label, this.color);
  final String label;
  final Color color;
}

Proximity proximityFor(double meters) {
  if (meters < 1) return Proximity.immediate;
  if (meters < 3) return Proximity.near;
  if (meters < 8) return Proximity.medium;
  return Proximity.far;
}

/// RSSI 跳動很大，這裡用「最近幾筆的中位數 + 指數平滑」讓數字穩定一點。
class RssiSmoother {
  RssiSmoother({this.window = 7, this.alpha = 0.3});

  final int window;
  final double alpha;
  final List<int> _recent = [];
  double? _value;

  double get value => _value ?? -100;

  void add(int rssi) {
    _recent.add(rssi);
    if (_recent.length > window) _recent.removeAt(0);
    final sorted = [..._recent]..sort();
    final median = sorted[sorted.length ~/ 2].toDouble();
    _value = _value == null ? median : _value! + alpha * (median - _value!);
  }
}

/// 常見的藍牙製造商代碼，讓沒有名稱的裝置也能大概看出是什麼品牌。
const Map<int, String> knownManufacturers = {
  0x004C: 'Apple',
  0x0006: 'Microsoft',
  0x0075: 'Samsung',
  0x00E0: 'Google',
  0x0157: 'Huami / Amazfit',
  0x038F: 'Xiaomi',
  0x027D: 'Huawei',
  0x0087: 'Garmin',
  0x012D: 'Sony',
  0x0059: 'Nordic',
  0x000F: 'Broadcom',
  0x0171: 'Amazon',
  0x02E5: 'Espressif',
};
