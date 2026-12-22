import 'dart:async';

import 'package:clock/clock.dart';
import 'package:harbor/bluetooth/ble_log.dart';
import 'package:universal_ble/universal_ble.dart';

// A sheet's command keeps going after the sheet is swiped away, so the Room
// tab waits on this before it connects.
var _running = 0;
Completer<void>? _allDone;

/// Completes once every command started so far has let go of its station.
Future<void> get commandsDone => _allDone?.future ?? Future.value();

/// Connects, runs [action], and disconnects again whatever happens.
///
/// Power reads and writes are one-offs, so there's no point keeping the link around.
Future<T> withConnection<T>(
  String deviceId,
  Future<T> Function(List<BleService> services) action,
) async {
  _running++;
  _allDone ??= Completer();
  try {
    bleLog.add('$deviceId connecting');
    final stopwatch = clock.stopwatch()..start();
    await UniversalBle.connect(deviceId, timeout: const Duration(seconds: 15));
    bleLog.add('$deviceId connected in ${stopwatch.elapsedMilliseconds} ms');
    final services = await UniversalBle.discoverServices(deviceId);
    bleLog.add('$deviceId found ${services.length} services');
    return await action(services);
  } on TimeoutException catch (e) {
    // universal_ble's own timeouts slip through unwrapped, and callers only catch its exceptions.
    bleLog.add('$deviceId failed: operationTimeout, $e');
    throw UniversalBleException(
      code: UniversalBleErrorCode.operationTimeout,
      message: '$e',
    );
  } on UniversalBleException catch (e) {
    bleLog.add('$deviceId failed: ${e.code.name}, ${e.message}');
    rethrow;
  } finally {
    try {
      await UniversalBle.disconnect(deviceId);
      bleLog.add('$deviceId disconnected');
    } on UniversalBleException catch (e) {
      // already gone
      bleLog.add('$deviceId disconnect failed: ${e.code.name}, ${e.message}');
    }
    if (--_running == 0) {
      _allDone!.complete();
      _allDone = null;
    }
  }
}
