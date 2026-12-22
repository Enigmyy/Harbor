import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

final bleLog = BleLog();

/// Recent Bluetooth activity, kept in memory so it can be pasted into a bug report.
class BleLog extends ChangeNotifier {
  final _lines = <String>[];

  List<String> get lines => List.unmodifiable(_lines);

  void add(String message) {
    // DateTime's toString always has HH:mm:ss.mmm at this spot.
    _lines.add('${'${clock.now()}'.substring(11, 23)} $message');
    if (_lines.length > 300) _lines.removeAt(0);
    notifyListeners();
  }

  void clear() {
    _lines.clear();
    notifyListeners();
  }
}

String hex(List<int> bytes) => bytes
    .map((byte) => byte.toRadixString(16).padLeft(2, '0').toUpperCase())
    .join(' ');
