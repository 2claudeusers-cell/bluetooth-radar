import 'package:ble_nearby/distance.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('1 公尺參考強度時估計約 1 公尺', () {
    expect(estimateDistance(-59), closeTo(1.0, 0.01));
  });

  test('訊號越弱，距離越遠', () {
    expect(estimateDistance(-80), greaterThan(estimateDistance(-60)));
  });

  test('距離分級', () {
    expect(proximityFor(0.5), Proximity.immediate);
    expect(proximityFor(2), Proximity.near);
    expect(proximityFor(5), Proximity.medium);
    expect(proximityFor(12), Proximity.far);
  });

  test('平滑器會壓掉單筆突波', () {
    final s = RssiSmoother();
    for (var i = 0; i < 6; i++) {
      s.add(-70);
    }
    s.add(-30);
    expect(s.value, closeTo(-70, 0.5));
  });
}
