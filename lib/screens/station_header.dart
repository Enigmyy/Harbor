import 'package:harbor/saved_stations.dart';
import 'package:material_ui/material_ui.dart';

/// Title row for both station sheets, with the group and rename buttons.
class StationHeader extends StatelessWidget {
  const StationHeader({
    super.key,
    required this.name,
    required this.saved,
    required this.status,
  });

  final String name;
  final SavedStations saved;
  final String status;

  Future<void> _rename(BuildContext context) async {
    final nickname = await showDialog<String>(
      context: context,
      animationStyle: AnimationStyle.noAnimation,
      builder: (_) => _TextDialog(
        title: 'Rename',
        label: 'Nickname',
        text: saved.nickname(name),
        hint: name,
        helper: 'Leave empty to show its Bluetooth name',
      ),
    );
    if (nickname != null) await saved.setNickname(name, nickname);
  }

  Future<void> _setGroup(BuildContext context) async {
    final current = saved.group(name);
    final group = await showDialog<String>(
      context: context,
      animationStyle: AnimationStyle.noAnimation,
      builder: (_) => _TextDialog(
        title: 'Group',
        label: 'Group name',
        text: current,
        helper: 'Leave empty to take it out of its group',
        choices: [
          for (final group in saved.groups)
            if (group != current) group,
        ],
      ),
    );
    if (group != null) await saved.setGroup(name, group);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return ListenableBuilder(
      listenable: saved,
      builder: (context, _) {
        final nickname = saved.nickname(name);
        return Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(nickname ?? name, style: theme.textTheme.titleLarge),
                  const SizedBox(height: 4),
                  // Keep the real name on screen. A 1.0's ID is checked against it.
                  if (nickname != null) Text(name, style: secondary),
                  Text(status, style: secondary),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Group',
              onPressed: () => _setGroup(context),
              icon: const Icon(Icons.folder_outlined),
            ),
            IconButton(
              tooltip: 'Rename',
              onPressed: () => _rename(context),
              icon: const Icon(Icons.edit_outlined),
            ),
          ],
        );
      },
    );
  }
}

class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.label,
    required this.text,
    this.hint,
    required this.helper,
    this.choices = const [],
  });

  final String title;
  final String label;
  final String? text;
  final String? hint;
  final String helper;

  /// Tapping one of these saves it straight away.
  final List<String> choices;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _text = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      // Landscape with the keyboard up leaves almost no height.
      scrollable: true,
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _text,
            autofocus: true,
            maxLength: 32,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: widget.label,
              hintText: widget.hint,
              helperText: widget.helper,
              helperMaxLines: 2,
            ),
            onSubmitted: (value) => Navigator.pop(context, value),
          ),
          if (widget.choices.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final choice in widget.choices)
                  ActionChip(
                    label: Text(choice),
                    onPressed: () => Navigator.pop(context, choice),
                  ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _text.text),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
