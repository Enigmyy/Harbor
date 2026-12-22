import 'package:harbor/bluetooth/room_monitor.dart';
import 'package:harbor/bluetooth/station_version.dart';
import 'package:harbor/saved_stations.dart';
import 'package:material_ui/material_ui.dart';

typedef RoomStation = ({String name, StationVersion version});

/// Live readings per station, plus a warning when 2.0 stations share a channel.
class RoomView extends StatelessWidget {
  const RoomView({
    super.key,
    required this.stations,
    required this.readings,
    required this.saved,
    this.interval = const Duration(seconds: 1),
  });

  // Both keyed by device ID.
  final Map<String, RoomStation> stations;
  final Map<String, StationReading> readings;

  final SavedStations saved;

  final Duration interval;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    String title(RoomStation station) =>
        saved.nickname(station.name) ?? station.name;
    final sorted = stations.entries.toList()
      ..sort(
        (a, b) =>
            title(a.value)
                .toLowerCase()
                .compareTo(title(b.value).toLowerCase()),
      );
    // Disconnected counts as no reading, on screen and in the channel check.
    StationReading? live(String deviceId) => switch (readings[deviceId]) {
      final reading? when reading.connected => reading,
      _ => null,
    };

    final sharedChannels = <int, List<String>>{};
    for (final MapEntry(key: deviceId, value: station) in sorted) {
      final channel = live(deviceId)?.channel;
      if (station.version == StationVersion.v2 && channel != null) {
        (sharedChannels[channel] ??= []).add(title(station));
      }
    }
    sharedChannels.removeWhere((_, titles) => titles.length < 2);

    final connected = stations.keys.where((id) => live(id) != null).length;
    final anyUnreachable = stations.keys.any(
      (id) => readings[id]?.unreachable ?? false,
    );
    final plural = stations.length == 1 ? 'station' : 'stations';
    final often = interval.inSeconds == 1
        ? 'about once a second'
        : 'every ${interval.inSeconds} seconds';

    String clash(int channel, List<String> titles) {
      final others = titles.sublist(0, titles.length - 1).join(', ');
      final all = titles.length == 2 ? 'both' : 'all';
      return '$others and ${titles.last} are $all on channel $channel.';
    }

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: ListTile(
            leading: Icon(
              connected == stations.length
                  ? Icons.check_circle_outline
                  : anyUnreachable
                  ? Icons.warning_amber
                  : Icons.bluetooth_searching,
            ),
            title: Text(
              connected == 0 && !anyUnreachable
                  ? 'Connecting to your stations…'
                  : '$connected of ${stations.length} $plural connected',
            ),
          ),
        ),
        if (sharedChannels.isNotEmpty)
          Card(
            color: colors.errorContainer,
            child: ListTile(
              leading: Icon(Icons.warning_amber, color: colors.error),
              textColor: colors.onErrorContainer,
              title: const Text('Stations share a channel'),
              subtitle: Text(
                [
                  for (final MapEntry(key: channel, value: titles)
                      in sharedChannels.entries)
                    clash(channel, titles),
                  'Stations that light the same space need their own channel. In SteamVR, open Devices > Base Station Settings > Configure Base Station Channels.',
                ].join(' '),
              ),
            ),
          ),
        for (final MapEntry(key: deviceId, value: station) in sorted)
          _StationCard(
            station: station,
            nickname: saved.nickname(station.name),
            reading: live(deviceId),
            unreachable: readings[deviceId]?.unreachable ?? false,
            sharesChannel: sharedChannels.containsKey(live(deviceId)?.channel),
          ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            'While this tab is open, Harbor stays connected to each station and checks it $often. Base stations only send out light, so which tracker sees which station is only known to SteamVR on your PC.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _StationCard extends StatelessWidget {
  const _StationCard({
    required this.station,
    required this.nickname,
    required this.reading,
    required this.unreachable,
    required this.sharesChannel,
  });

  final RoomStation station;
  final String? nickname;
  final StationReading? reading;
  final bool unreachable;
  final bool sharesChannel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final nickname = this.nickname;
    final reading = this.reading;
    final rssi = reading?.rssi;
    final signal = rssi == null ? null : _signal(rssi);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(nickname ?? station.name, style: theme.textTheme.titleMedium),
            if (nickname != null) Text(station.name, style: secondary),
            const SizedBox(height: 12),
            if (reading == null && unreachable) ...[
              Text("Can't reach this station. Trying again…", style: secondary),
              Text(
                "Make sure it's plugged in and close enough.",
                style: secondary,
              ),
            ] else if (reading == null)
              Text('Connecting…', style: secondary)
            else
              Wrap(
                spacing: 24,
                runSpacing: 12,
                children: [
                  _Value(
                    'Signal',
                    signal == null ? '—' : '$rssi dBm · ${signal.$1}',
                    icon: signal?.$2,
                  ),
                  _Value('Response', switch (reading.responseTime) {
                    final time? =>
                      '${time.inMilliseconds} ms · ${_speed(time)}',
                    null => '—',
                  }),
                  if (station.version == StationVersion.v2) ...[
                    _Value('State', reading.power?.label ?? 'Unknown'),
                    _Value(
                      'Channel',
                      reading.channel?.toString() ?? 'Unknown',
                      warning: sharesChannel,
                    ),
                  ],
                ],
              ),
            if (rssi != null && rssi < -75) ...[
              const SizedBox(height: 12),
              Text(
                'Weak signal. Move your phone closer for steadier readings.',
                style: secondary,
              ),
            ],
            if (station.version == StationVersion.v1) ...[
              const SizedBox(height: 12),
              Text(
                "1.0 stations can't report their state or channel.",
                style: secondary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

(String, IconData) _signal(int rssi) => switch (rssi) {
  >= -65 => ('Strong', Icons.signal_cellular_alt),
  >= -75 => ('Good', Icons.signal_cellular_alt_2_bar),
  >= -85 => ('Weak', Icons.signal_cellular_alt_1_bar),
  _ => ('Very weak', Icons.signal_cellular_0_bar),
};

String _speed(Duration time) => switch (time.inMilliseconds) {
  < 150 => 'Fast',
  <= 400 => 'OK',
  _ => 'Slow',
};

class _Value extends StatelessWidget {
  const _Value(this.label, this.value, {this.icon, this.warning = false});

  final String label;
  final String value;
  final IconData? icon;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              // Icon too, so the warning doesn't rely on color alone.
              if (warning)
                Icon(Icons.warning_amber, size: 20, color: colors.error),
              if (icon case final icon?) Icon(icon, size: 20),
              Flexible(
                child: Text(
                  value,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: warning ? colors.error : null,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
