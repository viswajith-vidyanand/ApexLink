import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:sim_racing_controller/features/drive/data/drive_settings.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/landscape_tilt_calculator.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_screen.dart';

/// Production entry point: pairing comes first, then DriveScreen asks which
/// game's HUD to launch after the bridge connection succeeds.
final class GameSelectionWrapper extends StatelessWidget {
  const GameSelectionWrapper({
    required this.tiltSamples,
    required this.settingsStore,
    super.key,
  });

  final Stream<TiltSample> tiltSamples;
  final DriveSettingsStore settingsStore;

  @override
  Widget build(BuildContext context) {
    return DriveScreen(
      telemetry: DashboardTelemetry.demo(),
      tiltSamples: tiltSamples,
      settingsStore: settingsStore,
      startWithPairing: true,
    );
  }
}
