import 'package:harbor/saved_stations.dart';
import 'package:harbor/screens/ble_log_page.dart';
import 'package:harbor/screens/harbor_background.dart';
import 'package:harbor/settings.dart';
import 'package:material_ui/material_ui.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.settings, required this.saved});

  final Settings settings;
  final SavedStations saved;

  Future<void> _forget(BuildContext context) async {
    final forget = await showDialog<bool>(
      context: context,
      animationStyle: AnimationStyle.noAnimation,
      builder: (context) => AlertDialog(
        title: const Text('Forget saved stations?'),
        content: const Text(
          "Every nickname, group and 1.0 ID on this phone is cleared. This can't be undone.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Forget'),
          ),
        ],
      ),
    );
    if (forget == true) await saved.forgetAll();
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
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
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
            heading('Base stations'),
            Card(
              child: SwitchListTile(
                title: const Text('Standby instead of sleep'),
                subtitle: const Text(
                  'The sleep buttons and the Sleep all shortcut put 2.0 stations in standby. '
                  '1.0 stations have no standby and still go to sleep.',
                ),
                value: settings.standby,
                onChanged: settings.setStandby,
              ),
            ),
            heading('Saved data'),
            Card(
              child: ListTile(
                title: const Text('Forget saved stations'),
                subtitle: const Text('Clears every nickname, group and 1.0 ID'),
                onTap: () => _forget(context),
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
          ],
        ),
      ),
    );
  }
}
