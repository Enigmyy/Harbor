import 'package:flutter/services.dart';
import 'package:harbor/bluetooth/v1_power.dart';
import 'package:harbor/saved_stations.dart';
import 'package:harbor/screens/station_header.dart';
import 'package:material_ui/material_ui.dart';
import 'package:universal_ble/universal_ble.dart';

/// Wakes or sleeps a 1.0 station. Needs the ID printed on its back.
class V1StationSheet extends StatefulWidget {
  const V1StationSheet({
    super.key,
    required this.deviceId,
    required this.name,
    required this.saved,
  });

  final String deviceId;
  final String name;
  final SavedStations saved;

  @override
  State<V1StationSheet> createState() => _V1StationSheetState();
}

class _V1StationSheetState extends State<V1StationSheet> {
  late final _id = TextEditingController(text: widget.saved.v1Id(widget.name));
  var _busy = false;
  V1Power? _sent;
  String? _error;

  @override
  void dispose() {
    _id.dispose();
    super.dispose();
  }

  Future<void> _switchTo(V1Power power) async {
    setState(() {
      _busy = true;
      _sent = null;
      _error = null;
    });
    final id = _id.text;
    String? error;
    try {
      await writeV1Power(widget.deviceId, id, power);
      // The ID worked, so remember it. Not awaited: if the save fails they
      // just type it again next time.
      widget.saved.setV1Id(widget.name, id).ignore();
    } on UniversalBleException {
      error =
          "Couldn't switch it to ${power.label.toLowerCase()}. Check it's plugged in and close by.";
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _sent = error == null ? power : null;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final id = _id.text;
    final valid = v1IdMatches(widget.name, id);
    final error = _error;
    final status = _busy
        ? 'Connecting…'
        : switch (_sent) {
            V1Power.on => 'Switched on',
            V1Power.sleep => 'Going to sleep',
            null => "1.0 stations can't report whether they're on",
          };

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StationHeader(
                name: widget.name,
                saved: widget.saved,
                status: status,
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _id,
                onChanged: (_) => setState(() {}),
                maxLength: 8,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]')),
                ],
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  labelText: 'Station ID',
                  helperText: 'The 8 characters printed on the back',
                  helperMaxLines: 2,
                  errorMaxLines: 2,
                  // Only complain once the whole ID is in.
                  errorText: id.length == 8 && !valid
                      ? "This ID doesn't match this base station"
                      : null,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                spacing: 12,
                children: [
                  for (final power in V1Power.values)
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: valid && !_busy
                            ? () => _switchTo(power)
                            : null,
                        child: Text(power.label),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '1.0 stations have no standby mode, only on and sleep.',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colors.onSurfaceVariant),
              ),
              if (_busy) ...[
                const SizedBox(height: 16),
                const LinearProgressIndicator(),
              ],
              if (error != null) ...[
                const SizedBox(height: 16),
                Text(error, style: TextStyle(color: colors.error)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
