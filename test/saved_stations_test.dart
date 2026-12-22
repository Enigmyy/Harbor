import 'package:flutter_test/flutter_test.dart';
import 'package:harbor/saved_stations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );

  test('keeps a nickname across loads and forgets a blank one', () async {
    final saved = await SavedStations.load();

    await saved.setNickname('LHB-D20A32D4', '  Living room ');
    expect(
      (await SavedStations.load()).nickname('LHB-D20A32D4'),
      'Living room',
    );

    await saved.setNickname('LHB-D20A32D4', ' ');
    expect((await SavedStations.load()).nickname('LHB-D20A32D4'), isNull);
  });

  test('treats a nickname that is just the advertised name as none', () async {
    final saved = await SavedStations.load();
    await saved.setNickname('LHB-D20A32D4', 'Left of the TV');

    await saved.setNickname('LHB-D20A32D4', ' LHB-D20A32D4 ');

    expect(saved.nickname('LHB-D20A32D4'), isNull);
  });

  test('keeps a 1.0 ID across loads', () async {
    await (await SavedStations.load()).setV1Id('HTC BS 3A34CD', '12AB34CD');

    expect((await SavedStations.load()).v1Id('HTC BS 3A34CD'), '12AB34CD');
  });

  test('forgets stations but keeps the settings', () async {
    final saved = await SavedStations.load();
    await saved.setNickname('LHB-D20A32D4', 'Left of the TV');
    await saved.setGroup('LHB-D20A32D4', 'Office');
    await saved.setV1Id('HTC BS 3A34CD', '12AB34CD');
    final prefs = await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(),
    );
    await prefs.setBool('standby', true);

    await saved.forgetAll();

    final loaded = await SavedStations.load();
    expect(loaded.nickname('LHB-D20A32D4'), isNull);
    expect(loaded.groups, isEmpty);
    expect(loaded.v1Id('HTC BS 3A34CD'), isNull);
    expect(
      (await SharedPreferencesWithCache.create(
        cacheOptions: const SharedPreferencesWithCacheOptions(),
      )).getBool('standby'),
      isTrue,
    );
  });

  test('keeps groups and lists each one once', () async {
    final saved = await SavedStations.load();
    await saved.setGroup('LHB-D20A32D4', ' Office ');
    await saved.setGroup('LHB-3A1B2C3D', 'Office');
    await saved.setGroup('HTC BS 3A34CD', 'Living room');

    final loaded = await SavedStations.load();
    expect(loaded.group('LHB-D20A32D4'), 'Office');
    expect(loaded.groups, ['Living room', 'Office']);

    await saved.setGroup('HTC BS 3A34CD', '');
    expect(saved.groups, ['Office']);
  });

  test('joins a group typed in another case', () async {
    final saved = await SavedStations.load();
    await saved.setGroup('LHB-D20A32D4', 'Living Room');
    await saved.setGroup('LHB-3A1B2C3D', 'living room');
    expect(saved.group('LHB-3A1B2C3D'), 'Living Room');
    expect(saved.groups, ['Living Room']);

    // Alone in its group, a station can still change the case.
    await saved.setGroup('HTC BS 3A34CD', 'Office');
    await saved.setGroup('HTC BS 3A34CD', 'office');
    expect(saved.group('HTC BS 3A34CD'), 'office');
  });

  test('clears nicknames but keeps groups and 1.0 IDs', () async {
    final saved = await SavedStations.load();
    await saved.setNickname('LHB-D20A32D4', 'Left of the TV');
    await saved.setGroup('LHB-D20A32D4', 'Office');
    await saved.setV1Id('HTC BS 3A34CD', '12AB34CD');
    var notified = false;
    saved.addListener(() => notified = true);

    await saved.clearNicknames();

    expect(notified, isTrue);
    final loaded = await SavedStations.load();
    expect(loaded.nickname('LHB-D20A32D4'), isNull);
    expect(loaded.group('LHB-D20A32D4'), 'Office');
    expect(loaded.v1Id('HTC BS 3A34CD'), '12AB34CD');
  });
}
