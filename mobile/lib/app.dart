import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/data/accelerometer_tilt_source.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/landscape_tilt_calculator.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_screen.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

final Stream<TiltSample> _tiltSamples = accelerometerTiltSamples();

final class SimRacingApp extends StatelessWidget {
  const SimRacingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sim Racing Controller',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: DrivePalette.asphalt,
      ),
      home: DriveScreen(
        telemetry: DashboardTelemetry.demo(),
        tiltSamples: _tiltSamples,
      ),
    );
  }
}
