/// SteamVR base station generations, told apart by advertised name.
enum StationVersion {
  /// Valve's 2.0, advertised as `LHB-` plus 8 hex digits.
  v2(namePrefix: 'LHB-', label: 'Base Station 2.0'),

  /// HTC Vive 1.0, advertised as `HTC BS` plus 6 hex digits.
  v1(namePrefix: 'HTC BS', label: 'Base Station 1.0');

  const StationVersion({required this.namePrefix, required this.label});

  final String namePrefix;
  final String label;

  static StationVersion? fromName(String? name) {
    if (name == null) return null;
    return values
        .where((version) => name.startsWith(version.namePrefix))
        .firstOrNull;
  }
}
