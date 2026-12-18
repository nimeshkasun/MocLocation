import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_controller.dart';
import 'screens/home_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
  ));
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  final app = AppController();
  await app.init();
  runApp(GeoWarpApp(app: app));
}

class GeoWarpApp extends StatelessWidget {
  final AppController app;
  const GeoWarpApp({super.key, required this.app});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GeoWarp',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: HomeScreen(app: app),
    );
  }
}
