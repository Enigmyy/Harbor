import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harbor/app.dart';
import 'package:harbor/bluetooth/v1_power.dart';
import 'package:harbor/bluetooth/v2_power.dart';
import 'package:harbor/saved_stations.dart';
import 'package:harbor/screens/settings_page.dart';
import 'package:harbor/screens/v2_station_sheet.dart';
import 'package:harbor/settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:universal_ble/universal_ble.dart';

// Fake Bluetooth plugin. Each test picks what the phone reports.
class _FakeBle extends UniversalBlePlatform {
  _FakeBle({
    this.permitted = true,
    this.availability = AvailabilityState.poweredOn,
    this.reachable = true,
  });

  final bool permitted;
  final AvailabilityState availability;
  final bool reachable;

  // Returned for every read, whatever the characteristic.
  int powerReading = 0x02;

  // Makes letting go of a station take a while, like a real one can.
  var disconnectDelay = Duration.zero;

  final connected = <String>{};
  final writes = <({String service, String characteristic, Uint8List value})>[];

  @override
  Future<void> connect(
    String deviceId, {
    Duration? connectionTimeout,
    bool autoConnect = false,
    ConnectionPlatformConfig? platformConfig,
  }) async {
    if (!reachable) return;
    connected.add(deviceId);
    updateConnection(deviceId, true);
  }

  @override
  Future<void> disconnect(String deviceId) async {
    await Future<void>.delayed(disconnectDelay);
    connected.remove(deviceId);
    updateConnection(deviceId, false);
  }

  @override
  Future<int> readRssi(String deviceId) async => -55;

  @override
  Future<List<BleService>> discoverServices(
    String deviceId,
    bool withDescriptors, {
    DiscoverServicesPlatformConfig? platformConfig,
  }) async => [
    BleService('0000180a-0000-1000-8000-00805f9b34fb', [
      BleCharacteristic('00002a29-0000-1000-8000-00805f9b34fb', [
        CharacteristicProperty.read,
      ], []),
    ]),
    BleService('0000cb00-0000-1000-8000-00805f9b34fb', [
      BleCharacteristic(v1PowerCharacteristic, [
        CharacteristicProperty.write,
      ], []),
    ]),
  ];

  @override
  Future<Uint8List> readValue(
    String deviceId,
    String service,
    String characteristic, {
    Duration? timeout,
  }) async => Uint8List.fromList([powerReading]);

  @override
  Future<void> writeValue(
    String deviceId,
    String service,
    String characteristic,
    Uint8List value,
    BleOutputProperty bleOutputProperty,
  ) async => writes.add((
    service: service,
    characteristic: characteristic,
    value: value,
  ));

  @override
  Future<bool> hasPermissions({bool withAndroidFineLocation = false}) async =>
      permitted;

  @override
  Future<AvailabilityState> getBluetoothAvailabilityState() async =>
      availability;

  @override
  Future<void> startScan({
    ScanFilter? scanFilter,
    PlatformConfig? platformConfig,
  }) async {}

  @override
  Future<void> stopScan() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// Fresh app on empty storage. Hands back SavedStations for the asserts.
Future<SavedStations> _open(
  WidgetTester tester,
  _FakeBle ble, {
  String? shortcut,
}) async {
  // Like MainActivity, hands the shortcut over once.
  var pending = shortcut;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('harbor/shortcuts'),
    (call) async {
      final taken = pending;
      pending = null;
      return taken;
    },
  );
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('harbor/settings'),
    (call) async => call.method == 'appVersion' ? '0.1.0' : null,
  );
  UniversalBle.setInstance(ble);
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  final saved = await SavedStations.load();
  await tester.pumpWidget(
    HarborApp(saved: saved, settings: await Settings.load()),
  );
  await tester.pump();
  return saved;
}

