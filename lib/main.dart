import 'package:harbor/app.dart';
import 'package:harbor/saved_stations.dart';
import 'package:harbor/settings.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await Settings.load();
  settings.syncLaunchTheme().ignore();
  runApp(HarborApp(saved: await SavedStations.load(), settings: settings));
}
