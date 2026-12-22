import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harbor/bluetooth/ble_log.dart';
import 'package:harbor/screens/ble_log_page.dart';
import 'package:material_ui/material_ui.dart';

const _empty =
    'Nothing logged yet. Switch a station or open the Room tab, then come back.';

void main() {
  setUp(bleLog.clear);

  test('keeps the last 300 lines, each with the time', () {
    withClock(Clock.fixed(DateTime(2026, 12, 19, 9, 5, 7, 42)), () {
      for (var i = 1; i <= 301; i++) {
        bleLog.add('line $i');
      }
    });

    expect(bleLog.lines, hasLength(300));
    expect(bleLog.lines.first, '09:05:07.042 line 2');
    expect(bleLog.lines.last, '09:05:07.042 line 301');
  });

  testWidgets('shows, copies and clears the log', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(const MaterialApp(home: BleLogPage()));
    expect(find.text(_empty), findsOneWidget);

    bleLog
      ..add('f4:7f:ad:38:ca:a2 connecting')
      ..add('f4:7f:ad:38:ca:a2 connected in 40 ms');
    await tester.pump();
    expect(find.text(_empty), findsNothing);
    expect(find.textContaining('connected in 40 ms'), findsOneWidget);

    await tester.tap(find.byTooltip('Copy'));
    await tester.pump();
    expect(copied, bleLog.lines.join('\n'));
    expect(find.text('Copied'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear'));
    await tester.pump();
    expect(bleLog.lines, isEmpty);
    expect(find.text(_empty), findsOneWidget);
  });
}
