import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Nicknames, groups and 1.0 IDs the user has entered, stored on the device.
///
/// Keyed by advertised name, which is unique per station.
class SavedStations extends ChangeNotifier {
  SavedStations._(this._prefs);

  static Future<SavedStations> load() async => SavedStations._(
    await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(),
    ),
  );

  final SharedPreferencesWithCache _prefs;

  String? nickname(String name) => _prefs.getString('nickname:$name');

  /// The printed ID that last worked for the 1.0 called [name].
  String? v1Id(String name) => _prefs.getString('v1Id:$name');

  String? group(String name) => _prefs.getString('group:$name');

  /// Every group at least one station is in, sorted.
  List<String> get groups => {
    for (final key in _prefs.keys)
      if (key.startsWith('group:')) _prefs.getString(key)!,
  }.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

  /// A blank [nickname], or the advertised name itself, clears it, so the
  /// advertised name shows again.
  Future<void> setNickname(String name, String nickname) {
    final trimmed = nickname.trim();
    return _save('nickname:$name', trimmed == name ? '' : trimmed);
  }

  Future<void> setV1Id(String name, String id) => _save('v1Id:$name', id);

  /// A blank [group] takes the station out of its group. A group other
  /// stations are in keeps its spelling, whatever the case typed.
  Future<void> setGroup(String name, String group) {
    final trimmed = group.trim();
    // Not the station's own entry, so one alone in a group can recase it.
    final existing = [
      for (final key in _prefs.keys)
        if (key.startsWith('group:') && key != 'group:$name')
          _prefs.getString(key)!,
    ].where((other) => other.toLowerCase() == trimmed.toLowerCase());
    return _save('group:$name', existing.firstOrNull ?? trimmed);
  }

  /// Clears every nickname, group and 1.0 ID, but not the settings.
  Future<void> forgetAll() => _removeWhere(
    (key) =>
        key.startsWith('nickname:') ||
        key.startsWith('v1Id:') ||
        key.startsWith('group:'),
  );

  Future<void> clearNicknames() =>
      _removeWhere((key) => key.startsWith('nickname:'));

  Future<void> _removeWhere(bool Function(String key) test) async {
    final writes = [
      for (final key in _prefs.keys.toList())
        if (test(key)) _prefs.remove(key),
    ];
    notifyListeners();
    await Future.wait(writes);
  }

  Future<void> _save(String key, String value) async {
    final write = value.isEmpty
        ? _prefs.remove(key)
        : _prefs.setString(key, value);
    // The cache has the new value already, so screens can redraw before the write lands.
    notifyListeners();
    await write;
  }
}
