import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:harbor/bluetooth/room_monitor.dart';
import 'package:harbor/bluetooth/station_version.dart';
import 'package:harbor/bluetooth/v1_power.dart';
import 'package:harbor/bluetooth/v2_power.dart';
import 'package:universal_ble/universal_ble.dart';

// Stand-in for the plugin. Calls take 20ms each so any overlap shows up in mostAtOnce.
class _FakeBle extends UniversalBlePlatform {
  final unreachable = <String>{};

  // Anything not in here throws readNotPermitted.
  final values = {
    v2ChannelCharacteristic: 3,
    v2PowerCharacteristic: 0x02,
    v1PowerCharacteristic: 0x00,
  };

  final connected = <String>{};

  // (method, deviceId)
  final calls = <(String, String)>[];

  var mostAtOnce = 0;
  var _running = 0;

  Future<T> _call<T>(
    String method,
    String deviceId,
    T Function() answer,
  ) async {
    calls.add((method, deviceId));
    mostAtOnce = max(mostAtOnce, ++_running);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    _running--;
    return answer();
  }

  @override
  Future<void> connect(
    String deviceId, {
    Duration? connectionTimeout,
    bool autoConnect = false,
    ConnectionPlatformConfig? platformConfig,
  }) => _call('connect', deviceId, () {
    if (unreachable.contains(deviceId)) return;
    connected.add(deviceId);
    updateConnection(deviceId, true);
  });

  @override
  Future<void> disconnect(String deviceId) => _call('disconnect', deviceId, () {
    connected.remove(deviceId);
    updateConnection(deviceId, false);
  });

  @override
  Future<List<BleService>> discoverServices(
    String deviceId,
    bool withDescriptors, {
    DiscoverServicesPlatformConfig? platformConfig,
  }) => _call('discoverServices', deviceId, () {
    BleCharacteristic readable(String uuid) =>
        BleCharacteristic(uuid, [CharacteristicProperty.read], []);
    return [
      BleService(v2PowerService, [
        readable(v2ChannelCharacteristic),
        readable(v2PowerCharacteristic),
      ]),
      BleService('0000cb00-0000-1000-8000-00805f9b34fb', [
        readable(v1PowerCharacteristic),
      ]),
    ];
  });

  @override
  Future<Uint8List> readValue(
    String deviceId,
    String service,
    String characteristic, {
    Duration? timeout,
  }) => _call('read', deviceId, () {
    final value = values[characteristic];
    if (value == null) {
      throw UniversalBleException(
        code: UniversalBleErrorCode.readNotPermitted,
        message: 'Not readable',
      );
    }
    return Uint8List.fromList([value]);
  });

