import 'package:material_ui/material_ui.dart';

import 'screens/control_screen.dart';
import 'screens/pairing_screen.dart';
import 'services/lamp_ble_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final bleService = LampBleService();
  final paired = await bleService.isPaired();
  runApp(SmartLampApp(bleService: bleService, initiallyPaired: paired));
}

class SmartLampApp extends StatelessWidget {
  final LampBleService bleService;
  final bool initiallyPaired;

  const SmartLampApp({
    super.key,
    required this.bleService,
    required this.initiallyPaired,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SMART LAMP',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF121212),
      ),
      home: initiallyPaired
          ? ControlScreen(bleService: bleService)
          : PairingScreen(bleService: bleService),
    );
  }
}
