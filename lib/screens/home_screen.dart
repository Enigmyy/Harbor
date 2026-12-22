import 'dart:async';

import 'package:flutter/services.dart';
import 'package:harbor/bluetooth/connection.dart';
import 'package:harbor/bluetooth/room_monitor.dart';
import 'package:harbor/bluetooth/station_version.dart';
import 'package:harbor/bluetooth/v1_power.dart';
import 'package:harbor/bluetooth/v2_power.dart';
import 'package:harbor/saved_stations.dart';
import 'package:harbor/screens/harbor_background.dart';
import 'package:harbor/screens/help_view.dart';
import 'package:harbor/screens/room_view.dart';
import 'package:harbor/screens/settings_page.dart';
import 'package:harbor/screens/v1_station_sheet.dart';
import 'package:harbor/screens/v2_station_sheet.dart';
import 'package:harbor/settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:universal_ble/universal_ble.dart';

const _settingsChannel = MethodChannel('harbor/settings');
const _shortcutChannel = MethodChannel('harbor/shortcuts');

enum _Status {
  checking,
  needsPermission,
  permissionDenied,
  bluetoothOff,
  failed,
  ready,
}

typedef _Station = ({String name, StationVersion version, int? rssi});

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.saved, required this.settings});

  final SavedStations saved;
  final Settings settings;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _stations = <String, _Station>{};
  final _monitor = RoomMonitor();
  var _status = _Status.checking;
  var _scanning = false;
  // Stations, Room, Help.
  var _tab = 0;
  var _opening = false;
  var _switching = false;
  String? _switchingNow;
  // What a launcher shortcut asked for, held until the scan settles.
  bool? _shortcutOn;
  Timer? _shortcutTimer;
  Future<void>? _check;
  Timer? _scanTimer;
  late final StreamSubscription<BleDevice> _scanResults;
  late final StreamSubscription<AvailabilityState> _availability;
  late final AppLifecycleListener _lifecycle;

  bool get _showRoom => _tab == 1;

  @override
  void initState() {
    super.initState();
    _scanResults = UniversalBle.scanStream.listen(_onScanResult);
    _availability = UniversalBle.availabilityStream.listen((_) => _refresh());
    // onShow, not onResume. The permission dialog only pauses the app, and
    // _requestPermission refreshes once it closes anyway.
    _lifecycle = AppLifecycleListener(
      onShow: _refresh,
      onHide: () {
        _stopScan();
        _monitor.stop().ignore();
      },
    );
    _refresh();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _scanResults.cancel();
    _availability.cancel();
    _scanTimer?.cancel();
    _shortcutTimer?.cancel();
    if (_scanning) UniversalBle.stopScan().ignore();
    _monitor.stop().ignore();
    _monitor.dispose();
    super.dispose();
  }

  // Lifecycle and Bluetooth events tend to land together, so overlapping
  // calls share one check.
  Future<void> _refresh() =>
      _check ??= _runCheck().whenComplete(() => _check = null);

  Future<void> _runCheck() async {
    try {
      final status = await _currentStatus();
      if (!mounted) return;
      setState(() => _status = status);
      if (status != _Status.ready) {
        _stopScan();
        _monitor.stop().ignore();
        return;
      }
      // Taken only once Bluetooth is ready, so a shortcut waits out the permission prompt.
      final shortcut = await _shortcutChannel.invokeMethod<String>(
        'takeShortcut',
      );
      if (!mounted) return;
      final covered = ModalRoute.isCurrentOf(context) == false;
      // Mid-switch there's no scan for it to wait on, so it would fire on a later one.
      if ((shortcut == 'on' || shortcut == 'sleep') && !_switching) {
        // The user asked for it, so close whatever is over the list.
        if (covered) Navigator.popUntil(context, (route) => route.isFirst);
        _selectTab(0);
        _shortcutOn = shortcut == 'on';
      } else if (covered) {
        // A sheet or Settings is open, and a scan would empty the list under it.
        return;
      }
      switch (_tab) {
        case 0:
          await _startScan();
        case 1:
          _watchRoom();
      }
    } on UniversalBleException {
      _scanTimer?.cancel();
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _status = _Status.failed;
      });
    }
  }

  Future<_Status> _currentStatus() async {
    if (!await UniversalBle.hasPermissions()) {
      // After a denial Android may refuse to ask again, so keep pointing at Settings.
      return _status == _Status.permissionDenied
          ? _Status.permissionDenied
          : _Status.needsPermission;
    }
    final availability = await UniversalBle.getBluetoothAvailabilityState();
    return availability == AvailabilityState.poweredOn
        ? _Status.ready
        : _Status.bluetoothOff;
  }

  Future<void> _requestPermission() async {
    try {
      await UniversalBle.requestPermissions();
    } on UniversalBleException {
      if (mounted) setState(() => _status = _Status.permissionDenied);
      return;
    }
    await _refresh();
  }

  Future<void> _startScan() async {
    if (_scanning || _switching) return;
    setState(() {
      _scanning = true;
      _stations.clear();
    });
    await UniversalBle.startScan(
      scanFilter: ScanFilter(
        withNamePrefix: [
          for (final version in StationVersion.values) version.namePrefix,
        ],
      ),
    );
    // _stopScan may have run while the scan was starting.
    _scanTimer?.cancel();
    if (mounted && _scanning) {
      _scanTimer = Timer(widget.settings.scanDuration, _scanTimedOut);
    }
  }

  void _scanTimedOut() {
    // A shortcut that already found stations switches them now, not never.
    final on = _shortcutTimer?.isActive == true ? _shortcutOn : null;
    _stopScan();
    if (on != null) _switch(_stations, on: on);
  }

  void _stopScan() {
    // Whatever ends the scan also calls off a shortcut that's still waiting.
    _shortcutTimer?.cancel();
    _shortcutOn = null;
    _scanTimer?.cancel();
    if (!_scanning) return;
    // Fails if Bluetooth went off mid-scan, which is fine.
    UniversalBle.stopScan().ignore();
    setState(() => _scanning = false);
  }

  // Safe to call while already watching; the monitor just starts over.
  void _watchRoom() {
    if (_status != _Status.ready || _stations.isEmpty) return;
    _monitor.interval = widget.settings.roomInterval;
    _monitor.start(
      _stations.map((deviceId, station) => MapEntry(deviceId, station.version)),
    );
  }

  void _selectTab(int index) {
    if (index == _tab || _switching) return;
    setState(() => _tab = index);
    // Only Stations scans. Room connects more reliably without a scan running.
    if (index != 0) _stopScan();
    if (_showRoom) {
      _watchRoom();
    } else {
      _monitor.stop().ignore();
    }
    // Found stations can be cleared from Settings while on another tab.
    if (index == 0 && _stations.isEmpty && _status == _Status.ready) _refresh();
  }

  void _onScanResult(BleDevice device) {
    final name = device.name;
    final version = StationVersion.fromName(name);
    // The scan filter should already guarantee this, but it's radio data.
    if (name == null || version == null) return;
    // A straggler from the scan another tab just stopped. The monitor isn't watching it.
    if (_tab != 0) return;
    final isNew = !_stations.containsKey(device.deviceId);
    setState(() {
      _stations[device.deviceId] = (
        name: name,
        version: version,
        rssi: device.rssi,
      );
    });

    final on = _shortcutOn;
    // shortcut: a station that turns up over 2 s after the rest gets left out.
    // Remember the stations seen last time if that turns out to happen.
    if (on != null && isNew) {
      _shortcutTimer?.cancel();
      _shortcutTimer = Timer(const Duration(seconds: 2), () {
        _shortcutOn = null;
        _switch(_stations, on: on);
      });
    }
  }

  Future<void> _openStation(String deviceId, _Station station) async {
    // Nothing shows while the monitor lets go, so a second tap is easy.
    if (_opening) return;
    _opening = true;
    // No scanning while connecting, same as the Room tab.
    _stopScan();
    // The monitor can still be mid-disconnect from the Room tab, and that
    // would take the sheet's connection down with it. So can a sheet that
    // was just swiped away.
    await _monitor.stop();
    await commandsDone;
    _opening = false;
    if (!mounted || _tab != 0) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      sheetAnimationStyle: AnimationStyle.noAnimation,
      // Lets the 1.0 sheet rise above the keyboard.
      isScrollControlled: true,
      builder: (_) => switch (station.version) {
        StationVersion.v2 => V2StationSheet(
          deviceId: deviceId,
          name: station.name,
          saved: widget.saved,
        ),
        StationVersion.v1 => V1StationSheet(
          deviceId: deviceId,
          name: station.name,
          saved: widget.saved,
        ),
      },
    );
  }

  Future<void> _openSettings() async {
    if (_opening) return;
    _opening = true;
    final wasScanning = _scanning;
    _stopScan();
    // The page covers the Room tab, so there's nothing to watch for meanwhile.
    await _monitor.stop();
    _opening = false;
    if (!mounted) return;
    var cleared = false;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => SettingsPage(
          settings: widget.settings,
          saved: widget.saved,
          onClearFound: () {
            cleared = true;
            // Coming back to the app while on this page can start either one.
            _stopScan();
            _monitor.stop().ignore();
            setState(_stations.clear);
          },
        ),
      ),
    );
    if (!mounted) return;
    if (cleared || wasScanning) {
      await _refresh();
    } else if (_showRoom) {
      _watchRoom();
    }
  }

  Future<void> _switch(
    Map<String, _Station> stations, {
    required bool on,
  }) async {
    if (_switching || _opening) return;
    setState(() => _switching = true);
    _stopScan();
    // Same as opening a sheet: the Room tab or a sheet may still be letting go.
    await _monitor.stop();
    await commandsDone;
    final targets = stations.entries.toList();
    final standby = widget.settings.standby;
    final v2Power = on
        ? V2Power.on
        : (standby ? V2Power.standby : V2Power.sleep);
    final failed = <String>[];
    final needsId = <String>[];
    // 1.0s that slept while the rest went to standby.
    var slept = 0;
    // One at a time. Android tends to fail connections that overlap.
    for (final MapEntry(key: deviceId, value: station) in targets) {
      final title = widget.saved.nickname(station.name) ?? station.name;
      if (mounted) setState(() => _switchingNow = deviceId);
      try {
        switch (station.version) {
          case StationVersion.v2:
            await writeV2Power(deviceId, v2Power);
          case StationVersion.v1:
            final id = widget.saved.v1Id(station.name);
            if (id == null) {
              needsId.add(title);
            } else {
              await writeV1Power(deviceId, id, on ? V1Power.on : V1Power.sleep);
              if (!on && standby) slept++;
            }
        }
      } on UniversalBleException {
        failed.add(title);
      }
    }
    if (!mounted) return;
    setState(() {
      _switching = false;
      _switchingNow = null;
    });

    final done = targets.length - failed.length - needsId.length - slept;
    final outcome = on
        ? 'switched on'
        : (standby ? 'put in standby' : 'put to sleep');
    String count(int n) => n == 1 ? '1 station' : '$n stations';
    final message = [
      if (done > 0) '${count(done)} $outcome.',
      if (slept > 0) '${count(slept)} put to sleep.',
      if (failed.isNotEmpty) "Couldn't reach ${failed.join(', ')}.",
      if (needsId.isNotEmpty)
        'Skipped ${needsId.join(', ')}. A 1.0 needs its ID saved first: switch it once from its panel.',
    ].join(' ');
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message)),
        snackBarAnimationStyle: AnimationStyle.noAnimation,
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          spacing: 10,
          children: [LighthouseMark(), Text('Harbor')],
        ),
        actions: [
          if (_status == _Status.ready && _tab == 0)
            IconButton(
              tooltip: 'Scan again',
              onPressed: _scanning || _switching ? null : _refresh,
              icon: const Icon(Icons.refresh),
            ),
          IconButton(
            tooltip: 'Settings',
            onPressed: _switching ? null : _openSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
        bottom: _scanning
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(semanticsLabel: 'Scanning'),
              )
            : null,
      ),
      // Help shows whatever the Bluetooth state, as that's often what's wrong.
      body: switch (_status) {
        _ when _tab == 2 => const HelpView(),
        _Status.checking => const Center(child: CircularProgressIndicator()),
        _Status.needsPermission => _Message(
          icon: Icons.bluetooth_searching,
          title: 'Find your base stations',
          body: 'Harbor needs the Nearby devices permission to find base stations over Bluetooth.',
          actionLabel: 'Allow',
          onAction: _requestPermission,
        ),
        _Status.permissionDenied => _Message(
          icon: Icons.bluetooth_disabled,
          title: 'Nearby devices is off',
          body: 'Allow Nearby devices for Harbor in Settings so it can find your base stations.',
          actionLabel: 'Open settings',
          onAction: () =>
              _settingsChannel.invokeMethod<void>('openAppSettings'),
        ),
        _Status.bluetoothOff => _Message(
          icon: Icons.bluetooth_disabled,
          title: 'Bluetooth is off',
          body: 'Turn on Bluetooth to find your base stations.',
          actionLabel: 'Turn on',
          // Declining just leaves it off. If it comes on, availabilityStream refreshes us.
          onAction: () => UniversalBle.enableBluetooth().ignore(),
        ),
        _Status.failed => _Message(
          icon: Icons.error_outline,
          title: "Couldn't start scanning",
          body: 'Bluetooth ran into a problem. Try again in a moment.',
          actionLabel: 'Try again',
          onAction: _refresh,
        ),
        _Status.ready when _showRoom && _stations.isEmpty => _Message(
          icon: Icons.radar,
          title: 'Nothing to watch yet',
          body: 'Find your base stations on the Stations tab first.',
          actionLabel: 'Go to Stations',
          onAction: () => _selectTab(0),
        ),
        _Status.ready when _showRoom => ListenableBuilder(
          listenable: Listenable.merge([_monitor, widget.saved]),
          builder: (context, _) => RoomView(
            stations: _stations.map(
              (deviceId, station) => MapEntry(deviceId, (
                name: station.name,
                version: station.version,
              )),
            ),
            readings: _monitor.readings,
            saved: widget.saved,
            interval: _monitor.interval,
          ),
        ),
        _Status.ready when _stations.isEmpty => _Message(
          icon: Icons.sensors,
          title: _scanning
              ? 'Looking for base stations'
              : 'No base stations found',
          body: 'Plug your base stations in and keep your phone close by.',
          actionLabel: _scanning ? null : 'Scan again',
          onAction: _refresh,
        ),
        _Status.ready => ListenableBuilder(
          listenable: Listenable.merge([widget.saved, widget.settings]),
          builder: (context, _) => _StationList(
            _stations,
            saved: widget.saved,
            standby: widget.settings.standby,
            switchingNow: _switchingNow,
            onOpen: _switching ? null : _openStation,
            onSwitch: _switching ? null : _switch,
          ),
        ),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        animationDuration: Duration.zero,
        onDestinationSelected: _selectTab,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.sensors), label: 'Stations'),
          NavigationDestination(icon: Icon(Icons.radar), label: 'Room'),
          NavigationDestination(icon: Icon(Icons.help_outline), label: 'Help'),
        ],
      ),
    );
  }
}

