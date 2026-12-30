import 'package:flutter_scene/scene.dart' show Scene;
import 'package:material_ui/material_ui.dart';

import 'app/demo_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // In a browser there is no GPU to make a scene on before this.
  await Scene.initializeStaticResources();
  runApp(const DemoApp());
}

class DemoApp extends StatelessWidget {
  const DemoApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Virtual Rendering',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
    home: const Scaffold(backgroundColor: Colors.black, body: DemoScreen()),
  );
}
