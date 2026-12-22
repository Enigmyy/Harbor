import 'package:flutter_test/flutter_test.dart';
import 'package:harbor/bluetooth/room_monitor.dart';
import 'package:harbor/bluetooth/station_version.dart';
import 'package:harbor/bluetooth/v2_power.dart';
import 'package:harbor/saved_stations.dart';
import 'package:harbor/screens/room_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

const _left = (name: 'LHB-D20A32D4', version: StationVersion.v2);
const _right = (name: 'LHB-1A2B3C4D', version: StationVersion.v2);
const _back = (name: 'LHB-5E6F7A8B', version: StationVersion.v2);
const _oldLeft = (name: 'HTC BS 3A1B2C', version: StationVersion.v1);
const _oldRight = (name: 'HTC BS 4D5E6F', version: StationVersion.v1);

StationReading _reading({
  V2Power? power,
  int? channel,
  int rssi = -62,
  int responseMs = 48,
}) => (
  connected: true,
  unreachable: false,
  rssi: rssi,
  responseTime: Duration(milliseconds: responseMs),
  power: power,
  channel: channel,
);

StationReading _down({bool unreachable = false}) => (
  connected: false,
  unreachable: unreachable,
  rssi: null,
  responseTime: null,
  power: null,
  channel: null,
);

void main() {
  late SavedStations saved;

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    saved = await SavedStations.load();
  });

  // Station names double as device IDs here.
  Future<void> show(
    WidgetTester tester,
    Map<RoomStation, StationReading> readings, {
    Duration interval = const Duration(seconds: 1),
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: RoomView(
          stations: {
            for (final station in readings.keys) station.name: station,
          },
          readings: readings.map(
            (station, reading) => MapEntry(station.name, reading),
          ),
          saved: saved,
          interval: interval,
        ),
      ),
    ),
  );

  testWidgets("shows a 2.0 station's readings", (tester) async {
    await show(tester, {_left: _reading(power: V2Power.on, channel: 3)});

    expect(find.text('-62 dBm · Strong'), findsOneWidget);
    expect(find.text('48 ms · Fast'), findsOneWidget);
    expect(find.text('On'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets("says a 1.0 station can't report its state", (tester) async {
    await show(tester, {_oldLeft: _reading()});

    expect(find.text('-62 dBm · Strong'), findsOneWidget);
    expect(find.text('State'), findsNothing);
    expect(
      find.text("1.0 stations can't report their state or channel."),
      findsOneWidget,
    );
  });

  testWidgets('shows a station that dropped out as connecting', (tester) async {
    await show(tester, {_left: _down()});

    expect(find.text('Connecting…'), findsOneWidget);
    expect(find.text('Signal'), findsNothing);
  });

  testWidgets("says when a station can't be reached", (tester) async {
    await show(tester, {_left: _down(unreachable: true)});

    expect(
      find.text("Can't reach this station. Trying again…"),
      findsOneWidget,
    );
    expect(
      find.text("Make sure it's plugged in and close enough."),
      findsOneWidget,
    );
    expect(find.text('Connecting…'), findsNothing);
  });

  testWidgets('sums up how many stations are connected', (tester) async {
    await show(tester, {_left: _down(), _right: _down()});
    expect(find.text('Connecting to your stations…'), findsOneWidget);
    expect(find.byIcon(Icons.bluetooth_searching), findsOneWidget);

    await show(tester, {_left: _reading(), _right: _down(unreachable: true)});
    expect(find.text('1 of 2 stations connected'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber), findsOneWidget);

    await show(tester, {_left: _reading(), _right: _reading()});
    expect(find.text('2 of 2 stations connected'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);

    await show(tester, {_left: _reading()});
    expect(find.text('1 of 1 station connected'), findsOneWidget);
  });

  testWidgets('puts signal and response time into words', (tester) async {
    for (final (rssi, ms, signal, response) in [
      (-65, 149, '-65 dBm · Strong', '149 ms · Fast'),
      (-66, 150, '-66 dBm · Good', '150 ms · OK'),
      (-76, 400, '-76 dBm · Weak', '400 ms · OK'),
      (-86, 401, '-86 dBm · Very weak', '401 ms · Slow'),
    ]) {
      await show(tester, {_left: _reading(rssi: rssi, responseMs: ms)});

      expect(find.text(signal), findsOneWidget);
      expect(find.text(response), findsOneWidget);
    }
  });

  testWidgets('suggests moving closer on a weak signal', (tester) async {
    const hint = 'Weak signal. Move your phone closer for steadier readings.';
    await show(tester, {_left: _reading(rssi: -75)});
    expect(find.text(hint), findsNothing);

    await show(tester, {_left: _reading(rssi: -76)});
    expect(find.text(hint), findsOneWidget);
  });

  testWidgets('words the footer from the update interval', (tester) async {
    await show(tester, {_left: _reading()});
    expect(
      find.textContaining('checks it about once a second.'),
      findsOneWidget,
    );

    await show(tester, {
      _left: _reading(),
    }, interval: const Duration(seconds: 5));
    expect(find.textContaining('checks it every 5 seconds.'), findsOneWidget);
  });

  testWidgets('warns when 2.0 stations share a channel', (tester) async {
    await show(tester, {
      _left: _reading(channel: 3),
      _right: _reading(channel: 3),
    });

    expect(find.text('Stations share a channel'), findsOneWidget);
    expect(
      find.textContaining(
        'LHB-1A2B3C4D and LHB-D20A32D4 are both on channel 3.',
      ),
      findsOneWidget,
    );

    await show(tester, {
      _left: _reading(channel: 3),
      _right: _reading(channel: 3),
      _back: _reading(channel: 3),
    });

    expect(
      find.textContaining(
        'LHB-1A2B3C4D, LHB-5E6F7A8B and LHB-D20A32D4 are all on channel 3.',
      ),
      findsOneWidget,
    );
  });

  testWidgets("doesn't warn about different, unknown or 1.0 channels", (
    tester,
  ) async {
    for (final readings in [
      {_left: _reading(channel: 3), _right: _reading(channel: 4)},
      {_left: _reading(), _right: _reading()},
      {_oldLeft: _reading(channel: 3), _oldRight: _reading(channel: 3)},
    ]) {
      await show(tester, readings);

      expect(find.text('Stations share a channel'), findsNothing);
    }
  });

  testWidgets('titles a station by its nickname', (tester) async {
    await saved.setNickname('LHB-D20A32D4', 'Left of the TV');
    await show(tester, {_left: _reading()});

    expect(find.text('Left of the TV'), findsOneWidget);
    expect(find.text('LHB-D20A32D4'), findsOneWidget);
  });

  testWidgets('fits a phone at large text sizes', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await show(tester, {
      _left: _reading(power: V2Power.standby, channel: 3),
      _right: _reading(power: V2Power.on, channel: 3),
      _oldLeft: _reading(rssi: -90, responseMs: 520),
      _oldRight: _down(unreachable: true),
    });

    // Overflow would already have failed the test; this just checks it drew.
    expect(find.text('Stations share a channel'), findsOneWidget);
  });
}