  @override
  Future<int> readRssi(String deviceId) =>
      _call('readRssi', deviceId, () => -60);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _v2 = 'f4:7f:ad:38:ca:a2';
const _v1 = 'a5:03:4a:3e:84:e3';
const _stations = {_v2: StationVersion.v2, _v1: StationVersion.v1};

const StationReading _notConnected = (
  connected: false,
  unreachable: false,
  rssi: null,
  responseTime: null,
  power: null,
  channel: null,
);

_FakeBle _install() {
  final ble = _FakeBle();
  UniversalBle.setInstance(ble);
  return ble;
}

Future<void> _stop(WidgetTester tester, RoomMonitor monitor) async {
  final stopped = monitor.stop();
  await tester.pump(const Duration(seconds: 1));
  await stopped;
}

void main() {
  testWidgets('samples a 2.0 and a 1.0 station', (tester) async {
    _install();
    final monitor = RoomMonitor()..start(_stations);
    expect(monitor.readings, {_v2: _notConnected, _v1: _notConnected});

    await tester.pump(const Duration(seconds: 1));

    final v2 = monitor.readings[_v2]!;
    expect(v2.connected, isTrue);
    expect(v2.rssi, -60);
    expect(v2.responseTime, isNotNull);
    expect(v2.channel, 3);
    expect(v2.power, V2Power.standby);
    final v1 = monitor.readings[_v1]!;
    expect(v1.connected, isTrue);
    expect(v1.rssi, -60);
    expect(v1.responseTime, isNotNull);
    expect(v1.channel, isNull);
    expect(v1.power, isNull);
    await _stop(tester, monitor);
  });

  testWidgets('shows no channel or power for old radio firmware', (
    tester,
  ) async {
    _install()
      ..values[v2ChannelCharacteristic] = 234
      ..values.remove(v2PowerCharacteristic);
    final monitor = RoomMonitor()..start({_v2: StationVersion.v2});
    await tester.pump(const Duration(seconds: 1));

    final v2 = monitor.readings[_v2]!;
    expect(v2.connected, isTrue);
    expect(v2.channel, isNull);
    expect(v2.power, isNull);
    await _stop(tester, monitor);
  });

  testWidgets('keeps sampling the others while a station is unreachable', (
    tester,
  ) async {
    final ble = _install()..unreachable.add(_v1);
    final monitor = RoomMonitor()
      ..start({_v1: StationVersion.v1, _v2: StationVersion.v2});
    await tester.pump(const Duration(seconds: 6));

    expect(monitor.readings[_v1], (
      connected: false,
      unreachable: true,
      rssi: null,
      responseTime: null,
      power: null,
      channel: null,
    ));
    expect(monitor.readings[_v2]!.connected, isTrue);
    // cancelled, and not retried right away
    expect(ble.calls, contains(('disconnect', _v1)));
    await tester.pump(const Duration(seconds: 3));
    expect(ble.calls.where((call) => call == ('connect', _v1)), hasLength(1));
    // tried again about 10s after the first one timed out
    await tester.pump(const Duration(seconds: 12));
    expect(ble.calls.where((call) => call == ('connect', _v1)), hasLength(2));
    await _stop(tester, monitor);
  });

  testWidgets('clears unreachable once a station connects again', (
    tester,
  ) async {
    final ble = _install()..unreachable.add(_v1);
    final monitor = RoomMonitor()..start({_v1: StationVersion.v1});
    await tester.pump(const Duration(seconds: 6));
    expect(monitor.readings[_v1]!.unreachable, isTrue);

    ble.unreachable.clear();
    await tester.pump(const Duration(seconds: 12));

    expect(monitor.readings[_v1]!.connected, isTrue);
    expect(monitor.readings[_v1]!.unreachable, isFalse);
    await _stop(tester, monitor);
  });

  testWidgets('stop disconnects everything and stops reading', (tester) async {
    final ble = _install();
    final monitor = RoomMonitor()..start(_stations);
    await tester.pump(const Duration(seconds: 1));
    expect(ble.connected, {_v2, _v1});

    await _stop(tester, monitor);

    expect(ble.connected, isEmpty);
    expect(monitor.readings, isEmpty);
    final callsAtStop = ble.calls.length;
    await tester.pump(const Duration(seconds: 5));
    expect(ble.calls, hasLength(callsAtStop));
  });

  testWidgets('never runs two Bluetooth calls at once', (tester) async {
    final ble = _install()..unreachable.add('00:11:22:33:44:55');
    final monitor = RoomMonitor()
      ..start({..._stations, '00:11:22:33:44:55': StationVersion.v2});
    await tester.pump(const Duration(seconds: 12));
    await _stop(tester, monitor);

    expect(ble.calls.where((call) => call.$1 == 'readRssi'), isNotEmpty);
    expect(ble.mostAtOnce, 1);
  });

  testWidgets('waits for a sheet command that is still running', (
    tester,
  ) async {
    final ble = _install();
    final command = readV2Power(_v2);
    final monitor = RoomMonitor()..start(_stations);
    await tester.pump(const Duration(seconds: 1));
    await command;

    expect(monitor.readings[_v2]!.connected, isTrue);
    expect(ble.mostAtOnce, 1);
    await _stop(tester, monitor);
  });

  testWidgets('can start again while the last stop is still disconnecting', (
    tester,
  ) async {
    final ble = _install();
    final monitor = RoomMonitor()..start(_stations);
    await tester.pump(const Duration(seconds: 1));

    unawaited(monitor.stop());
    monitor.start({_v2: StationVersion.v2});
    expect(monitor.readings, {_v2: _notConnected});
    await tester.pump(const Duration(seconds: 1));

    expect(monitor.readings.keys, [_v2]);
    expect(monitor.readings[_v2]!.connected, isTrue);
    expect(ble.connected, {_v2});
    expect(ble.mostAtOnce, 1);
    await _stop(tester, monitor);
  });
}
