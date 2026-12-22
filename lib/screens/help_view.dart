import 'package:material_ui/material_ui.dart';

/// Troubleshooting tips for the Help tab.
class HelpView extends StatelessWidget {
  const HelpView({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: const [
        _Section('What you need', [
          'Android 12 or newer.',
          'Bluetooth turned on.',
          'The Nearby devices permission. Harbor never asks for your location.',
        ]),
        _Section("Stations don't show up", [
          'Check each base station is plugged in and the socket is switched on.',
          'Move closer. Bluetooth only reaches a few metres, and walls cut that down. The same room works best.',
          'Tap Scan again on the Stations tab.',
          'Scans stop on their own to save battery. You can make them last longer under Scanning in Settings.',
          'Harbor only lists stations whose Bluetooth name starts with LHB- (2.0) or HTC BS (1.0).',
        ]),
        _Section("A station shows up but won't switch", [
          'A 1.0 needs the 8-character ID printed on its back. Tap the station and type it in once.',
          'Older base station firmware may not support switching over Bluetooth. Update it from SteamVR on your PC.',
          '2.0: with your headset connected, open SteamVR and choose Devices > Update Device, then pick your base stations. SteamVR updates them over Bluetooth. Keep them plugged in until it finishes.',
          '1.0: unplug the station and connect it to your PC with a micro-USB cable. Hold the Channel button on the back while you plug the power back in. SteamVR starts the update once it sees the station. Do one station at a time and unplug nothing until it finishes.',
        ]),
        _Section('Room tab', [
          'Stations that light the same space need their own channel. If the Room tab says they share one, change it in SteamVR: Devices > Base Station Settings > Configure Base Station Channels.',
          "1.0 stations can't report their state or channel.",
        ]),
        _Section('Still stuck?', [
          "Open Settings > Bluetooth log and copy it into your bug report. Copy it before you close Harbor, as it isn't kept.",
          'The link to Harbor on GitHub is at the bottom of Settings. Open an issue there.',
        ]),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.tips);

  final String title;
  final List<String> tips;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: theme.textTheme.titleMedium),
            ),
            for (final tip in tips)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Text('•', style: secondary),
                  Expanded(child: Text(tip, style: secondary)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
