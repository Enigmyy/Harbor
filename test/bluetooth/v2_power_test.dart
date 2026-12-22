import 'package:flutter_test/flutter_test.dart';
import 'package:harbor/bluetooth/v2_power.dart';

void main() {
  test('decodes the power states a 2.0 station reports', () {
    expect(
      [0x01, 0x09, 0x0B].map(V2Power.fromReading),
      everyElement(V2Power.on),
    );
    expect(V2Power.fromReading(0x02), V2Power.standby);
    expect(V2Power.fromReading(0x00), V2Power.sleep);
    expect(V2Power.fromReading(0x05), isNull);
    expect(V2Power.fromReading(null), isNull);
  });
}
