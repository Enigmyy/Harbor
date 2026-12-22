import 'dart:typed_data';

import 'package:harbor/bluetooth/ble_log.dart';
import 'package:harbor/bluetooth/connection.dart';
import 'package:universal_ble/universal_ble.dart';

const v2PowerService = '00001523-1212-efde-1523-785feabcd124';
const v2PowerCharacteristic = '00001525-1212-efde-1523-785feabcd124';

enum V2Power {
  on(0x01, 'On'),
  standby(0x02, 'Standby'),
  sleep(0x00, 'Sleep');

  const V2Power(this.command, this.label);

  /// Byte to write. Reads can come back as something else, see [fromReading].
  final int command;
  final String label;

  static V2Power? fromReading(int? value) => switch (value) {
    0x00 => sleep,
    0x02 => standby,
    // A running station reports a few different "on" values depending on what it's doing.
    0x01 || 0x09 || 0x0B => on,
    _ => null,
  };
}

/// null for a state Harbor doesn't recognise, or firmware too old to report one.
Future<V2Power?> readV2Power(String deviceId) =>
    withConnection(deviceId, (_) => readConnectedV2Power(deviceId, log: true));

/// [readV2Power] for a station that's already connected.
///
/// The Room tab calls this every second, so only one-off reads set [log].
Future<V2Power?> readConnectedV2Power(
  String deviceId, {
  Duration? timeout,
  bool log = false,
}) async {
  try {
    final value = await UniversalBle.read(
      deviceId,
      v2PowerService,
      v2PowerCharacteristic,
      timeout: timeout,
    );
    final power = V2Power.fromReading(value.firstOrNull);
    if (log) {
      bleLog.add(
        '$deviceId read power 0x${hex(value)} (${power?.label ?? 'unknown'})',
      );
    }
    return power;
  } on UniversalBleException catch (e) {
    // Android says "not found" for a characteristic it won't read.
    if (e.code == UniversalBleErrorCode.characteristicDoesNotSupportRead ||
        e.code == UniversalBleErrorCode.readNotPermitted ||
        e.code == UniversalBleErrorCode.characteristicNotFound) {
      if (log) {
        bleLog.add(
          "$deviceId can't read power (${e.code.name}), returning null",
        );
      }
      return null;
    }
    rethrow;
  }
}

Future<void> writeV2Power(String deviceId, V2Power power) =>
    withConnection(deviceId, (_) {
      bleLog.add(
        '$deviceId write power 0x${hex([power.command])} (${power.label})',
      );
      return UniversalBle.write(
        deviceId,
        v2PowerService,
        v2PowerCharacteristic,
        Uint8List.fromList([power.command]),
      );
    });