// The settings list runs past the bottom of the test screen.
Future<void> _scrollTo(WidgetTester tester, String text) async {
  await tester.scrollUntilVisible(
    find.text(text),
    200,
    scrollable: find.descendant(
      of: find.byType(SettingsPage),
      matching: find.byType(Scrollable),
    ),
  );
  // A tap on a list that's still moving only stops it.
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists base stations and skips other devices', (tester) async {
    final ble = _FakeBle();
    await _open(tester, ble);
    expect(find.text('Looking for base stations'), findsOneWidget);

    ble
      ..updateScanResult(
        BleDevice(
          deviceId: 'f4:7f:ad:38:ca:a2',
          name: 'LHB-D20A32D4',
          rssi: -60,
        ),
      )
      ..updateScanResult(
        BleDevice(deviceId: 'a5:03:4a:3e:84:e3', name: 'HTC BS 3A1B2C'),
      )
      ..updateScanResult(
        BleDevice(deviceId: '00:11:22:33:44:55', name: 'Pixel Buds', rssi: -40),
      );
    await tester.pump();

    expect(find.text('LHB-D20A32D4'), findsOneWidget);
    expect(find.text('Base Station 2.0 · -60 dBm'), findsOneWidget);
    expect(find.text('Base Station 1.0'), findsOneWidget);
    expect(find.text('Pixel Buds'), findsNothing);
  });

  testWidgets('offers another scan when nothing turns up', (tester) async {
    await _open(tester, _FakeBle());
    await tester.pump(const Duration(seconds: 20));

    expect(find.text('No base stations found'), findsOneWidget);
    expect(find.text('Scan again'), findsOneWidget);
  });

  testWidgets('scans for as long as the settings page says', (tester) async {
    await _open(tester, _FakeBle());

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10 s'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scan again'));
    await tester.pump();

    await tester.pump(const Duration(seconds: 9));
    expect(find.text('Looking for base stations'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('No base stations found'), findsOneWidget);
  });

  testWidgets('Room tab points back to Stations until something is found', (
    tester,
  ) async {
    await _open(tester, _FakeBle());

    await tester.tap(find.text('Room'));
    await tester.pump();
    expect(find.text('Nothing to watch yet'), findsOneWidget);

    await tester.tap(find.text('Go to Stations'));
    await tester.pump();
    expect(find.text('Nothing to watch yet'), findsNothing);
    expect(find.text('No base stations found'), findsOneWidget);
  });

  testWidgets('Help tab shows its tips and stops the scan', (tester) async {
    final ble = _FakeBle();
    await _open(tester, ble);

    await tester.tap(find.text('Help'));
    await tester.pump();

    expect(find.text('What you need'), findsOneWidget);
    expect(find.text("Stations don't show up"), findsOneWidget);
    expect(find.byTooltip('Scan again'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.scrollUntilVisible(find.text('Still stuck?'), 200);
    expect(find.text("A station shows up but won't switch"), findsOneWidget);
    expect(find.text('Room tab'), findsOneWidget);
  });

  testWidgets('Help tab works without permission or Bluetooth', (tester) async {
    await _open(tester, _FakeBle(permitted: false));
    await tester.tap(find.text('Help'));
    await tester.pump();
    expect(find.text('What you need'), findsOneWidget);
    expect(find.text('Allow'), findsNothing);
  });

  testWidgets('Help tab works with Bluetooth off', (tester) async {
    await _open(tester, _FakeBle(availability: AvailabilityState.poweredOff));
    await tester.tap(find.text('Help'));
    await tester.pump();
    expect(find.text('What you need'), findsOneWidget);
    expect(find.text('Bluetooth is off'), findsNothing);
  });

  testWidgets('asks for Nearby devices before scanning', (tester) async {
    await _open(tester, _FakeBle(permitted: false));

    expect(find.text('Allow'), findsOneWidget);
  });

  testWidgets('asks to turn Bluetooth on', (tester) async {
    await _open(tester, _FakeBle(availability: AvailabilityState.poweredOff));

    expect(find.text('Bluetooth is off'), findsOneWidget);
    expect(find.text('Turn on'), findsOneWidget);
  });

  testWidgets('switches a 2.0 station on from its sheet', (tester) async {
    final ble = _FakeBle();
    await _open(tester, ble);
    ble.updateScanResult(
      BleDevice(deviceId: 'f4:7f:ad:38:ca:a2', name: 'LHB-D20A32D4'),
    );
    await tester.pump();

    await tester.tap(find.text('LHB-D20A32D4'));
    await tester.pumpAndSettle();
    SegmentedButton<V2Power> powerButton() =>
        tester.widget(find.byType(SegmentedButton<V2Power>));
    expect(powerButton().selected, {V2Power.standby});

    await tester.tap(find.text('On'));
    await tester.pumpAndSettle();

    expect(ble.writes.single.characteristic, v2PowerCharacteristic);
    expect(ble.writes.single.value, [0x01]);
    expect(powerButton().selected, {V2Power.on});
  });

  testWidgets('says so when a station never answers', (tester) async {
    final ble = _FakeBle(reachable: false);
    await _open(tester, ble);
    ble.updateScanResult(
      BleDevice(deviceId: 'f4:7f:ad:38:ca:a2', name: 'LHB-D20A32D4'),
    );
    await tester.pump();

    await tester.tap(find.text('LHB-D20A32D4'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Connecting…'), findsOneWidget);

    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();

    expect(
      find.text(
        "Couldn't reach this base station. Check it's plugged in and close by.",
      ),
      findsOneWidget,
    );
    expect(find.text('Unknown state'), findsOneWidget);
  });

  testWidgets('sleeps a 1.0 station once its ID is in', (tester) async {
    final ble = _FakeBle();
    final saved = await _open(tester, ble);
    ble.updateScanResult(
      BleDevice(deviceId: 'a5:03:4a:3e:84:e3', name: 'HTC BS 3A34CD'),
    );
    await tester.pump();

    await tester.tap(find.text('HTC BS 3A34CD'));
    await tester.pumpAndSettle();
    FilledButton sleepButton() =>
        tester.widget(find.widgetWithText(FilledButton, 'Sleep'));
    expect(sleepButton().onPressed, isNull);

    await tester.enterText(find.byType(TextField), '12AB34CE');
    await tester.pump();
    expect(
      find.text("This ID doesn't match this base station"),
      findsOneWidget,
    );
    expect(sleepButton().onPressed, isNull);

    await tester.enterText(find.byType(TextField), '12AB34CD');
    await tester.pump();
    await tester.tap(find.text('Sleep'));
    await tester.pumpAndSettle();

    expect(
      ble.writes.map((write) => (write.service, write.characteristic)),
      List.filled(2, (
        '0000cb00-0000-1000-8000-00805f9b34fb',
        v1PowerCharacteristic,
      )),
    );
    expect(
      ble.writes.map((write) => write.value),
      v1Commands(V1Power.sleep, '12AB34CD'),
    );
    expect(find.text('Going to sleep'), findsOneWidget);
    expect(saved.v1Id('HTC BS 3A34CD'), '12AB34CD');
  });

  testWidgets('fills in a 1.0 ID that worked before', (tester) async {
    final ble = _FakeBle();
    final saved = await _open(tester, ble);
    await saved.setV1Id('HTC BS 3A34CD', '12AB34CD');
    ble.updateScanResult(
      BleDevice(deviceId: 'a5:03:4a:3e:84:e3', name: 'HTC BS 3A34CD'),
    );
    await tester.pump();

    await tester.tap(find.text('HTC BS 3A34CD'));
    await tester.pumpAndSettle();

    expect(find.text('12AB34CD'), findsOneWidget);
    final sleepButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Sleep'),
    );
    expect(sleepButton.onPressed, isNotNull);
  });

  testWidgets('renames a station from its sheet', (tester) async {
    final ble = _FakeBle();
    final saved = await _open(tester, ble);
    ble.updateScanResult(
      BleDevice(deviceId: 'f4:7f:ad:38:ca:a2', name: 'LHB-D20A32D4'),
    );
    await tester.pump();

    await tester.tap(find.text('LHB-D20A32D4'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Left of the TV');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(saved.nickname('LHB-D20A32D4'), 'Left of the TV');
    // One in the sheet, one in the list behind it.
    expect(find.text('Left of the TV'), findsNWidgets(2));
    expect(find.text('LHB-D20A32D4 · Base Station 2.0'), findsOneWidget);
  });

  testWidgets('switches every station on at once', (tester) async {
    final ble = _FakeBle();
    await _open(tester, ble);
    ble
      ..updateScanResult(
        BleDevice(deviceId: 'f4:7f:ad:38:ca:a2', name: 'LHB-D20A32D4'),
      )
      ..updateScanResult(
        BleDevice(deviceId: 'f4:7f:ad:38:ca:b3', name: 'LHB-3A1B2C3D'),
      )
      ..updateScanResult(
        BleDevice(deviceId: 'a5:03:4a:3e:84:e3', name: 'HTC BS 3A34CD'),
      );
    await tester.pump();

    await tester.tap(find.byTooltip('Switch all on'));
    await tester.pumpAndSettle();

    // Just the two 2.0s. The 1.0 has no saved ID yet.
    expect(ble.writes.map((write) => write.value), [
      [0x01],
      [0x01],
    ]);
    expect(ble.connected, isEmpty);
    expect(
      find.text(
        '2 stations switched on. Skipped HTC BS 3A34CD. A 1.0 needs its ID saved first: switch it once from its panel.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('puts one station to sleep from the list', (tester) async {
    final ble = _FakeBle();
    final saved = await _open(tester, ble);
    await saved.setV1Id('HTC BS 3A34CD', '12AB34CD');
    ble
      ..updateScanResult(
        BleDevice(deviceId: 'f4:7f:ad:38:ca:a2', name: 'LHB-D20A32D4'),
      )
      ..updateScanResult(
        BleDevice(deviceId: 'a5:03:4a:3e:84:e3', name: 'HTC BS 3A34CD'),
      );
    await tester.pump();

    await tester.tap(find.byTooltip('Put HTC BS 3A34CD to sleep'));
    await tester.pumpAndSettle();

    expect(
      ble.writes.map((write) => write.value),
      v1Commands(V1Power.sleep, '12AB34CD'),
    );
    expect(find.text('1 station put to sleep.'), findsOneWidget);
  });

  testWidgets('groups a station and sleeps just that group', (tester) async {
    final ble = _FakeBle();
    final saved = await _open(tester, ble);
    ble
      ..updateScanResult(
        BleDevice(deviceId: 'f4:7f:ad:38:ca:a2', name: 'LHB-D20A32D4'),
      )
      ..updateScanResult(
        BleDevice(deviceId: 'f4:7f:ad:38:ca:b3', name: 'LHB-3A1B2C3D'),
      );
    await tester.pump();

    await tester.tap(find.text('LHB-D20A32D4'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Group'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Office');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    // Off the sheet, back to the list.
    await tester.tapAt(const Offset(200, 100));
    await tester.pumpAndSettle();

    expect(saved.group('LHB-D20A32D4'), 'Office');
    expect(find.text('Office'), findsOneWidget);
    expect(find.text('No group'), findsOneWidget);

    await tester.tap(find.byTooltip('Put Office to sleep'));
    await tester.pumpAndSettle();

    expect(ble.writes.map((write) => write.value), [
      [0x00],
    ]);
    expect(find.text('1 station put to sleep.'), findsOneWidget);
  });

  testWidgets('a launcher shortcut switches everything once the scan settles', (
    tester,
  ) async {
    final ble = _FakeBle();
    await _open(tester, ble, shortcut: 'sleep');
    ble
      ..updateScanResult(
        BleDevice(deviceId: 'f4:7f:ad:38:ca:a2', name: 'LHB-D20A32D4'),
      )
      ..updateScanResult(
        BleDevice(deviceId: 'f4:7f:ad:38:ca:b3', name: 'LHB-3A1B2C3D'),
      );
    await tester.pump(const Duration(seconds: 1));
    expect(ble.writes, isEmpty);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(ble.writes.map((write) => write.value), [
      [0x00],
      [0x00],
    ]);
    expect(find.text('2 stations put to sleep.'), findsOneWidget);
  });

  testWidgets('standby from the settings page reaches the list buttons', (
    tester,
  ) async {
    final ble = _FakeBle();
    final saved = await _open(tester, ble);
    await saved.setV1Id('HTC BS 3A34CD', '12AB34CD');
    ble
      ..updateScanResult(
        BleDevice(deviceId: 'f4:7f:ad:38:ca:a2', name: 'LHB-D20A32D4'),
      )
      ..updateScanResult(
        BleDevice(deviceId: 'a5:03:4a:3e:84:e3', name: 'HTC BS 3A34CD'),
      );
    await tester.pump();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await _scrollTo(tester, 'Standby instead of sleep');
    await tester.tap(find.text('Standby instead of sleep'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Put all in standby'));
    await tester.pumpAndSettle();

    // The 1.0 has no standby, so it sleeps and is counted apart.
    expect(ble.writes.map((write) => write.value), [
      [0x02],
      ...v1Commands(V1Power.sleep, '12AB34CD'),
    ]);
    expect(
      find.text('1 station put in standby. 1 station put to sleep.'),
      findsOneWidget,
    );
  });

  testWidgets('forgets saved stations from the settings page', (tester) async {
    final saved = await _open(tester, _FakeBle());
    await saved.setNickname('LHB-D20A32D4', 'Left of the TV');
    await saved.setGroup('LHB-D20A32D4', 'Office');

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await _scrollTo(tester, 'Forget saved stations');
    await tester.tap(find.text('Forget saved stations'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forget'));
    await tester.pumpAndSettle();

    expect(saved.nickname('LHB-D20A32D4'), isNull);
    expect(saved.groups, isEmpty);
  });

  testWidgets('clears found stations and scans again', (tester) async {
    final ble = _FakeBle();
    await _open(tester, ble);
    ble.updateScanResult(
      BleDevice(deviceId: 'f4:7f:ad:38:ca:a2', name: 'LHB-D20A32D4'),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await _scrollTo(tester, 'Clear found stations');
    await tester.tap(find.text('Clear found stations'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('Found stations cleared'), findsOneWidget);

    await tester.pageBack();
    // Not settle: the scan's progress bar keeps moving.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('LHB-D20A32D4'), findsNothing);
    expect(find.text('Looking for base stations'), findsOneWidget);
  });

  testWidgets('shows what a switch did in the Bluetooth log', (tester) async {
    final ble = _FakeBle();
    await _open(tester, ble);
    ble.updateScanResult(
      BleDevice(deviceId: 'f4:7f:ad:38:ca:a2', name: 'LHB-D20A32D4'),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Put all to sleep'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await _scrollTo(tester, 'Bluetooth log');
    await tester.tap(find.text('Bluetooth log'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('f4:7f:ad:38:ca:a2 write power 0x00 (Sleep)'),
      findsOneWidget,
    );
  });

  testWidgets('picks the theme on the settings page', (tester) async {
    await _open(tester, _FakeBle());
    ThemeMode themeMode() =>
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode!;
    expect(themeMode(), ThemeMode.dark);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();

    expect(themeMode(), ThemeMode.light);
  });

  testWidgets('watches stations live on the Room tab', (tester) async {
    final ble = _FakeBle();
    await _open(tester, ble);
    ble.updateScanResult(
      BleDevice(deviceId: 'f4:7f:ad:38:ca:a2', name: 'LHB-D20A32D4'),
    );
    await tester.pump();

    await tester.tap(find.text('Room'));
    await tester.pump(const Duration(seconds: 1));

    // The fake's 0x02 reads as channel 2 and as standby.
    expect(find.text('-55 dBm · Strong'), findsOneWidget);
    expect(find.text('Standby'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(ble.connected, {'f4:7f:ad:38:ca:a2'});

    await tester.tap(find.text('Stations'));
    await tester.pumpAndSettle();

    expect(ble.connected, isEmpty);
    expect(find.text('LHB-D20A32D4'), findsOneWidget);
  });

  testWidgets('opens one sheet for a double tap while the Room tab lets go', (
    tester,
  ) async {
    final ble = _FakeBle()..disconnectDelay = const Duration(seconds: 1);
    await _open(tester, ble);
    ble.updateScanResult(
      BleDevice(deviceId: 'f4:7f:ad:38:ca:a2', name: 'LHB-D20A32D4'),
    );
    await tester.pump();
    await tester.tap(find.text('Room'));
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.text('Stations'));
    await tester.pump();
    await tester.tap(find.text('LHB-D20A32D4'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('LHB-D20A32D4'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 3));

    expect(find.byType(V2StationSheet), findsOneWidget);
  });
}
