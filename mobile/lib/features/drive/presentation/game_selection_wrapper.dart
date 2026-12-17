import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sim_racing_controller/features/drive/data/accelerometer_tilt_source.dart';
import 'package:sim_racing_controller/features/drive/data/drive_settings.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/game.dart';
import 'package:sim_racing_controller/features/drive/domain/landscape_tilt_calculator.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_screen.dart';
import 'package:sim_racing_controller/features/drive/presentation/game_selection_page.dart';

/// Wrapper that handles the game selection flow.
/// Shows the game selection page first, then transitions to the drive screen.
class GameSelectionWrapper extends StatefulWidget {
  const GameSelectionWrapper({
    required this.tiltSamples,
    required this.settingsStore,
    super.key,
  });

  final Stream<TiltSample> tiltSamples;
  final DriveSettingsStore settingsStore;

  @override
  State<GameSelectionWrapper> createState() => _GameSelectionWrapperState();
}

class _GameSelectionWrapperState extends State<GameSelectionWrapper> {
  Game? _selectedGame;
  bool _showGameSelection = true;

  @override
  Widget build(BuildContext context) {
    if (_showGameSelection) {
      return GameSelectionPage(
        initialGame: Game.fh6,
        onGameSelected: _onGameSelected,
        onOpenSettings: _openSettings,
        onCheckUpdates: _checkForUpdates,
      );
    }

    return DriveScreen(
      telemetry: DashboardTelemetry.demo(),
      tiltSamples: widget.tiltSamples,
      settingsStore: widget.settingsStore,
      startWithPairing: true,
    );
  }

  void _onGameSelected(Game game) {
    setState(() {
      _showGameSelection = false;
    });
  }

  void _openSettings() {
    // TODO: Navigate to settings
  }

  void _checkForUpdates() {
    // TODO: Check for updates
  }
}