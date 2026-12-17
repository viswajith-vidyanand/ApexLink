import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/data/accelerometer_tilt_source.dart';
import 'package:sim_racing_controller/features/drive/data/drive_settings.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/landscape_tilt_calculator.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_screen.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';
import 'package:sim_racing_controller/features/drive/presentation/game_selection_wrapper.dart';

final Stream<TiltSample> _tiltSamples = motionTiltSamples();
final DriveSettingsStore _settingsStore = FileDriveSettingsStore();

final class SimRacingApp extends StatelessWidget {
  const SimRacingApp({super.key});

  @override
  Widget build(BuildContext context) {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: DrivePalette.throttleGreen,
      brightness: Brightness.dark,
    );
    return MaterialApp(
      title: 'ApexLink',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        fontFamily: 'Space Grotesk',
        textTheme: const TextTheme(
          bodyMedium: TextStyle(fontFamily: 'Ubuntu', fontSize: 14),
          bodySmall: TextStyle(fontFamily: 'Ubuntu', fontSize: 12),
        ),
        scaffoldBackgroundColor: DrivePalette.carbon,
        colorScheme: baseScheme.copyWith(
          primary: DrivePalette.throttleGreen,
          onPrimary: DrivePalette.onThrottle,
          primaryContainer: DrivePalette.throttleContainer,
          onPrimaryContainer: DrivePalette.onThrottleContainer,
          secondary: DrivePalette.brakeRedBright,
          onSecondary: DrivePalette.carbon,
          secondaryContainer: DrivePalette.brakeContainer,
          onSecondaryContainer: DrivePalette.onBrakeContainer,
          tertiary: DrivePalette.accentAmber,
          onTertiary: DrivePalette.carbon,
          tertiaryContainer: DrivePalette.surfaceHigh,
          onTertiaryContainer: DrivePalette.onSurface,
          surface: DrivePalette.pitSlate,
          onSurface: DrivePalette.pitWhite,
          surfaceContainerHighest: DrivePalette.surfaceHighest,
          onSurfaceVariant: DrivePalette.slateMuted,
          error: DrivePalette.brakeRedBright,
          onError: DrivePalette.carbon,
          errorContainer: DrivePalette.brakeContainer,
          onErrorContainer: DrivePalette.onBrakeContainer,
          outline: DrivePalette.outline,
          outlineVariant: DrivePalette.gunmetal,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: DrivePalette.throttleGreen,
            foregroundColor: DrivePalette.onThrottle,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: DrivePalette.pitWhite,
            side: const BorderSide(color: DrivePalette.gunmetal),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: DrivePalette.throttleGreen,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: DrivePalette.surfaceHigh,
          selectedColor: DrivePalette.throttleContainer,
          labelStyle: const TextStyle(color: DrivePalette.pitWhite),
          secondaryLabelStyle: const TextStyle(
            color: DrivePalette.onThrottleContainer,
          ),
          side: const BorderSide(color: DrivePalette.gunmetal),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
        ),
        sliderTheme: SliderThemeData(
          activeTrackColor: DrivePalette.throttleGreen,
          inactiveTrackColor: DrivePalette.surfaceHighest,
          thumbColor: DrivePalette.throttleGreen,
          overlayColor: DrivePalette.throttleGreen.withValues(alpha: 0.16),
        ),
        switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return DrivePalette.onThrottle;
            }
            return DrivePalette.slateMuted;
          }),
          trackColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return DrivePalette.throttleGreen;
            }
            return DrivePalette.surfaceHighest;
          }),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: DrivePalette.pitSlate,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: DrivePalette.gunmetal),
          ),
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: DrivePalette.surfaceHigh,
          contentTextStyle: const TextStyle(color: DrivePalette.pitWhite),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: DrivePalette.gunmetal),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: DrivePalette.trackWell,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: DrivePalette.gunmetal),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: DrivePalette.gunmetal),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(
              color: DrivePalette.throttleGreen,
              width: 1.5,
            ),
          ),
        ),
      ),
      home: GameSelectionWrapper(
        tiltSamples: _tiltSamples,
        settingsStore: _settingsStore,
      ),
    );
  }
}
