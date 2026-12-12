import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/app.dart';
import 'package:sim_racing_controller/app_binding.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

Future<void> main() async {
  ApexLinkWidgetsBinding.ensureInitialized();
  try {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  } on PlatformException {
    // Desktop previews and unsupported platforms may not support system UI mode.
  }
  // Orientation is managed by DriveScreen: the pairing hub is portrait,
  // the driving deck locks to landscape once paired.
  try {
    await WakelockPlus.enable();
  } on PlatformException {
    // Desktop previews and unsupported platforms may not provide wakelock.
  }
  runApp(const SimRacingApp());
}
