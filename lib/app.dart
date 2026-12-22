import 'package:harbor/saved_stations.dart';
import 'package:harbor/screens/harbor_background.dart';
import 'package:harbor/screens/home_screen.dart';
import 'package:harbor/settings.dart';
import 'package:harbor/theme.dart';
import 'package:material_ui/material_ui.dart';

class HarborApp extends StatelessWidget {
  const HarborApp({super.key, required this.saved, required this.settings});

  final SavedStations saved;
  final Settings settings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        title: 'Harbor',
        theme: HarborTheme.light(),
        darkTheme: HarborTheme.dark(),
        themeMode: settings.themeMode,
        themeAnimationDuration: Duration.zero,
        debugShowCheckedModeBanner: false,
        builder: (context, child) => HarborBackground(child: child!),
        home: HomeScreen(saved: saved, settings: settings),
      ),
    );
  }
}
