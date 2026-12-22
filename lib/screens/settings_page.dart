import 'package:flutter/services.dart';
import 'package:harbor/saved_stations.dart';
import 'package:harbor/screens/ble_log_page.dart';
import 'package:harbor/screens/harbor_background.dart';
import 'package:harbor/settings.dart';
import 'package:material_ui/material_ui.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.settings,
    required this.saved,
    required this.onClearFound,
  });

  final Settings settings;
  final SavedStations saved;
  final VoidCallback onClearFound;

  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String content,
    required String action,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AnimationStyle.noAnimation,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _forget(BuildContext context) async {
    final forget = await _confirm(
      context,
      title: 'Forget saved stations?',
      content: "Every nickname, group and 1.0 ID on this phone is cleared. This can't be undone.",
      action: 'Forget',
    );
    if (forget) await saved.forgetAll();
  }

  Future<void> _clearNicknames(BuildContext context) async {
    final clear = await _confirm(
      context,
      title: 'Clear nicknames?',
      content: "Every station shows its advertised name again. Groups and 1.0 IDs stay. This can't be undone.",
      action: 'Clear',
    );
    if (clear) await saved.clearNicknames();
  }

  Future<void> _clearFound(BuildContext context) async {
    final clear = await _confirm(
      context,
      title: 'Clear found stations?',
      content: 'The list empties and Harbor scans again when you go back to Stations. Nicknames, groups and 1.0 IDs stay.',
      action: 'Clear',
    );
    if (!clear || !context.mounted) return;
    onClearFound();
    _tell(context, 'Found stations cleared');
  }

  Future<void> _about(BuildContext context) async {
    final version = await appVersion();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      animationStyle: AnimationStyle.noAnimation,
      builder: (_) => AboutDialog(
        applicationName: 'Harbor',
        applicationVersion: version,
        applicationIcon: const LighthouseMark(size: 40),
        applicationLegalese: 'Free software under the GNU GPL, version 3 or later. It comes with no warranty.',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget durations(
      String note,
      List<int> seconds,
      Duration selected,
      ValueChanged<Duration> onChanged,
    ) => Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(
              note,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            SegmentedButton<Duration>(
              segments: [
                for (final s in seconds)
                  ButtonSegment(
                    value: Duration(seconds: s),
                    label: Text(s < 60 ? '$s s' : '${s ~/ 60} min'),
                  ),
              ],
              selected: {selected},
              onSelectionChanged: (selection) => onChanged(selection.single),
            ),
          ],
        ),
      ),
    );
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          children: [
            heading('Appearance'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('System'),
                    ),
                    ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                    ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                  ],
                  selected: {settings.themeMode},
                  onSelectionChanged: (selection) =>
                      settings.setThemeMode(selection.single),
                ),
              ),
            ),
            heading('Scanning'),
            durations(
              'Scans stop on their own after this long, to save battery.',
              [10, 20, 30, 60],
              settings.scanDuration,
              settings.setScanDuration,
            ),
            heading('Room tab'),
            durations(
              'How often each station is checked. Checking less often uses less battery.',
              [1, 2, 5],
              settings.roomInterval,
              settings.setRoomInterval,
            ),
            heading('Base stations'),
            Card(
              child: SwitchListTile(
                title: const Text('Standby instead of sleep'),
                subtitle: const Text(
                  'Only works on Base Station 2.0. 1.0 stations have no standby and still go to sleep. '
                  "On 2.0s, the list's Sleep buttons and the Sleep all shortcut use standby instead.",
                ),
                value: settings.standby,
                onChanged: settings.setStandby,
              ),
            ),
            heading('Saved data'),
            Card(
              child: Column(
                children: [
                  ListTile(
                    title: const Text('Clear nicknames'),
                    subtitle: const Text('Keeps groups and 1.0 IDs'),
                    onTap: () => _clearNicknames(context),
                  ),
                  ListTile(
                    title: const Text('Clear found stations'),
                    subtitle: const Text(
                      'Empties the station list and scans again',
                    ),
                    onTap: () => _clearFound(context),
                  ),
                  ListTile(
                    title: const Text('Forget saved stations'),
                    subtitle: const Text(
                      'Clears every nickname, group and 1.0 ID',
                    ),
                    onTap: () => _forget(context),
                  ),
                ],
              ),
            ),
            heading('Debug'),
            Card(
              child: ListTile(
                title: const Text('Bluetooth log'),
                subtitle: const Text(
                  'Recent connections, commands and errors, to copy into a bug report',
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => const BleLogPage()),
                ),
              ),
            ),
            heading('About'),
            Card(
              child: ListTile(
                title: const Text('About Harbor'),
                subtitle: const Text(
                  'Version, license and open-source notices',
                ),
                onTap: () => _about(context),
              ),
            ),
            const _Footer(),
          ],
        ),
      ),
    );
  }
}

void _tell(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message)),
        snackBarAnimationStyle: AnimationStyle.noAnimation,
      );

class _Footer extends StatefulWidget {
  const _Footer();

  @override
  State<_Footer> createState() => _FooterState();
}

class _FooterState extends State<_Footer> {
  // Fetched once, not on every settings change.
  final _version = appVersion();

  Future<void> _openSource() async {
    try {
      await openUrl('https://github.com/Enigmyy/Harbor');
    } on PlatformException {
      if (mounted) _tell(context, 'No app to open the link');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        children: [
          FutureBuilder(
            future: _version,
            builder: (context, snapshot) => Text(
              snapshot.hasData ? 'Harbor ${snapshot.data}' : 'Harbor',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(
            onPressed: _openSource,
            child: const Text('Source code on GitHub'),
          ),
        ],
      ),
    );
  }
}
