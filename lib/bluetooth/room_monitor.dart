import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:harbor/bluetooth/ble_log.dart';
import 'package:harbor/bluetooth/connection.dart';
import 'package:harbor/bluetooth/station_version.dart';
import 'package:harbor/bluetooth/v1_power.dart';
import 'package:harbor/bluetooth/v2_power.dart';
import 'package:universal_ble/universal_ble.dart';

const v2ChannelCharacteristic = '00001524-1212-efde-1523-785feabcd124';

/// What the Room tab shows for one station. power and channel only come from 2.0s.
/// unreachable means the last attempt failed and a retry is pending.
typedef StationReading = ({
  bool connected,
  bool unreachable,
  int? rssi,
  Duration? responseTime,
  V2Power? power,
  int? channel,
});

const StationReading _notConnected = (
  connected: false,
  unreachable: false,
  rssi: null,
  responseTime: null,
  power: null,
  channel: null,
);

const StationReading _unreachable = (
  connected: false,
  unreachable: true,
  rssi: null,
  responseTime: null,
  power: null,
  channel: null,
);

// Kept short. A station that's off or out of range holds up all the others while we wait on it.
const _timeout = Duration(seconds: 5);

/// Keeps every station connected while the Room tab is open and samples each one every [interval].
class RoomMonitor extends ChangeNotifier {
  RoomMonitor({this.interval = const Duration(seconds: 1)});

  Duration interval;

  var _readings = <String, StationReading>{};

  // Completed when the session ends. start, stop and dispose each swap in a new one, so anything
  // still running from an older session can tell and leave the state alone.
  var _session = Completer<void>();

  var _done = Future<void>.value();

  final _clock = clock.stopwatch()..start();

  /// Latest reading per device ID.
  Map<String, StationReading> get readings => _readings;

  void start(Map<String, StationVersion> stations) {
    _newSession();
    _readings = {for (final id in stations.keys) id: _notConnected};
    notifyListeners();
    _done = _run(stations, _session, _done);
  }

  /// Also disconnects everything, and completes once that's done.
  Future<void> stop() async {
    _newSession();
    final session = _session;
    await _done;
    if (session != _session) return;
    _readings = {};
    notifyListeners();
  }

  @override
  void dispose() {
    _newSession();
    super.dispose();
  }

  void _newSession() {
    _session.complete();
    _session = Completer();
  }

  Future<void> _run(
    Map<String, StationVersion> versions,
    Completer<void> session,
    Future<void> previous,
  ) async {
    final stations = {
      for (final MapEntry(:key, :value) in versions.entries)
        key: _Station(value),
    };
    // One BLE op at a time, even across stations - Android loses replies when they overlap.
    // So the last session has to finish disconnecting first, and so does any sheet command.
    await previous;
    await commandsDone;
    while (!session.isCompleted) {
      final round = clock.stopwatch()..start();
      for (final MapEntry(key: id, value: station) in stations.entries) {
        final reading = await _sample(id, station, session);
        if (session.isCompleted) break;
        if (reading == null || reading == _readings[id]) continue;
        _readings[id] = reading;
        notifyListeners();
      }
      final pause = Completer<void>();
      final timer = Timer(interval - round.elapsed, pause.complete);
      await Future.any([pause.future, session.future]);
      timer.cancel();
    }
    for (final MapEntry(key: id, value: station) in stations.entries) {
      if (station.connected) {
        await UniversalBle.disconnect(id, timeout: _timeout);
        bleLog.add('room $id disconnected');
      }
    }
  }

  // null = nothing new to show. Checks the session between ops, so stop() waits on one op at most.
  Future<StationReading?> _sample(
    String id,
    _Station station,
    Completer<void> session,
  ) async {
    final v2 = station.version == StationVersion.v2;
    try {
      if (!station.connected) {
        if (_clock.elapsed < station.retryAt) return null;
        bleLog.add('room $id connecting');
        await UniversalBle.connect(
          id,
          timeout: _timeout,
          // so a killed app lets go of the station instead of holding it until the link times out
          platformConfig: ConnectionPlatformConfig(
            android: AndroidConnectionOptions(closeGattOnDetach: true),
          ),
        );
        station.connected = true;
        bleLog.add('room $id connected');
        if (session.isCompleted) return null;
        final services = await UniversalBle.discoverServices(
          id,
          timeout: _timeout,
        );
        if (v2) {
          station.service = v2PowerService;
        } else {
          // No documented service UUID on the 1.0, same lookup as writeV1Power.
          station.service = services
              .firstWhere(
                (service) => service.characteristics.any(
                  (c) => BleUuidParser.compareStrings(
                    c.uuid,
                    v1PowerCharacteristic,
                  ),
                ),
                orElse: () => throw UniversalBleException(
                  code: UniversalBleErrorCode.characteristicNotFound,
                  message: 'No Base Station 1.0 power characteristic',
                ),
              )
              .uuid;
        }
        if (session.isCompleted) return null;
      }
      final stopwatch = clock.stopwatch()..start();
      final value = await UniversalBle.read(
        id,
        station.service,
        v2 ? v2ChannelCharacteristic : v1PowerCharacteristic,
        timeout: _timeout,
      );
      station.samples.add(stopwatch.elapsed);
      if (station.samples.length > 5) station.samples.removeAt(0);
      if (session.isCompleted) return null;
      final power = v2
          ? await readConnectedV2Power(id, timeout: _timeout)
          : null;
      if (session.isCompleted) return null;
      final rssi = await UniversalBle.readRssi(id, timeout: _timeout);
      final sorted = [...station.samples]..sort();
      final median =
          (sorted[(sorted.length - 1) ~/ 2] + sorted[sorted.length ~/ 2]) ~/ 2;
      final channel = value.firstOrNull;
      return (
        connected: true,
        unreachable: false,
        rssi: rssi,
        responseTime: median,
        power: power,
        // Old radio firmware sends leftovers like 234 here.
        channel: v2 && channel != null && channel >= 1 && channel <= 16
            ? channel
            : null,
      );
    } on Exception catch (e) {
      // universal_ble's own timeouts arrive as plain TimeoutExceptions, so catch any Exception.
      // Back off this station for a bit so the rest keep getting sampled.
      station
        ..connected = false
        ..samples.clear()
        ..retryAt = _clock.elapsed + const Duration(seconds: 10);
      final reason = e is UniversalBleException
          ? '${e.code.name}, ${e.message}'
          : '$e';
      bleLog.add('room $id failed: $reason, retrying in 10 s');
      // also cancels a connect that's still pending
      await UniversalBle.disconnect(id, timeout: _timeout);
      return _unreachable;
    }
  }
}

class _Station {
  _Station(this.version);

  final StationVersion version;
  var connected = false;
  late String service;
  final samples = <Duration>[];

  // On RoomMonitor._clock, not wall time.
  var retryAt = Duration.zero;
}