class _StationList extends StatelessWidget {
  const _StationList(
    this.stations, {
    required this.saved,
    required this.standby,
    required this.switchingNow,
    required this.onOpen,
    required this.onSwitch,
  });

  final Map<String, _Station> stations;
  final SavedStations saved;
  final bool standby;
  final String? switchingNow;
  // Both null while a switch is running.
  final void Function(String deviceId, _Station station)? onOpen;
  final void Function(Map<String, _Station> stations, {required bool on})?
  onSwitch;

  @override
  Widget build(BuildContext context) {
    String title(_Station station) =>
        saved.nickname(station.name) ?? station.name;
    final sorted = stations.entries.toList()
      ..sort(
        (a, b) =>
            title(a.value)
                .toLowerCase()
                .compareTo(title(b.value).toLowerCase()),
      );

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final onOpen = this.onOpen;
    final onSwitch = this.onSwitch;
    final off = standby ? 'in standby' : 'to sleep';

    // On a narrow screen or with large text, a 2.0's Bluetooth name no longer
    // fits beside a card's button, so the buttons go underneath.
    // shortcut: the widths are fitted by eye to the current labels. Measure
    // the button instead if the labels change.
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final beside =
        MediaQuery.sizeOf(context).width >= (standby ? 370 : 340) * textScale;

    // Labelled, as the power icon alone reads as "off" to most people.
    Widget switchButton(
      String tooltip,
      Map<String, _Station> targets, {
      required bool on,
    }) => Tooltip(
      message: tooltip,
      child: FilledButton.tonalIcon(
        onPressed: onSwitch == null ? null : () => onSwitch(targets, on: on),
        icon: Icon(on ? Icons.power_settings_new : Icons.bedtime_outlined),
        label: Text(on ? 'On' : (standby ? 'Standby' : 'Sleep')),
      ),
    );

    // Padding that lines the buttons up with the sleep button on each card.
    Widget switchRow(
      String label,
      String name,
      Map<String, _Station> group, {
      EdgeInsets padding = const EdgeInsets.fromLTRB(20, 4, 28, 4),
    }) => Padding(
      padding: padding,
      // A long name puts the buttons on a line of their own. They always go
      // there when the card buttons go underneath, to match.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          SizedBox(
            width: beside ? null : double.infinity,
            child: Text(
              label,
              style: theme.textTheme.titleSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              switchButton('Switch $name on', group, on: true),
              switchButton('Put $name $off', group, on: false),
            ],
          ),
        ],
      ),
    );

    Widget card(String deviceId, _Station station) {
      // The button stays in place, hidden, so the card keeps its size.
      final button = Stack(
        alignment: Alignment.center,
        children: [
          Visibility.maintain(
            visible: deviceId != switchingNow,
            child: switchButton('Put ${title(station)} $off', {
              deviceId: station,
            }, on: false),
          ),
          if (deviceId == switchingNow)
            const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
        ],
      );
      return Card(
        child: ListTile(
          leading: Icon(Icons.sensors, color: colors.primary),
          title: Text(title(station)),
          subtitle: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                [
                  if (saved.nickname(station.name) != null) station.name,
                  station.version.label,
                  if (station.rssi != null) '${station.rssi} dBm',
                ].join(' · '),
              ),
              if (!beside) ...[const SizedBox(height: 8), button],
            ],
          ),
          trailing: beside ? button : null,
          onTap: onOpen == null ? null : () => onOpen(deviceId, station),
        ),
      );
    }

    final groups = <String, Map<String, _Station>>{};
    final ungrouped = <String, _Station>{};
    for (final MapEntry(key: deviceId, value: station) in sorted) {
      final group = saved.group(station.name);
      if (group == null) {
        ungrouped[deviceId] = station;
      } else {
        (groups[group] ??= {})[deviceId] = station;
      }
    }
    final sortedGroups = groups.entries.toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: switchRow(
            'All stations',
            'all',
            stations,
            padding: const EdgeInsets.fromLTRB(16, 8, 24, 8),
          ),
        ),
        for (final MapEntry(key: group, value: members) in sortedGroups) ...[
          switchRow(group, group, members),
          for (final MapEntry(key: deviceId, value: station) in members.entries)
            card(deviceId, station),
        ],
        if (groups.isNotEmpty && ungrouped.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 28, 8),
            child: Text(
              'No group',
              style: theme.textTheme.titleSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        for (final MapEntry(key: deviceId, value: station) in ungrouped.entries)
          card(deviceId, station),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.body,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = actionLabel;

    // Scrolls at large text sizes, centred while it fits.
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: colors.primary),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (label != null) ...[
              const SizedBox(height: 24),
              FilledButton(onPressed: onAction, child: Text(label)),
            ],
          ],
        ),
      ),
    );
  }
}
