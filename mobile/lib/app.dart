import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/data/accelerometer_tilt_source.dart';
import 'package:sim_racing_controller/features/drive/data/drive_settings.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/landscape_tilt_calculator.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_screen.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

final Stream<TiltSample> _tiltSamples = accelerometerTiltSamples();
final DriveSettingsStore _settingsStore = FileDriveSettingsStore();

final class SimRacingApp extends StatelessWidget {
  const SimRacingApp({super.key});

  @override
  Widget build(BuildContext context) {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: DrivePalette.racingBlue,
      brightness: Brightness.dark,
    );
    return MaterialApp(
      title: 'Sim Racing Controller',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: DrivePalette.carbon,
        colorScheme: baseScheme.copyWith(
          primary: DrivePalette.racingBlue,
          onPrimary: DrivePalette.pitWhite,
          surface: DrivePalette.pitSlate,
          onSurface: DrivePalette.pitWhite,
          error: DrivePalette.racingCrimson,
          outline: DrivePalette.gunmetal,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: DrivePalette.trackWell,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: DrivePalette.gunmetal),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: DrivePalette.gunmetal),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(
              color: DrivePalette.racingBlue,
              width: 1.5,
            ),
          ),
        ),
      ),
      home: DriveScreen(
        telemetry: DashboardTelemetry.demo(),
        tiltSamples: _tiltSamples,
        settingsStore: _settingsStore,
      ),
    );
  }
}
