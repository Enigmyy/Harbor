import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harbor/settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final nightModes = <Object?>[];

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    nightModes.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('harbor/settings'), (
          call,
        ) async {
          if (call.method == 'setNightMode') nightModes.add(call.arguments);
          return null;
        });
  });

  test('starts dark without standby, and keeps changes', () async {
    final settings = await Settings.load();
    expect(settings.themeMode, ThemeMode.dark);
    expect(settings.standby, isFalse);

    await settings.setThemeMode(ThemeMode.system);
    await settings.setStandby(true);

    final loaded = await Settings.load();
    expect(loaded.themeMode, ThemeMode.system);
    expect(loaded.standby, isTrue);
    // So the launch screen matches next time.
    expect(nightModes, ['system']);
  });
}
