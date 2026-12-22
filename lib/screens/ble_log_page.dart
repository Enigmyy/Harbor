import 'package:flutter/services.dart';
import 'package:harbor/bluetooth/ble_log.dart';
import 'package:material_ui/material_ui.dart';

class BleLogPage extends StatelessWidget {
  const BleLogPage({super.key});

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: bleLog.lines.join('\n')));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Copied')),
        snackBarAnimationStyle: AnimationStyle.noAnimation,
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: bleLog,
      builder: (context, _) {
        final lines = bleLog.lines;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Bluetooth log'),
            actions: [
              IconButton(
                tooltip: 'Copy',
                onPressed: lines.isEmpty ? null : () => _copy(context),
                icon: const Icon(Icons.copy),
              ),
              IconButton(
                tooltip: 'Clear',
                onPressed: lines.isEmpty ? null : bleLog.clear,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          body: lines.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Nothing logged yet. Switch a station or open the Room tab, then come back.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              // Reversed so a long log opens on the newest lines.
              : SingleChildScrollView(
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(
                    lines.join('\n'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
        );
      },
    );
  }
}
