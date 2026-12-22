import 'package:flutter_test/flutter_test.dart';
import 'package:harbor/bluetooth/v1_power.dart';

void main() {
  test('wakes a station to run with no timeout', () {
    expect(v1Commands(V1Power.on, '12AB34CD'), [
      [0x12, 0x00, 0x00, 0x00, 0xCD, 0x34, 0xAB, 0x12, ...List.filled(12, 0)],
    ]);
  });

  test('turns power management on, then sleeps after one second', () {
    expect(v1Commands(V1Power.sleep, '12ab34cd'), [
      [0x12, 0x01, 0x00, 0x00, 0xCD, 0x34, 0xAB, 0x12, ...List.filled(12, 0)],
      [0x12, 0x02, 0x00, 0x01, 0xCD, 0x34, 0xAB, 0x12, ...List.filled(12, 0)],
    ]);
  });

  test('accepts an ID only when the station name ends with it', () {
    expect(v1IdMatches('HTC BS 3A34CD', '12AB34CD'), isTrue);
    expect(v1IdMatches('HTC BS 3A34CD', '12ab34cd'), isTrue);
    expect(v1IdMatches('HTC BS 3A34CD', '12AB34CE'), isFalse);
    expect(v1IdMatches('HTC BS 3A34CD', '34CD'), isFalse);
    expect(v1IdMatches('HTC BS 3A34CD', '12AB34XD'), isFalse);
  });
}
