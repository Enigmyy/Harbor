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

StationReading _reading({V2Power? power, int? channel}) => (
  connected: true,
  rssi: -62,
  responseTime: const Duration(milliseconds: 48),
  power: power,
  channel: channel,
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
    Map<RoomStation, StationReading> readings,
  ) => tester.pumpWidget(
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
        ),
      ),
    ),
  );

  testWidgets("shows a 2.0 station's readings", (tester) async {
    await show(tester, {_left: _reading(power: V2Power.on, channel: 3)});

    expect(find.text('-62 dBm'), findsOneWidget);
    expect(find.text('48 ms'), findsOneWidget);
    expect(find.text('On'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets("says a 1.0 station can't report its state", (tester) async {
    await show(tester, {_oldLeft: _reading()});

    expect(find.text('-62 dBm'), findsOneWidget);
    expect(find.text('State'), findsNothing);
    expect(
      find.text("1.0 stations can't report their state or channel."),
      findsOneWidget,
    );
  });

  testWidgets('shows a station that dropped out as connecting', (tester) async {
    await show(tester, {
      _left: (
        connected: false,
        rssi: null,
        responseTime: null,
        power: null,
        channel: null,
      ),
    });

    expect(find.text('Connecting…'), findsOneWidget);
    expect(find.text('Signal'), findsNothing);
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
      _oldLeft: _reading(),
    });

    // Overflow would already have failed the test; this just checks it drew.
    expect(find.text('Stations share a channel'), findsOneWidget);
  });
}
