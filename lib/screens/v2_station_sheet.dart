import 'package:harbor/bluetooth/v2_power.dart';
import 'package:harbor/saved_stations.dart';
import 'package:harbor/screens/station_header.dart';
import 'package:material_ui/material_ui.dart';
import 'package:universal_ble/universal_ble.dart';

/// Reads a 2.0 station's power state and lets you switch it.
class V2StationSheet extends StatefulWidget {
  const V2StationSheet({
    super.key,
    required this.deviceId,
    required this.name,
    required this.saved,
  });

  final String deviceId;
  final String name;
  final SavedStations saved;

  @override
  State<V2StationSheet> createState() => _V2StationSheetState();
}

class _V2StationSheetState extends State<V2StationSheet> {
  V2Power? _power;
  var _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _run(
      "Couldn't reach this base station. Check it's plugged in and close by.",
      () async => _power = await readV2Power(widget.deviceId),
    );
  }

  Future<void> _switchTo(V2Power power) => _run(
    "Couldn't switch it to ${power.label.toLowerCase()}. Try again.",
    () async {
      await writeV2Power(widget.deviceId, power);
      _power = power;
    },
  );

  // Progress bar while [step] runs, then [failure] if it threw.
  Future<void> _run(String failure, Future<void> Function() step) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await step();
    } on UniversalBleException {
      error = failure;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final power = _power;
    final error = _error;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StationHeader(
              name: widget.name,
              saved: widget.saved,
              status: _busy ? 'Connecting…' : power?.label ?? 'Unknown state',
            ),
            const SizedBox(height: 24),
            SegmentedButton<V2Power>(
              segments: [
                for (final option in V2Power.values)
                  ButtonSegment(value: option, label: Text(option.label)),
              ],
              selected: {?power},
              emptySelectionAllowed: true,
              onSelectionChanged: _busy
                  ? null
                  : (selection) {
                      // Tapping the selected one empties the selection. Nothing to send.
                      if (selection.isNotEmpty) _switchTo(selection.single);
                    },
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
    );
  }
}
