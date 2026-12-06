import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/app.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  try {
    await WakelockPlus.enable();
  } on PlatformException {
    // Desktop previews and unsupported platforms may not provide wakelock.
  }
  runApp(const SimRacingApp());
}
