import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('harbor/settings');

/// The choices on the settings page, stored on the device.
class Settings extends ChangeNotifier {
  Settings._(this._prefs);

  static Future<Settings> load() async => Settings._(
    await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(
        allowList: {'theme', 'standby'},
      ),
    ),
  );

  final SharedPreferencesWithCache _prefs;

  /// Dark until changed, since that's the look Harbor started with.
  ThemeMode get themeMode =>
      ThemeMode.values.asNameMap()[_prefs.getString('theme')] ?? ThemeMode.dark;

  /// Whether the list buttons and shortcuts send 2.0 stations to standby
  /// instead of sleep. 1.0s have no standby.
  bool get standby => _prefs.getBool('standby') ?? false;

  Future<void> setThemeMode(ThemeMode mode) async {
    final write = _prefs.setString('theme', mode.name);
    notifyListeners();
    await write;
    await syncLaunchTheme();
  }

  Future<void> setStandby(bool standby) async {
    final write = _prefs.setBool('standby', standby);
    notifyListeners();
    await write;
  }

  /// Android draws the launch screen before Flutter starts, so it gets told
  /// which theme to use for next time.
  Future<void> syncLaunchTheme() =>
      _channel.invokeMethod<void>('setNightMode', themeMode.name);
}

/// The version name Android has for this install, like 0.1.0.
Future<String?> appVersion() => _channel.invokeMethod<String>('appVersion');
