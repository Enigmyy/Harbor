import 'dart:typed_data';

import 'package:harbor/bluetooth/ble_log.dart';
import 'package:harbor/bluetooth/connection.dart';
import 'package:universal_ble/universal_ble.dart';

const v1PowerCharacteristic = '0000cb01-0000-1000-8000-00805f9b34fb';

/// A 1.0 can be switched between these but can't tell you which one it's in.
enum V1Power {
  on('On'),
  sleep('Sleep');

  const V1Power(this.label);

  final String label;
}

/// Whether [id] could be the 8-hex-digit ID printed on the back of the station called [name].
///
/// The advertised name ends in the ID's last 4 digits, so this catches typos and mixed-up stations.
bool v1IdMatches(String name, String id) =>
    RegExp(r'^[0-9a-fA-F]{8}$').hasMatch(id) &&
    name.toUpperCase().endsWith(id.substring(4).toUpperCase());

/// The 20-byte packets for [power], in send order.
List<Uint8List> v1Commands(V1Power power, String id) => switch (power) {
  // 0x00 = stay on, no timeout
  V1Power.on => [_packet(0x00, id)],
  // There's no off command. 0x01 turns power management back on (a station told to run forever
  // won't listen to 0x02 without it), then 0x02 sets a 1s timeout and lets it run out.
  V1Power.sleep => [_packet(0x01, id), _packet(0x02, id, timeoutSeconds: 1)],
};

Uint8List _packet(int command, String id, {int timeoutSeconds = 0}) =>
    (ByteData(20)
          ..setUint8(0, 0x12)
          ..setUint8(1, command)
          ..setUint16(2, timeoutSeconds)
          ..setUint32(4, int.parse(id, radix: 16), Endian.little))
        .buffer
        .asUint8List();

/// [id] is the ID printed on the station, not the Bluetooth [deviceId].
Future<void> writeV1Power(String deviceId, String id, V1Power power) =>
    withConnection(deviceId, (services) async {
      // The 1.0's service UUID isn't documented. Find it by the characteristic instead.
      final service = services.firstWhere(
        (service) => service.characteristics.any(
          (c) => BleUuidParser.compareStrings(c.uuid, v1PowerCharacteristic),
        ),
        orElse: () => throw UniversalBleException(
          code: UniversalBleErrorCode.characteristicNotFound,
          message: 'No Base Station 1.0 power characteristic',
        ),
      );
      for (final packet in v1Commands(power, id)) {
        bleLog.add('$deviceId write ${hex(packet)} (${power.label})');
        await UniversalBle.write(
          deviceId,
          service.uuid,
          v1PowerCharacteristic,
          packet,
        );
      }
    });
