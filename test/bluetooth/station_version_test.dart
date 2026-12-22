import 'package:flutter_test/flutter_test.dart';
import 'package:harbor/bluetooth/station_version.dart';

void main() {
  test('tells base station versions apart by advertised name', () {
    expect(StationVersion.fromName('LHB-D20A32D4'), StationVersion.v2);
    expect(StationVersion.fromName('HTC BS 3A1B2C'), StationVersion.v1);
    expect(StationVersion.fromName('Pixel Buds'), isNull);
    expect(StationVersion.fromName(null), isNull);
  });
}
